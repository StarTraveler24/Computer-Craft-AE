# ComputerCraft Storage Network (CSN)

An original AE2-style storage and autocrafting system for Create: Warzone 1.5.4 (Minecraft 1.21.1 / NeoForge), built around CC:Tweaked, wired inventories, fluid peripherals, Create machines and Ender Modem terminals.

## Start here
- [Engineering priorities and implementation handoff](docs/PRIORITIES.md)
- [Verified recipe analysis and Warzone findings](docs/WARZONE-FINDINGS.md)
- [Full live export and restore instructions](data/README.md)
- [Machine-readable snapshot summary](data/summary.json)
- [Recipe exporter source and usage](exporter/README.md)
- [Distributed modpack evidence](evidence/distributed-pack/README.md)

## Status
The user compiled exporter v0.1.0 on Windows and successfully exported 11,159 synchronized recipes and 30,394 JEI records from the multiplayer server. The full 291,887,917-byte source export is preserved losslessly in compressed parts. Recover with `python data/restore.py`. All records are retained; warnings and source provenance remain intact.

No runtime CSN controller, planner, machine adapter or terminal is implemented yet. The initial task is an offline normalized database and a reliable storage/crafting MVP. Do not interpret JEI display data as verified machine recipes. Do not alter server configuration or require operator permissions.

The repo includes original exporter project source (not the user's compiled JAR), the exact data, configuration excerpts, modpack manifest/mod list, and prioritized engineering requirements. It does not redistribute the entire Warzone pack.
