# ComputerCraft Storage Network (CSN)

An original AE2-style storage and autocrafting system for Create: Warzone 1.5.4 (Minecraft 1.21.1 / NeoForge), built around CC:Tweaked, wired inventories, fluid peripherals, Create machines and Ender Modem terminals.

All chests, vaults, drawers and tanks on one cable become one storage with a searchable terminal. What is missing is crafted, through as many steps as it takes, by turtles and Create machines, with the server's own recipes.

## Install
One Advanced Computer, wired modems and cable, chests, and a crafting turtle if you want crafting. On the computer:
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua controller
```
The screen leads you through the rest. [Setup guide](docs/SETUP.md)

- [What works, and what is only simulated](docs/ROADMAP.md)
- [Test checklist for the server](docs/TEST-CHECKLIST.md)
- [What cannot be crafted automatically, and why](docs/RECIPE-AUDIT.md)
- [Security: accounts, devices, how to build safely, what software cannot do](docs/SECURITY.md)
- [Changelog](CHANGELOG.md)

## Recipes
Recipes stay on GitHub. A computer downloads only the ones it needs and saves them. Each server has its own pack in `packs/`. [How packs work, and how to add another server](docs/RECIPE-PACKS.md)

To look recipes up on any computer:
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua
csn find brass
csn recipe create:shaft
```

## Background
- [Verified recipe analysis and Warzone findings](docs/WARZONE-FINDINGS.md)
- [Full live export and restore instructions](data/README.md), [summary](data/summary.json)
- [Recipe exporter source and usage](exporter/README.md)
- [Distributed modpack evidence](evidence/distributed-pack/README.md)
- [Original engineering priorities](docs/PRIORITIES.md)

## Status
The user compiled exporter v0.1.0 on Windows and successfully exported 11,159 synchronized recipes and 30,394 JEI records from the multiplayer server. The full 291,887,917-byte source export is preserved losslessly in compressed parts. Recover with `python data/restore.py`. All records are retained; warnings and source provenance remain intact.

`v1.0.0-rc2` is the candidate for the first stable version. Storage, sending and turtle crafting were confirmed on the real server with `v0.1.0-alpha`; installing, registering the owner, deposits and withdrawals with `v1.0.0-rc1`. Letting a turtle join failed there and was reworked in `v1.0.0-rc2`. Everything added or changed since **has so far only passed simulated tests**; [the roadmap](docs/ROADMAP.md) keeps the two apart. Do not interpret JEI display data as verified machine recipes. Do not alter server configuration or require operator permissions.

The repo includes original exporter project source (not the user's compiled JAR), the exact data, configuration excerpts, modpack manifest/mod list, and prioritized engineering requirements. It does not redistribute the entire Warzone pack.
