# ComputerCraft Storage Network (CSN)

An original AE2-style storage and autocrafting system for Create: Warzone 1.5.4 (Minecraft 1.21.1 / NeoForge), built around CC:Tweaked, wired inventories, fluid peripherals, Create machines and Ender Modem terminals.

## Start here
- [Engineering priorities and implementation handoff](docs/PRIORITIES.md)
- [Verified recipe analysis and Warzone findings](docs/WARZONE-FINDINGS.md)
- [Full live export and restore instructions](data/README.md)
- [Machine-readable snapshot summary](data/summary.json)
- [Recipe exporter source and usage](exporter/README.md)
- [Distributed modpack evidence](evidence/distributed-pack/README.md)

## Recipes in-game
Recipes stay on GitHub. A computer downloads only the ones it needs and saves them. Each server has its own swappable pack in `packs/`.

```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua
csn find brass
csn recipe create:shaft
```

## Storage and autocrafting
A central controller finds the chests, vaults, drawers and tanks on its cable, shows them on a touch terminal, and crafts with turtles and Create machines.

- [Setup guide: blocks, cables and install commands](docs/SETUP.md)
- [Security: accounts, devices, how to build safely, what software cannot do](docs/SECURITY.md)
- [What works, what is untested, what comes next](docs/ROADMAP.md)
- [Changelog](CHANGELOG.md)

[How recipe packs work, and how to add another server](docs/RECIPE-PACKS.md)

## Status
The user compiled exporter v0.1.0 on Windows and successfully exported 11,159 synchronized recipes and 30,394 JEI records from the multiplayer server. The full 291,887,917-byte source export is preserved losslessly in compressed parts. Recover with `python data/restore.py`. All records are retained; warnings and source provenance remain intact.

The Warzone recipe pack and the in-game recipe reader (`csn`) exist. `v0.1.0-alpha` added the storage controller, crafting planner, terminals, turtle workers, machine computers and diagnostics; its storage and turtle crafting are confirmed on the real server. `v0.2.0-alpha` added sequenced assembly on a single deployer and depot, and on-screen machine setup; `v0.3.0-alpha` works basins, millstones, crushing wheels, presses and furnaces directly through a wired modem; `v0.4.0-alpha` adds the Petrochem refinery, engine fuel and power gauges; `v0.5.0-alpha` adds production targets, statistics and a refinery page; `v0.5.1-alpha` adds paired pocket computers over an Ender Modem; `v0.5.2-alpha` runs engines and boilers only when needed and finds machines by itself; `v0.6.0-alpha` adds accounts, permissions, enrolled devices, lockdown, a security log and signed updates; `v0.7.0-alpha` adds separate cables for storage, refinery and public terminals, and personal collection points; `v0.7.1-alpha` adds departments, weekly limits and approval by two people; `v0.7.2-alpha` notices what looks wrong and keeps a list of incidents; `v0.7.3-alpha` adds encrypted backups and restoring them on a new controller. These **have so far only passed simulated tests**; [the roadmap](docs/ROADMAP.md) keeps simulated and in-game results apart. Do not interpret JEI display data as verified machine recipes. Do not alter server configuration or require operator permissions.

The repo includes original exporter project source (not the user's compiled JAR), the exact data, configuration excerpts, modpack manifest/mod list, and prioritized engineering requirements. It does not redistribute the entire Warzone pack.
