"""Checks a built pack. With an export path, also compares it to the original data:
    python tests/test_pack.py [EXPORT.json] [pack]"""
import collections
import hashlib
import json
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
pack = root / "packs" / (sys.argv[2] if len(sys.argv) > 2 else "warzone")
m = json.loads((pack / "pack.json").read_text())
recipes = []
for n, (name, size) in enumerate(m["files"], 1):
    body = (pack / "recipes" / name).read_bytes()
    assert len(body) == size and body.isascii(), name
    assert hashlib.sha256(body).hexdigest()[:12] + ".json" == name
    s = json.loads(body)
    for r in s["recipes"]:
        for i in r["in"] + [i for st in r.get("steps", []) for i in st["in"]]:
            assert ("i" in i) + ("g" in i) + ("f" in i) == 1, r["id"]
            assert "g" not in i or s["groups"][i["g"]]["items"], r["id"]
        if "grid" in r:
            cells = collections.Counter(c for row in r["grid"] for c in row if c != ".")
            assert sum(cells.values()) == sum(i["n"] for i in r["in"]), r["id"]
            if r["m"] == "crafting":
                assert len(r["grid"]) <= 3 and len(r["grid"][0]) <= 3, r["id"]
        for at, o in enumerate(r["o"]):
            t, k = ("fluids", o["f"]) if "f" in o else ("items", o["i"] + ("@" + o["v"] if "v" in o else ""))
            ns, path = k.split(":", 1)
            assert (-n if at > 0 and "c" in o else n) in m[t][ns][path], k
        r["groups"] = s["groups"]
        recipes.append(r)
assert len(recipes) == m["recipes"] == len({r["id"] for r in recipes})
assert len(list((pack / "recipes").iterdir())) == len(m["files"])
print(f"structure: {len(recipes)} recipes ok")

if len(sys.argv) > 1:
    data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    src = {r["id"]: r for r in data["server_synced"]}
    made_before = {a["id"] for r in src.values() if r["type"] != "explosivearsenal:vat"  # shows fluids as buckets
                   for s in r.get("item_slots", []) if s["role"] == "output"
                   for a in s["alternatives"]}
    # Scrap left over by chance is not a way to get something: polished rose quartz was lost like that.
    made_now = {o["i"] for r in recipes for at, o in enumerate(r["o"]) if "i" in o and (at == 0 or "c" not in o)
                and o["i"] not in {i.get("i") for i in r["in"]}}
    everything = root / "packs" / "warzone-full"
    if everything.exists() and pack.name == "warzone":
        full = [r for n, _ in json.loads((everything / "pack.json").read_text())["files"]
                for r in json.loads((everything / "recipes" / n).read_text())["recipes"]]
        made_before = {o["i"] for r in full for at, o in enumerate(r["o"]) if "i" in o and (at == 0 or "c" not in o)
                and o["i"] not in {i.get("i") for i in r["in"]}}
    grids = lost = 0
    for r in recipes:
        s = src[r["id"]]
        # Independently rebuild each grid from the export, cell by cell.
        if "grid" in r:
            grids += 1
            slots = [x for x in s["item_slots"] if x["role"] == "input"]
            flat = "".join(r["grid"])
            assert len(flat) == len(slots) and len(r["grid"][0]) == s["width"], r["id"]
            for c, x in zip(flat, slots):
                want = {a["id"] for a in x["alternatives"]}
                if c == ".":
                    assert not want, r["id"]
                    continue
                i = r["in"][ord(c) - 65 if c <= "Z" else ord(c) - 71]
                have = {i["i"]} if "i" in i else set(r["groups"][i["g"]]["items"])
                assert have and have <= want, r["id"]
        out = [x for x in s.get("item_slots", []) if x["role"] == "output"]
        if out and "i" in r["o"][0] and r["m"] != "create:sequenced_assembly":
            a = out[0]["alternatives"][0]
            match = [o for o in r["o"] if o.get("i") == a["id"] and o["n"] == a["amount"]]
            assert match, (r["id"], a, r["o"])
        # Nothing a kept recipe needs may have been filtered away.
        for i in r["in"]:
            ids = [i["i"]] if "i" in i else r["groups"][i["g"]]["items"] if "g" in i else []
            if ids and all(x in made_before and x not in made_now for x in ids):
                lost += 1
                print("  ingredient no longer craftable:", r["id"], ids[:3])
    print(f"compared with export: {grids} grids identical, {lost} ingredients lost")
