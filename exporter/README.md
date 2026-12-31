# CSN Recipe Exporter 0.1.0

Client-only, Minecraft Java Edition 1.21.1, NeoForge 21.1.x.
Developed for the Create Warzone 1.5.4 / ComputerCraft Storage Network project.

**Development preview:** Java source has been checked against published Minecraft,
NeoForge and JEI APIs, but it has not been compiled or launched in Minecraft in
the supplied environment. The build encountered a network failure resolving the
NeoForge Gradle plugin. Do not rename this source archive to .jar.

## Build on Windows

1. Install a JDK 21 (not just a JRE). Verify with `java -version` and `javac -version`.
2. Extract this archive into a new directory. Open PowerShell there.
3. Run ` .\gradlew.bat build ` from the project root. Internet access to Gradle,
   NeoForge, Minecraft and JEI Maven repositories is needed on the first build.
   If the wrapper is unavailable, use installed Gradle 8.12 with `gradle build`.
4. After a successful build, use the mod JAR in `build/libs/`. Do not use a
   sources JAR. The build targets NeoForge 21.1.268 and JEI API 19.21.0.247.
5. In CurseForge open your Warzone profile, select Open Folder, copy the mod JAR
   into `mods`. Do not add it to the server. JEI is optional for the sync-only
   path; for the JEI path install a compatible 19.21+ JEI 19.x build for 1.21.1.

The build uses standard ModDevGradle; the included wrapper is Gradle 8.12.
There are no server commands, custom network payloads, permission checks,
file uploads, or server-side dependencies introduced by the exporter.
The server may still have its own client-mod restrictions; obtain permission
where required. Test in a local world before joining Warzone.

## Usage

1. Launch Minecraft and join Warzone. Wait for JEI to finish loading.
2. Type `/csnexport` in chat. This is registered as a **client** command, not an
   operator command. Keep the current world open.
3. Use `/csnexport status` to see counts or `/csnexport cancel` to stop.
4. For synchronized recipes only, use `/csnexport synced`.
5. The completion message contains the path. Open the profile directory and
   the new `csn-exports` folder. Copy the newest completed `recipes-*.json` file.

The export runs in limited batches on client ticks to reduce frame stalls.
A slow individual mod recipe may still take longer. The export is streamed
to a temporary file and renamed only on success; a completed file must have
`complete: true`. A disconnected client cancels the job. Export again after
a recipes update or server reconnect; do not change worlds during the export.

## JSON contract (schema_version 1)

Top-level fields:
- `minecraft`, `exporter`, `exported_at`, `source`: provenance.
- `server_recipe_count`: number of recipes present in the client recipe manager.
- `jei_requested`, `jei_available_at_start`: whether JEI was requested/ready.
- `server_synced`: recipes read from the current connection's recipe manager.
- `jei`: visible JEI category records, including mod-provided display recipes.
- `counts`: counts and warnings; `complete`: file was written successfully.
  A complete file may still contain per-recipe warnings, missing recipes or no JEI.

Record fields:
- `id`: actual recipe identifier when available. Some JEI recipes lack IDs;
  `display_key` is a session-local category/index key, not a persistent ID.
- `serializer`, `type`: Minecraft registry IDs if available.
- `recipe_json`: codec-serialized runtime recipe. Contains serializer-specific
  data (e.g. vanilla patterns, ingredients, Create processing duration, heat,
  chance-based outputs, fluid ingredients, sequenced assembly and loops)
  when that serializer exposes them and supports encoding.
- `item_slots`: expanded ingredients and representative result from the
  vanilla Recipe API. This is a convenience view, **not** authoritative for
  modded outputs or fluids. Empty shaped cells remain empty.
- `width`, `height`: vanilla shaped recipe grid dimensions.
- `category`, `category_title`, `category_index`: JEI provenance.
- `slots`: JEI-displayed slots, each with `role`, `index`, optional `name`,
  and `alternatives`. Alternatives within one slot are OR choices,
  not cumulative ingredients. Multiple slots may require multiple inputs.
- A stack has `kind`, registry `id`, `amount`, and optional full `stack`
  codec JSON; fluids use mB. Other JEI ingredient kinds are labeled `other`.
- `error`, `codec_error`, `raw_warning`: records requiring review.
- `planner_candidate`: conservative hint for vanilla shaped/shapeless recipes.
- `automation_ready`: always false; this exporter does not certify executable
  manufacturing plans. JEI records always have `display_only: true`.

**Do not flatten JEI recipes into automatic production blindly.** JEI can show
catalysts, correlated alternatives, tools, container returns, probabilistic
outputs and illustrative inputs. Only the original serializer data and actual
machine tests determine consumption and output semantics. Do not add JEI and
synced record counts together as unique recipes. Correlate by exact actual recipe
ID where available and keep the two source records separate. Do not assume JEI
records with no ID are unique or stable.

### KubeJS compatibility

If the multiplayer server modifies an existing recipe through KubeJS and
transmits the resulting recipe through the normal recipe sync, this exporter
reads that runtime version, not the local JAR's original recipe. JEI exports
what the local JEI runtime currently displays; it is not proof of server
authority. Custom serializers may fail to encode or may not synchronize some
fields. Server-only recipes, private scripts and conditions are not accessible
to a client, and this tool does not try to extract them. Client-only synthetic
JEI displays should be verified against actual server recipe behavior.

### Create support

No hard dependency on Create: the raw recipe serializer and JEI API handle
Create types exposed by the installed version. Export includes data for mixing,
pressing, compacting, crushing, milling, cutting, filling, draining, mechanical
crafting, sequenced assembly and other processing recipes **when exposed**.
Fluid quantities, alternatives and outputs visible in JEI are saved. Heat,
duration, probability and sequencing are kept in raw JSON where provided; they
are not inferred from graphics or guessed. Some special JEI categories may not
expose exact semantics or layouts, and the exporter reports errors rather than
inventing them.

## Convert to ComputerCraft-sized files

Full exports may be larger than the default ComputerCraft disk budget. Do not
load the entire file into a turtle. The included Python 3 utility can select
recipe ID prefixes/categories and split the selected data into small JSON pages.
It does not change recipe meanings or claim to execute recipes.

Example (replace the path with your actual export):
```powershell
python tools/pack_for_cc.py "C:\path\to\recipes-export.json" cc-recipes --prefix create: --prefix createaddition: --max-page-bytes 32768
```

Use `--source server_synced` to select only actual synchronized recipes,
`--source jei` for JEI displays, and `--category create:mixing` for a
specific category/type. The output directory must not already exist.

Each page is a JSON array, at most the requested byte size. The manifest lists
page names, count, byte size, SHA-256 hashes and the selection. Extremely large
single records are skipped and listed in oversized.json; they remain in your
original export. The manifest itself is not size-limited. Choose smaller subsets
to fit your computer's disk capacity.

For ComputerCraft, transfer the pages using a method permitted by the server
(e.g. approved HTTP hosting or the computer's filesystem). Read a single page:

```lua
local f = assert(fs.open("page-00001.json", "r"))
local records = assert(textutils.unserializeJSON(f.readAll()))
f.close()
for _, r in ipairs(records) do
  print(r.id or r.display_key or "unknown")
end
```

This does not include a full CSN crafting planner or any machine-control Lua.
Those are separate steps. Before enabling autocrafting, implement recipe-specific
adapters, reservations, exact item/component matching, remaining items, chance
outputs, and verification of machine results.

## Test status and acceptance checks

- Python paging tests: `python -m unittest discover -s tests -v` (passed here).
- Java build: attempted; dependency resolution blocked here; no compiled JAR.
- Runtime: not tested. Before trusting the exporter on Warzone, check a known
  modified recipe against JEI and test one vanilla shaped recipe, one shapeless
  recipe, one Create mixing recipe with fluid and heat, and one sequenced recipe.
  Confirm alternatives and counts, verify no recipe is scheduled from JEI alone,
  and repeat after a server recipe reload. Check warning counts.
- `examples/example.json` is a synthetic illustrative format, not Warzone data.
