# Warzone evidence and implementation facts

Snapshot: 2026-12-31 05:36 UTC (2026-12-31 00:36 EST). Exporter 0.1.0, Minecraft 1.21.1. Pack distributed as Create Warzone 1.5.4. Separate verified live-export data, distributed config evidence, upstream source behavior and player-reported observations. The server may override distributed settings; use the live recipes and test actual machinery.

## Live export statistics
- 11,159 unique synchronized IDs, 30,394 JEI display records, 41,553 total records (not unique recipes).
- 7,214 synchronized records contain codec JSON; 3,945 warnings (3,628 codec errors; 317 extraction errors); 10,842 have item slot data.
- 3,542 sync codec warnings say Cannot encode unpacked recipe, including 3,313 standard shaped recipes and 165 mechanical crafting records. 86 other codec warnings are cutting recipe output validation. 317 errors are UnsupportedOperationException.
- JEI 7,551 warnings (7,236 codec errors, 315 raw warnings); 23,592 records with an ID, 17,516 distinct IDs, 6,802 ID-less records. 10,361 IDs overlap synchronized data; 7,155 JEI-only distinct IDs; 798 sync IDs not present in JEI. 3,857 sync IDs lacking codec JSON match at least one JEI ID. JEI records are display data, not proof of server authority.
- 1,805 planner_candidate hints from synchronized shapeless recipes; none of the exporter records certify automation_ready. 95 synchronized IDs start kubejs:; additional modifications may retain original IDs.

| Type | Sync records | Raw JSON |
|---|---:|---:|
| minecraft:crafting | 5373 | 1996 |
| minecraft:stonecutting | 2244 | 2244 |
| create:cutting | 399 | 399 |
| create:deploying | 233 | 233 |
| create:mixing | 210 | 210 |
| create:sequenced_assembly | 185 | 185 |
| create:mechanical_crafting | 165 | 0 |
| minecraft:smelting | 138 | 138 |
| minecraft:blasting | 35 | 35 |
| create:crushing | 96 | 96 |
| create:milling | 58 | 58 |
| create:filling | 51 | 51 |
| create:emptying | 6 | 6 |
| create:compacting | 49 | 49 |
| create:pressing | 38 | 38 |
| petrochem:distilling | 3 | 3 |
| petrochem:electrolyzing | 2 | 2 |

## Petrochem 1.3.3 live recipes and fuel
- Electrolyzing 500 mB petroleum -> 500 mB desalted oil + 50% chance salt dust.
- Flash 1200 mB desalted oil -> 1000 mB oil, 200 mB light naphtha, 200 mB LPG. Player reports separate 500 mB steam utility; not present in serialized recipe ingredients.
- Atmospheric 2000 mB oil -> 800 mB residue, 400 mB refined diesel, 300 mB kerosene, 500 mB heavy naphtha.
- Vacuum 800 mB residue -> 200 mB heavy residue, 300 mB heavy gas oil, 300 mB fuel oil.
- Distributed recipe JAR inspection: heated mixing 300 heavy gas oil + 500 heavy naphtha -> 800 gasoline; compacting 600 heavy residue -> 2 petroleum coke + 400 fuel oil; heated mixing 300 fuel oil + 50 LPG -> 2 asphalt + 100 lubricant; heated mixing 500 light naphtha -> 500 plastic. All fluid quantities in mB; consult live data for exact recipe.
- Distributed KubeJS adds 1000 mB Petrochem kerosene -> 1000 mB aviation kerosene via Create mixing. See original live export and config provenance.
- Distributed config diesel coefficient 1536 SU/RPM, 98,304 at 64 RPM; gasoline 128 coefficient, source normalizes capacity to 256 RPM = 32,768 SU independent of RPM. Gas turbine 128 FE/t.
- Live fuel recipe duration per mB: refined diesel 5 ticks, fuel oil 3 ticks, petroleum 1 tick, gasoline 12 ticks, kerosene 15 ticks. Upstream consumption uses max(load,0.5) for diesel and max(load,0.3) gasoline; raw rates at full load respectively .2, .3333, 1, .08333, .06667 mB/t. LPG 0.1 mB/t; steam 500 mB/t based on distributed turbine recipes. Player observed 0.1 mB/t diesel; consistent with light load, not evidence of a fuel recipe buff. Verify exact server settings.
- Player reported petroleum shop selling price approximately 4 spurs per bucket (not confirmed), production 1 bucket per 5 seconds = 200 mB/s, 720 buckets/h, 2,880 spurs/h and 69,120 spurs/24h gross if sold at that rate. Server may require manual sales; no claim of automated sale.

## CC and logistics
- Official CC:Tweaked Ender Modem no range limit, cross-dimension; both endpoints running. Ordinary wireless 6000 blocks clear weather, 1000 low-altitude storm/6000 high-altitude storm in distributed config. Wireless data does not itself transfer inventory. Wired modems connect networked inventories/peripherals. Verify getNames/getMethods and API returns in-game.
- AP player detector max range -1 in distributed config; geo scanner scans blocks (not general entities). Sensor integration not required for CSN MVP.
- Player reports no force-loaded chunks; moving physics-object turtle loses program beyond loaded area. No assumption of unattended remote operation. Use presence/status and safe interruption.
- Named minecart contraptions persist names on placement/wrench pickup in upstream Create 1.21.1 MinecartContraptionItem source; CC inventory getItemDetail can expose displayName. Test stored fluids and item identity in actual server. See https://github.com/Creators-of-Create/Create/blob/mc1.21.1/dev/src/main/java/com/simibubi/create/content/contraptions/mounted/MinecartContraptionItem.java
- Mechanical crafter: exact shape, arrows converge to one output, powered rotation, covered unused slots or redstone pulse. Exact full occupied configuration should start automatically. Do not infer actual machine layout from JEI without validation.
- User previously used ender-modem network, advanced computers, wired modems, relay bottom outputs, and physics objects. CSN needs independent, explicitly registered storage/worker peripherals.
- Server constraints reported: infinite lava disabled outside Nether, infinite lava cauldrons removed, End disabled, no forced chunk loading, server closes when empty. Respect server/client mod whitelist and rules.

## Sources and scope
Live export is the primary recipe snapshot; distributed pack settings are not proof of current server settings. Exporter successfully compiled on Windows and ran live; JSON complete=true. Previous source README noted local Java build tooling blocked; this is superseded by user's successful build/export evidence, not by an independent runtime test here. Compiled JAR was created on user's PC and wasn't uploaded to this conversation. No server admin/config access.
