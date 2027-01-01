#!/usr/bin/env python3
"""Turn a CSN recipe export into a small recipe pack ComputerCraft can read from GitHub.

    python tools/build_pack.py EXPORT.json --pack warzone --name "Create: Warzone"

Writes packs/<pack>/ and registers it in packs/index.json. The export is never changed.
Optional per-server filter: packs/<pack>/filter.json (otherwise packs/default-filter.json).
"""
import argparse
import collections
import fnmatch
import hashlib
import json
import re
import string
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COLOURS = ("light_blue light_gray white orange magenta yellow lime pink gray cyan "
           "purple blue brown green red black").split()
WOODS = ("dark_oak dark_cherry pale_oak oak spruce birch jungle acacia mangrove cherry bamboo crimson "
         "warped").split()
LETTERS = string.ascii_uppercase + string.ascii_lowercase
# Serializers whose result does not depend on the exact ingredients' data.
PLAIN = {"minecraft:crafting_shaped", "minecraft:crafting_shapeless", "kubejs:shaped",
         "kubejs:shapeless", "computercraft:impostor_shaped", "computercraft:impostor_shapeless"}


class Skip(Exception):
    """This recipe cannot be represented; the message says why."""


def dumps(obj):
    return json.dumps(obj, ensure_ascii=True, separators=(",", ":"), sort_keys=True).encode()


def short(name):
    return name[10:] if name.startswith("minecraft:") else name


def is_fluid(x):
    return isinstance(x, dict) and "amount" in x


# ---------------------------------------------------------------- ingredients

class Tags:
    """Learns what each tag contains by lining raw recipes up with their resolved slots."""

    def __init__(self, records, jei=(), ignore=lambda i: False):
        self.items = {}
        self.ignore = ignore
        for r in records:
            raw = self.raw_items(r)
            slots = inputs(r)
            if raw is None or len(raw) != len(slots):
                continue
            for a, s in zip(raw, slots):
                if isinstance(a, dict) and set(a) == {"tag"}:
                    self.items.setdefault(a["tag"], [i["id"] for i in s["alternatives"]])
        for r in jei:
            if r.get("type") == "create:sequenced_assembly":
                self.learn_sequence(r)
        self.names = {}
        for tag, ids in sorted(self.items.items(), key=lambda t: (len(t[0]), t[0]), reverse=True):
            self.names[frozenset(ids)] = tag

    def learn_sequence(self, r):
        """JEI shows the start item, then what each step adds, in recipe order."""
        j = r.get("recipe_json") or {}
        if "sequence" not in j:
            return
        raw = [j["ingredient"]]
        for step in j["sequence"]:
            solid_seen = False
            for x in step.get("ingredients", []):
                if is_fluid(x) or solid_seen:
                    raw.append(x)
                else:
                    solid_seen = True
        slots = inputs(r, "slots")
        if len(slots) == len(raw):
            for x, s in zip(raw, slots):
                if isinstance(x, dict) and set(x) == {"tag"} and s["alternatives"]:
                    self.items.setdefault(x["tag"], [a["id"] for a in s["alternatives"]])

    def tidy(self, ing):
        """Name the choice after its tag and drop alternatives the filter ignores."""
        if "ids" in ing:
            ing["label"] = ing.get("label") or self.names.get(frozenset(ing["ids"]))
            ing["ids"] = [i for i in ing["ids"] if not self.ignore(i)] or ing["ids"]
        return ing

    @staticmethod
    def raw_items(r):
        j = r.get("recipe_json") or {}
        raw = j.get("ingredients", [j["ingredient"]] if "ingredient" in j else None)
        return [x for x in raw if not is_fluid(x)] if isinstance(raw, list) else None

    def resolve(self, x):
        """Raw item ingredient -> (list of item ids, label or None)."""
        if isinstance(x, list):
            return [i for y in x for i in self.resolve(y)[0]], None
        if isinstance(x, str):
            return [x], None
        kind = x.get("type")
        if kind == "neoforge:compound":
            return self.resolve(x["children"])[0], None
        if kind:
            raise Skip(f"unsupported ingredient {kind}")
        if "item" in x:
            return [x["item"]], None
        if "tag" in x:
            if x["tag"] not in self.items:
                raise Skip(f"unknown contents of tag {x['tag']}")
            if not self.items[x["tag"]]:
                raise Skip("needs an item that does not exist on this server")
            return self.items[x["tag"]], x["tag"]
        raise Skip("unsupported ingredient")


def inputs(r, key="item_slots"):
    return [s for s in r.get(key, r.get("slots", [])) if s["role"] == "input"]


def slot_ingredient(slot, label=None, raw=None):
    alts = slot["alternatives"]
    if not alts:
        return None
    if any("Empty Tag" in str(a.get("stack", {}).get("components", "")) for a in alts):
        raise Skip("needs an item that does not exist on this server")
    ing = {"ids": list(dict.fromkeys(a["id"] for a in alts)), "n": alts[0]["amount"], "label": label}
    comps = [a["stack"]["components"] for a in alts
             if a.get("has_components") and a.get("stack", {}).get("components")]
    if comps:
        ing["nbt"] = comps[0]
    if isinstance(raw, dict) and raw.get("type", "").endswith("quality_range"):
        ing["nbt"] = {"quality": [raw["min"], raw["max"]]}
    return ing


def fluid(x):
    ids, tag = [], None

    def walk(y):
        nonlocal tag
        if isinstance(y, list):
            for z in y:
                walk(z)
        elif isinstance(y, str):
            ids.append(y)
        elif "children" in y:
            walk(y["children"])
        elif "fluids" in y:
            walk(y["fluids"])
        elif "fluid" in y:
            walk(y["fluid"])
        elif "tag" in y:
            tag = y["tag"]
        else:
            raise Skip("unsupported fluid ingredient")
    walk(x)
    # "flowing" fluids exist only as blocks in the world, never in tanks.
    still = [i for i in ids if not i.split(":")[1].startswith("flowing_")] or ids
    if tag and not still:
        still = ["#" + tag]
    out = {"f": still, "n": x["amount"]}
    if x.get("components"):
        out["nbt"] = x["components"]
    return out


def merge(ings):
    """Add up equal ingredients, keeping first-seen order."""
    out, seen = [], {}
    for i in ings:
        key = dumps({k: v for k, v in i.items() if k not in ("n", "label")})
        if key in seen:
            seen[key]["n"] += i["n"]
        else:
            seen[key] = dict(i)
            out.append(seen[key])
    return out


# ---------------------------------------------------------------- recipes

def variant(components):
    """TaCZ-style items share one item ID and store the real one in custom data."""
    data = (components or {}).get("minecraft:custom_data", {})
    if isinstance(data, dict):
        for k in ("GunId", "AmmoId", "AttachmentId", "BlockId", "ThrowableId", "MeleeWeaponId",
                  "ConsumableId"):
            if isinstance(data.get(k), str):
                return data[k]
        for k, v in data.items():
            if k.endswith("Id") and isinstance(v, str):
                return v
    return None


def output(x):
    if isinstance(x, str):
        x = {"id": x}
    if isinstance(x.get("item"), dict):
        x = {**x["item"], **{k: v for k, v in x.items() if k != "item"}}
    ident = x.get("id") or x.get("item") or x.get("fluid")
    if not ident:
        raise Skip("unsupported result")
    o = {"f": ident, "n": x["amount"]} if is_fluid(x) else {"i": ident, "n": x.get("count", 1)}
    if x.get("chance", 1) != 1:
        o["c"] = x["chance"]
    if x.get("components"):
        o["nbt"] = x["components"]
        if variant(x["components"]):
            o["v"] = variant(x["components"])
    return o


def outputs(r):
    j = r.get("recipe_json") or {}
    for k in ("results", "result", "output"):
        if k in j:
            v = j[k] if isinstance(j[k], list) else [j[k]]
            return [output(x) for x in v]
    slots = [s for s in r.get("item_slots", r.get("slots", [])) if s["role"] == "output"]
    return [output(s["alternatives"][0].get("stack") or
                   {"id": s["alternatives"][0]["id"], "count": s["alternatives"][0]["amount"]})
            for s in slots if s["alternatives"]]


def sequenced(r, tags):
    j = r["recipe_json"]
    loops, middle = j.get("loops", 1), j["transitional_item"]["id"]

    def item(x):
        ids, label = tags.resolve(x)
        return {"ids": list(dict.fromkeys(ids)), "n": 1, "label": label}
    total, steps = [item(j["ingredient"])], []
    for step in j["sequence"]:
        # The first item of every step is the half-finished product itself.
        rest, first = [], True
        for x in step.get("ingredients", []):
            if is_fluid(x):
                rest.append(fluid(x))
            elif first:
                first = False
            else:
                rest.append(item(x))
                if step.get("keep_held_item"):
                    rest[-1]["keep"] = True
        steps.append({"m": short(step["type"]), "in": rest})
        total += [i if i.get("keep") else {**i, "n": i["n"] * loops} for i in rest]
    outs = [output({k: v for k, v in x.items() if k != "chance"}) for x in j["results"]]
    weights = [x.get("chance", 1) for x in j["results"]]
    if len(outs) > 1:
        for o, w in zip(outs, weights):
            o["c"] = round(w / sum(weights), 5)
    return {"o": outs, "in": merge(total), "loops": loops, "part": middle, "steps": steps}


def normalize(r, tags):
    kind, ser, j = r.get("type"), r.get("serializer"), r.get("recipe_json") or {}
    if kind == "sliceanddice:cutting" and not j:
        raise Skip("export is missing some of its outputs")
    rec = {"id": r["id"], "m": short(kind)}
    if kind == "create:sequenced_assembly":
        return {**rec, **sequenced(r, tags)}
    if kind == "explosivearsenal:vat":
        rec["o"] = ([output(x) for x in j.get("item_outputs", [])] +
                    [{"f": x, "n": 0} for x in j.get("fluid_outputs", [])])
        rec["in"] = merge([{"ids": [x], "n": 1, "label": None} for x in j.get("item_inputs", [])] +
                          [{"f": [x], "n": 0} for x in j.get("fluid_inputs", [])])
        rec["m"] += "/" + j["machine"]
        rec["time"] = j.get("duration")
        rec["note"] = "the server does not send the amounts of fluid"
        return rec

    rec["o"] = outputs(r)
    if not rec["o"]:
        raise Skip("result is decided in-game (no fixed output)")
    slots, raw = inputs(r), Tags.raw_items(r)
    if "width" in r:
        w, h = r["width"], r["height"]
        cells = [slot_ingredient(s) for s in slots]
        if len(cells) != w * h:
            raise Skip("grid size does not match its slots")
        used = [c for c in cells if c]
        rec["in"] = merge(used)
        keys = [dumps({k: v for k, v in i.items() if k not in ("n", "label")}) for i in rec["in"]]
        if len(keys) > len(LETTERS):
            raise Skip("too many different ingredients")
        row = "".join("." if c is None else LETTERS[keys.index(
            dumps({k: v for k, v in c.items() if k not in ("n", "label")}))] for c in cells)
        rec["grid"] = [row[y * w:(y + 1) * w] for y in range(h)]
    elif kind == "minecraft:smithing":
        rec["in"] = merge([{"ids": ids, "n": 1, "label": label} for ids, label in
                           (tags.resolve(j[k]) for k in ("template", "base", "addition") if j.get(k))])
    else:
        ings = []
        if raw is not None and len(raw) == len(slots):
            for x, s in zip(raw, slots):
                label = x.get("tag") if isinstance(x, dict) and set(x) == {"tag"} else None
                ings.append(slot_ingredient(s, label, x))
        elif raw is not None:
            for x in raw:
                ids, label = tags.resolve(x)
                ings.append({"ids": ids, "n": 1, "label": label})
        elif slots:
            ings = [slot_ingredient(s) for s in slots]
        elif "input" in j:
            ids, label = tags.resolve(j["input"])
            ings = [{"ids": ids, "n": 1, "label": label}]
        if any(i is None for i in ings):
            raise Skip("needs an item that does not exist on this server")
        ings += [fluid(x) for x in j.get("ingredients", []) if is_fluid(x)]
        if isinstance(j.get("container"), dict) and j["container"].get("id"):
            ings.append({"ids": [j["container"]["id"]], "n": j["container"].get("count", 1), "label": None})
        if j.get("keep_held_item") and len(ings) > 1:
            ings[1]["keep"] = True
        rec["in"] = merge(ings)
    if not rec["in"]:
        raise Skip("no ingredients in the export")
    for key, names in (("time", ("processing_time", "cookingtime")), ("heat", ("heat_requirement",)),
                       ("energy", ("energy",)), ("mode", ("mode",))):
        for n in names:
            if j.get(n):
                rec[key] = j[n]
    if j.get("tool"):
        rec["note"] = "needs a tool"
    if kind == "minecraft:crafting":
        if ser in PLAIN and not any("nbt" in i for i in rec["in"]):
            rec["turtle"] = True
        elif ser not in PLAIN:
            rec["note"] = "special crafting: result may copy data from the ingredients"
    if r.get("source") == "jei_visible":
        rec["m"], rec["jei"] = r["category"], True
    return rec


# ---------------------------------------------------------------- filter

def matcher(patterns):
    if not patterns:
        return lambda s: False
    rx = re.compile("|".join(fnmatch.translate(p) for p in patterns))
    return lambda s: rx.match(s) is not None


def colour_variants(recs):
    """Items that come in (nearly) all 16 colours, except the white one and dyes."""
    fam = collections.defaultdict(dict)
    for r in recs:
        for o in r["o"]:
            ident = o.get("i", "")
            for c in COLOURS:
                base, n = re.subn(rf"(^|[_:/]){c}(?=_|$)", r"\1*", ident, count=1)
                if n:
                    fam[base][ident] = c
                    break
    return {i for b, m in fam.items() if len(m) >= 14 and not b.endswith("*_dye")
            for i, c in m.items() if c != "white"}


def wood_variants(recs):
    """Items that exist once per wood type, except the oak one, planks and logs."""
    fam = collections.defaultdict(dict)
    for r in recs:
        for o in r["o"]:
            ident = o.get("i", "")
            for w in WOODS:
                base, n = re.subn(rf"(^|[_:/]){w}(?=_|$)", r"\1*", ident, count=1)
                if n:
                    fam[base][ident] = w
                    break
    return {i for b, m in fam.items() if len(m) >= 6 and "oak" in m.values()
            and not re.search(r"_(planks|log|stem|leaves|sapling)$", b)
            for i, w in m.items() if w != "oak"}


def choose(recs, flt):
    """Return (kept records, {recipe id: reason})."""
    keep, drop = matcher(flt.get("keep")), matcher(flt.get("drop"))
    colours = colour_variants(recs) if flt.get("drop_colour_variants") else set()
    woods = wood_variants(recs) if flt.get("drop_wood_variants") else set()

    def unlikely(i):
        return not keep(i) and (i in colours or i in woods or drop(i))
    def from_unlikely(r):
        solid = [i for i in r["in"] if "ids" in i]
        return bool(solid) and all(unlikely(x) for i in solid for x in i["ids"])

    def elsewhere(i, r):
        """Can this item also be made without taking decorations apart?"""
        return any(m is not r and not from_unlikely(m) for m in makers[i])
    makers = collections.defaultdict(list)
    for r in recs:
        for o in r["o"]:
            if "i" in o:
                makers[o["i"]].append(r)
    why = {}
    furnace = {(r["o"][0].get("i"), tuple(r["in"][0].get("ids", ()))) for r in recs if r["m"] == "smelting"}
    for r in recs:
        items = [o["i"] for o in r["o"] if "i" in o]
        solid = [i for i in r["in"] if "ids" in i]
        if items and all(unlikely(i) for i in items):
            why[r["id"]] = ("colour variant" if items[0] in colours else
                            "wood variant" if items[0] in woods else "decoration")
        elif flt.get("drop_recycling") and items and all(elsewhere(i, r) for i in items) and solid and all(unlikely(x) for i in solid for x in i["ids"]) \
                and not any(keep(i) for i in items):
            why[r["id"]] = "recycles decoration"
        elif flt.get("drop_duplicate_campfire_smoker") and r["m"] in ("smoking", "campfire_cooking") \
                and (r["o"][0].get("i"), tuple(r["in"][0].get("ids", ()))) in furnace:
            why[r["id"]] = "same as the furnace recipe"

    def gives(r):
        """What this recipe is good for getting: not what it only leaves behind by chance (create's
        sequenced assembly gives an ingredient back as scrap), and not what it eats itself."""
        eats = {i["ids"][0] for i in r["in"] if len(i.get("ids", ())) == 1}
        return {o["i"] for n, o in enumerate(r["o"]) if "i" in o and ("c" not in o or n == 0) and o["i"] not in eats}

    # Bring back anything a kept recipe cannot do without.
    made = {i for r in recs if r["id"] not in why for i in gives(r)}
    todo = [r for r in recs if r["id"] not in why]
    while todo:
        r = todo.pop()
        for ing in r["in"]:
            ids = ing.get("ids", [])
            if not ids or any(i in made or i not in makers for i in ids):
                continue
            best = min(ids, key=lambda i: (not i.startswith("minecraft:"),
                                           not re.search(r"[:_](oak|white)_", i) or "dark_oak" in i,
                                           ids.index(i)))
            options = [m for m in makers[best] if best in gives(m)]
            if not options:
                made.add(best)
                continue
            good = [m for m in options if why.get(m["id"]) != "recycles decoration"] or options
            made.add(best)
            for m in good:
                if why.pop(m["id"], None):
                    todo.append(m)
                    made.update(gives(m))
    return [r for r in recs if r["id"] not in why], why


# ---------------------------------------------------------------- output

def key_of(o):
    return o["i"] + "@" + o["v"] if "v" in o else o["i"]


def pack_ingredient(i, groups):
    out = {"n": i["n"]}
    if "f" in i:
        out["f"] = i["f"][0]
        if len(i["f"]) > 1:
            out["alt"] = i["f"][1:]
    elif len(i["ids"]) == 1:
        out["i"] = i["ids"][0]
    else:
        gid = hashlib.sha256(dumps(sorted(i["ids"]))).hexdigest()[:8]
        g = groups.setdefault(gid, {"items": i["ids"]})
        if i.get("label"):
            g["tag"] = i["label"]
        out["g"] = gid
    for k in ("nbt", "keep"):
        if k in i:
            out[k] = i[k]
    return out


def make_shards(recs, limit):
    def order(r):
        o = r["o"][0]
        return ("i" not in o, key_of(o) if "i" in o else o["f"], r["id"])
    shards, cur, groups, size = [], [], {}, 0
    for r in sorted(recs, key=order):
        # Measure with this recipe's own groups, only counting the ones not in the shard yet.
        mine = {}
        p = {**r, "in": [pack_ingredient(i, mine) for i in r["in"]]}
        if "steps" in r:
            p["steps"] = [{**s, "in": [pack_ingredient(i, mine) for i in s["in"]]} for s in r["steps"]]
        p = {k: v for k, v in p.items() if v is not None}
        need = len(dumps(p)) + sum(len(dumps(g)) + 12 for k, g in mine.items() if k not in groups)
        if cur and size + need > limit:
            shards.append({"groups": groups, "recipes": cur})
            cur, groups, size = [], {}, 0
            need = len(dumps(p)) + sum(len(dumps(g)) + 12 for g in mine.values())
        cur.append(p)
        for k, g in mine.items():
            groups[k] = {**groups.get(k, {}), **g}
        size += need
    if cur:
        shards.append({"groups": groups, "recipes": cur})
    return shards


def build(source, out, name, flt, limit):
    raw = source.read_bytes()
    data = json.loads(raw)
    if data.get("schema_version") != 1 or data.get("complete") is not True:
        raise SystemExit("This is not a completed CSN schema 1 export.")
    synced = data["server_synced"]
    tags = Tags(synced, data.get("jei", []), matcher(flt.get("drop_alternatives")))
    # Some recipes (TaCZ guns) could only be read through JEI. Match them by exact ID.
    broken = {r["id"] for r in synced if r.get("error")}
    jei = {}
    for r in data.get("jei", []):
        if r.get("id") in broken and r.get("slots") and r.get("type"):
            jei.setdefault(r["id"], r)
    skip_type = matcher(flt.get("drop_types"))
    recs, removed = [], []
    for r in synced:
        r = jei.get(r["id"], r)
        try:
            if skip_type(r.get("type") or ""):
                raise Skip("not a crafting recipe / decoration-only machine")
            if r.get("error"):
                raise Skip("could not be exported")
            rec = normalize(r, tags)
            for part in [rec, *rec.get("steps", [])]:
                part["in"] = [tags.tidy(i) for i in part["in"]]
            recs.append(rec)
        except Skip as e:
            removed.append((r["id"], str(e)))
    usable = len(recs)
    kept, why = choose(recs, flt)
    removed += why.items()

    shards = make_shards(kept, limit)
    folder = out / "recipes"
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.glob("*.json"):
        old.unlink()
    files, items, fluids = [], {}, {}
    for n, s in enumerate(shards, 1):
        body = dumps(s)
        fname = hashlib.sha256(body).hexdigest()[:12] + ".json"
        (folder / fname).write_bytes(body)
        files.append([fname, len(body)])
        for r in s["recipes"]:
            for at, o in enumerate(r["o"]):
                table, k = (items, key_of(o)) if "i" in o else (fluids, o["f"])
                ns, path = k.split(":", 1)
                where = table.setdefault(ns, {}).setdefault(path, [])
                # Negative: this file only has it as a lucky extra of another recipe.
                extra = at > 0 and "c" in o
                if (-n if extra else n) not in where:
                    where.append(-n if extra else n)
    manifest = {"format": 1, "name": name, "minecraft": data["minecraft"],
                "exported_at": data["exported_at"], "recipes": len(kept),
                "files": files, "items": items, "fluids": fluids}
    manifest["rev"] = hashlib.sha256(dumps(manifest)).hexdigest()[:12]
    (out / "pack.json").write_bytes(dumps(manifest))
    removed.sort(key=lambda x: (x[1], x[0]))
    counts = collections.Counter(w for _, w in removed)
    with (out / "removed.txt").open("w", encoding="utf-8", newline="\n") as f:
        f.write(f"# {len(removed)} recipes left out of this pack. To bring one back, add the item it makes\n"
                "# to \"keep\" in the filter file and rebuild.\n")
        for why_, c in counts.most_common():
            f.write(f"#   {c:5}  {why_}\n")
        for rid, w in removed:
            f.write(f"{rid}\t{w}\n")
    total = sum(b for _, b in files)
    return {"source_bytes": len(raw), "in_export": len(synced), "usable": usable, "kept": len(kept),
            "removed": len(removed), "files": len(files), "recipe_bytes": total,
            "manifest_bytes": (out / "pack.json").stat().st_size, "rev": manifest["rev"],
            "reasons": counts.most_common()}


def register(packs, pack, name, stats):
    path = packs / "index.json"
    index = json.loads(path.read_text()) if path.exists() else {"default": pack, "packs": {}}
    index["packs"][pack] = {"name": name, "recipes": stats["kept"]}
    path.write_text(json.dumps(index, indent=2, sort_keys=True) + "\n", newline="\n")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("export", type=Path)
    p.add_argument("--pack", required=True, help="short name used in-game, e.g. warzone")
    p.add_argument("--name", help="display name")
    p.add_argument("--everything", action="store_true", help="do not remove unlikely recipes")
    p.add_argument("--file-size", type=int, default=24000, help="target bytes per recipe file")
    a = p.parse_args()
    if not re.fullmatch(r"[a-z0-9_-]+", a.pack):
        p.error("--pack may only contain a-z, 0-9, - and _")
    out = ROOT / "packs" / a.pack
    own = out / "filter.json"
    flt = json.loads((own if own.exists() else ROOT / "packs" / "default-filter.json").read_text())
    if a.everything:
        flt = {"drop_types": flt.get("drop_types"), "drop_alternatives": flt.get("drop_alternatives")}
    name = a.name or a.pack
    stats = build(a.export, out, name, flt, a.file_size)
    register(ROOT / "packs", a.pack, name, stats)
    print(json.dumps(stats, indent=1))


if __name__ == "__main__":
    main()
