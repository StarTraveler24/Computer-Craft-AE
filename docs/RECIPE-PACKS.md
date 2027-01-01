# Recipe packs

A pack is one server's recipes, trimmed and split into small files that ComputerCraft reads straight from GitHub.

| | Size |
|---|---:|
| Original Warzone export | 292 MB |
| Warzone pack, all files | about 1.5 MB |
| Downloaded to start | about 100 KB |
| Downloaded per new lookup | usually about 24 KB |

On a default 1 MB computer the reader keeps only as many recipe files as fit and always leaves 400 KB free. `csn sync` needs a computer with a larger disk limit.

## The two Warzone packs
| Pack | Recipes | Size | |
|---|---:|---:|---|
| `warzone` | 5,107 | 1.5 MB | default, decoration removed |
| `warzone-full` | 10,550 | 2.8 MB | everything the export describes well enough to use |

Change it under **Setup > Recipe pack** on the controller, or with `csn use warzone-full`. The untouched 292 MB export stays in `data/`.

## In-game commands
```
csn find <words>       search craftable items
csn recipe <item id>   show how to make it
csn packs              list server packs
csn use <pack> [url]   switch server (url: another repository's raw address)
csn sync               save every recipe, for use without internet
```
Needs HTTP enabled on the server. After `csn sync`, the saved recipes keep working if HTTP goes away.

## Add another server
1. Join the server with the exporter mod and run `/csnexport`. The file lands in the instance's `csn-exports` folder.
2. Build the pack (Python 3, nothing to install):
   ```
   python tools/build_pack.py "path/to/recipes-....json" --pack myserver --name "My Server"
   ```
3. Commit and push `packs/`. The big export does not need to be uploaded.
4. In-game: `csn use myserver`

Do the same with `--pack warzone` when Warzone changes its recipes. Computers pick up the new version the next time CSN starts. GitHub can take about 5 minutes to show a change.

## Choosing what is removed
`packs/default-filter.json` holds the rules. To give one server its own, copy it to `packs/<pack>/filter.json`. `packs/<pack>/removed.txt` lists every recipe left out and why.

- `keep` always wins. To bring back jungle doors, add `"minecraft:jungle_door"` and rebuild.
- If a kept recipe needs a removed item, that item's recipes come back automatically. Scrap that is only left over by chance does not count as a way to make it. Where any variant will do, only one comes back (oak or white if possible).
- `--everything` turns off the trimming.

Some recipes are left out because the export has no usable data for them, such as fireworks, dyeing and repairing, whose result is decided in-game.

## Recipe format
`require("csn.recipes").open()` returns a pack. `pack:make(id, kind, extras)` returns a list of recipes, or `nil, error` if they could not be fetched. Never treat an error as "no recipe".

| Field | Meaning |
|---|---|
| `id`, `m` | recipe ID and machine (`crafting`, `create:mixing`, ...) |
| `o` | outputs: `i` item or `f` fluid, `n` count or mB, `c` chance if not certain, `v` variant (guns, ammo), `nbt` item data |
| `in` | total inputs: `i`, `f` or `g` (any item in `recipe.groups[g].items`), `n`; `keep` = not used up; `nbt` = needs specific item data |
| `grid` | crafting layout; `A` is `in[1]`, `B` is `in[2]`, `.` is empty |
| `turtle` | plain crafting with a fixed result, so a crafting turtle should manage it (not tested in-game) |
| `heat`, `time`, `energy`, `mode`, `note` | machine details |
| `steps`, `loops`, `part` | sequenced assembly; `in` already includes the loops |
| `jei` | taken from JEI because the server data was unreadable (TaCZ workbenches); CSN shows these but never runs them by itself |

Known limits: returned containers such as empty buckets are not listed (the planner knows the vanilla ones), and Explosive Arsenal vat fluids show an amount of 0 because the server does not send it.

## What cannot be made
[RECIPE-AUDIT.md](RECIPE-AUDIT.md) is made with CSN's own planner. After changing a pack:
```
java -cp cobalt.jar tests/RunLua.java tests/plan_all.lua <CC lua folder> warzone > plan.txt
python tools/audit_pack.py plan.txt warzone > docs/RECIPE-AUDIT.md
```

## Tests
```
python tests/test_pack.py "path/to/export.json"
java -cp cobalt.jar tests/RunLua.java tests/test_recipes.lua <CC lua folder>
java -cp cobalt.jar tests/RunLua.java tests/test_controller.lua <CC lua folder>
```
The last two run the in-game code on CC:Tweaked's own Lua engine. Both `cobalt.jar` (`META-INF/jarjar/`) and the lua folder (`data/computercraft/lua/`) are inside the CC:Tweaked mod jar.
