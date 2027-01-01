"""Writes docs/RECIPE-AUDIT.md: what CSN cannot make, and why, decided by its own planner.

    (run tests/plan_all.lua with the pack's name on CC:Tweaked's Lua engine, see docs/RECIPE-PACKS.md) > plan.txt
    python tools/audit_pack.py plan.txt [pack] > docs/RECIPE-AUDIT.md
"""
import collections
import json
import re
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8", newline="\n")
root = Path(__file__).resolve().parent.parent
pack = root / "packs" / (sys.argv[2] if len(sys.argv) > 2 else "warzone")
rows = [l.rstrip("\n").split("\t") for l in open(sys.argv[1], encoding="utf-8") if l.count("\t") == 4]
assert rows, "no plans in " + sys.argv[1]
recipes = []
for name, _ in json.loads((pack / "pack.json").read_text())["files"]:
    body = json.loads((pack / "recipes" / name).read_text())
    for r in body["recipes"]:
        r["needs"] = {x for i in r["in"] for x in ([i["i"]] if "i" in i else ["~" + i["f"]] if "f" in i else body["groups"][i["g"]]["items"][:1])}
        recipes.append(r)

WHY = [  # pattern, heading, explanation
    (r"stonecutter", "Only on a stonecutter", "A stonecutter is not an inventory: no computer and no hopper can use it. Cut these by hand. Nearly all are building blocks."),
    (r"data from its ingredients|special crafting", "Crafting that copies data", "The server decides the result from the data of what is put in (backpack upgrades, dyed or filled items). The export cannot say what comes out, so CSN does not start it. Make them by hand."),
    (r"data of its own", "Results that carry data", "The same item exists in many kinds that differ only in data. CSN orders by item name and cannot check that the right kind came out."),
    (r"special data", "Ingredients with data", "One ingredient must carry particular data, for example a certain potion."),
    (r"amounts of fluid", "Explosive Arsenal vats", "**The server does not send the amounts of fluid.** All 32 vat recipes match exactly one JEI record, and each of those shows 1000 mB. The same number every time may only be how JEI draws it, so CSN does not act on it. One vat measured on the server would settle it ([checklist](TEST-CHECKLIST.md#questions-only-the-server-can-answer)). CSN also has no vat among its machines yet."),
    (r"cutting board", "Cutting board", "Farmer's Delight cutting with a knife, axe or shears. CSN does not work a cutting board."),
    (r"takes one to make one|makes what it uses", "Needs one of itself", "Copying or growing, such as smithing templates: the first one has to be found."),
    (r"by chance", "Only by chance", "Never the main product of anything. CSN counts them when they turn up."),
    (r"no machine set up", "Machines CSN does not work", "These blocks have not been checked against the mod files, or are worked by hand."),
]
groups, machines = collections.defaultdict(list), {}
for key, state, _, _, why in rows:
    if state == "ok":
        continue
    for pattern, title, text in WHY:
        if re.search(pattern, why):
            groups[title].append(key)
            m = re.search(r"no machine set up for it: ([^|]+)", why)
            if title.startswith("Machines"):
                machines[key] = m.group(1).strip()
            break
    else:
        groups["Other"].append(key + " (" + why + ")")

wanted = collections.Counter()
bad = {r[0] for r in rows if r[1] != "ok"}
for r in recipes:
    for x in r["needs"] & bad:
        wanted[x] += 1
ok = len(rows) - len(bad)
print(f"""# Recipe audit: {pack.name}

Made by `tools/audit_pack.py` from the answers of CSN's own planner. Do not edit by hand.

The question asked for every item and fluid in the pack: *with one of every machine CSN knows, and every other item in stock, would it start making this?* **This is a check of recipes and planning, not a test on the server.**

| | |
|---|---|
| Recipes in the pack | {len(recipes)} |
| Things they make | {len(rows)} |
| CSN can make | **{ok}** |
| CSN cannot make | {len(bad)} |
""")
print("| Why not | Things |\n|---|---|")
order = [t for _, t, _ in WHY] + ["Other"]
for t in sorted((t for t in order if groups[t]), key=lambda t: -len(groups[t])):
    print(f"| {t} | {len(groups[t])} |")
print("""
Recipes that are not in the pack at all, and why, are listed in `packs/%s/removed.txt`.

## Most needed by other recipes
Keep these in stock by hand; CSN reports them as missing otherwise.
""" % pack.name)
for k, n in [x for x in wanted.most_common(25) if x[1] > 1]:
    print(f"- `{k}`: {n} recipes")
texts = {t: x for _, t, x in WHY}
for t in order:
    if not groups[t]:
        continue
    print(f"\n## {t}\n{texts.get(t, '')}\n")
    if t.startswith("Machines"):
        by = collections.defaultdict(list)
        for k in groups[t]:
            by[machines[k]].append(k)
        for m, ks in sorted(by.items(), key=lambda x: -len(x[1])):
            print(f"- **{m}** ({len(ks)}): " + ", ".join(f"`{k}`" for k in ks))
    else:
        print(", ".join(f"`{k}`" for k in groups[t]))
