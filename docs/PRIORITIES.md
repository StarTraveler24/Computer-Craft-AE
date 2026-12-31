# CSN engineering priorities and implementation handoff

## Mission
Build an original ComputerCraft storage and autocrafting network with AE2-like functionality, without requiring AE2 as a dependency or server-side installation. Target Create: Warzone 1.5.4, Minecraft 1.21.1 / NeoForge 21.1.x. The client exporter compiled successfully on the user's PC and produced the live multiplayer dataset. No runtime CSN has been implemented or tested yet.

## P0 — data fidelity and bounded storage
- Reconstruct the exact raw export using data/restore.py; verify hashes. Never change the source snapshot. Import subsequent snapshots by revision.
- Write a reproducible Python importer; server_synced is authoritative for recipes the client received. Match JEI records by exact ID, keep category/provenance separate, never infer equivalence from output alone. JEI-only/synthetic displays are research candidates, not executable recipes.
- Recover standard shaped recipes only after checking width × height and indexed slots (including empty slots), input alternative semantics and a deterministic output. Mechanical crafting fallback needs separate geometry verification; all 165 lack raw JSON.
- Preserve registry IDs, fluid amounts in mB, components/NBT, alternatives (OR within a slot), stack counts, catalysts, tools, returned containers, probabilities, heat requirements, processing time, intermediate/loop phases and multiple outputs. Do not auto-enable ambiguous recipes, unknown serializers, special/dynamic recipes, or chance outputs as assured yields.
- Deduplicate source ID records, keep alternative recipes by ID, and produce an explicitly versioned normalized schema with per-record confidence and reasons for quarantining.
- Index recipe outputs and ingredient alternatives; split into small pages/shards and expose lazy loading. Do not load 292 MB in any CC machine. Measure default CC filesystem limit and memory on server, do not demand changes. Recipe nodes distributed if needed, central cache limited. Measure HTTP availability and permitted deployment; keep offline/disconnected fallback. Existing exporter/tools/pack_for_cc.py pages records but is not a normalized compiler.
- Tests: compare known server modified recipes to JEI, check 3x3 holes and mirrored layouts, item/fluid amounts, data components, multi-output, chance yields, cycles, duplicate IDs, corrupt page checksums, interrupted import.

## P1 — storage and terminal MVP
- Advanced computer coordinator plus wired modems connecting chests, vaults, drawers, tanks and dedicated I/O containers. Discover peripheral types and methods at runtime. Classify storage versus staging/outputs; no transfers into an unregistered or ambiguous peripheral.
- Maintain physical source of truth; incremental polling with bounded work; exact item identity including NBT/component fingerprints where exposed. Treat item inventories and fluid inventories independently. Record available and reserved amounts; track missing/disconnected peripherals without assuming empty.
- Provide searchable, paged, sortable inventory, item/fluid counts, transfer requests into dedicated output inventories, deposit intake, jobs/status and meaningful errors. Distinct interface, not a pixel copy of AE2.
- Advanced monitor terminal and Advanced Pocket Computer over authenticated Ender Modem messages. Requests include request IDs, timeouts, replay protection, authorization and retry semantics; no unauthenticated remote commands. Wired network physically connected; wireless is command/data only, not direct items/fluid transport.
- Test multiple storage nodes, partial transfers, max stacks, output-full, disconnect/rejoin, duplicate requests, unauthorized requests. Never move user stock without explicit requested or configured operation.

## P2 — recursive crafting planner + turtle worker
- Plan before execution: expand dependencies, use stored materials first, select available alternatives, detect cycles and bound search, round batches, track byproducts and reservations. Provide preview of missing materials, workstations and quantities.
- Start with vanilla shaped/shapeless deterministic recipes and one crafting turtle worker. Use proper 3x3 turtle grid, verify each reserved ingredient and actual result, manage leftovers and returned containers. Never guess missing recipe data. Recipes with complex components/tools remain manual until verified.
- Worker protocol: queue, lease, heartbeat, idempotent task ID, explicit preflight, exact staged inputs, output validation, result acknowledgement. One task per machine; safe retry only after reconciliation. Durable atomic journal; on restart inspect actual inventory and machine state, do not repeat uncertain operations blindly.
- Add batch/rate limits, cancellation safe points, partial failure recovery and replenishment thresholds. Avoid console spam, tight loops and excessive network messages.

## P3 — Create and fluid machine adapters
- Start with deterministic pressing, cutting, crushing/milling, compacting, mixing and filling/draining; then furnaces/stonecutting. Each adapter registers physical inputs, outputs, fluid ports, controls, capabilities, supported recipe IDs, throughput and test results. Machine recipes are not interchangeable with generic turtle crafting.
- Control heat, RPM and availability via exposed peripherals or redstone relays where supported. Separate fluids with tanks and filtering; verify tank capacity and exact transfer methods. Keep input/output staging isolated; guard byproducts, clogging and missing resources.
- Mechanical crafter layouts and recipes bigger than 3x3 require configured grids and exact arrows; use only verified layouts. Sequenced assembly needs tracking of transitional item and loop count, deploying tools may not be consumed, chance outputs require measured accounting.
- Petrochem: desalting, flash/atmospheric/vacuum distillation, byproducts, steam, fuel use, tank thresholds and power demand. Do not assume a fluid listed as the primary ingredient is the only machine utility. Use the actual live-export recipes and confirm heat/steam/RPM in game.
- Continuous stock maintenance and refinery controller are later additions. Monitor fuel reserve and shutdown unused power sources instead of wasting minimum idle fuel.

## P4 — remote delivery, portability and scale
- Ender Modems send data across dimensions without range limits, but both computers need to be running. No force loading per user report; remote requests must distinguish offline vs zero stock.
- Consider user-carried turtles that record return coordinates, teleport to previously registered locations, retrieve items and return only within verified teleport mechanics and server rules. Do not assume arbitrary coordinate teleport, or movable contraption chunk loaders.
- Fluids: test named minecart contraption with tanks, wrench pickup, placement, and retrieval without contents loss. Names persist in upstream 1.21.1 Create source, but server behavior still needs verification. Item transport carrying tank contraptions is not native wireless fluid transfer.
- Prefer actual inventory APIs for transfers. For physics objects and radio-kinetic links, discover supported interfaces on the installed mods rather than inventing API methods. Keep fluid delivery manual if not reliably automatable.

## Definition of done for every milestone
Reproducible build/install, Lua tests with mocked peripherals, documented in-game survival setup, exact hardware and commands, explicit unverified assumptions, restart/disconnect and no-loss tests; no claims of server testing without evidence. No additional server mods, operator permissions, config changes or bypassing server limits. Follow server's mod whitelist and rules.

## Suggested repository structure for next implementation
```
importer/         normalization, sharding, indices, tests
runtime/          coordinator, storage index, planner, scheduler
runtime/adapters/ machine-specific drivers and workers
terminal/         advanced monitor and pocket client
tests/            fixtures, mocks, acceptance tests
docs/             setup, peripheral discovery, troubleshooting
data/             original export, provenance, checksums, optional generated fixtures
exporter/         original client mod source and Python paging utility
```
