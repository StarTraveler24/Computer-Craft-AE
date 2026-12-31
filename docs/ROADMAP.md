# CSN status and roadmap

**Simulated** = passes automated tests that run the real programs on CC:Tweaked's own Lua engine, against imitation chests, tanks and machines.
**In-game** = confirmed by the owner on the Warzone server. "Not tested" means exactly that.

| Feature | Since | Simulated | In-game (Warzone) |
|---|---|---|---|
| Recipes and programs from GitHub | 0.1.0 | yes | **works** |
| Controller, wired discovery, finding chests | 0.1.0 | yes | **works** |
| Storing and moving items | 0.1.0 | yes | **works** |
| Turtle and machine computers reporting in | 0.1.0 | yes | **works** |
| Crafting through several levels (shafts, cogwheels, planks, iron ingots and nuggets) | 0.1.0 | yes | **works** |
| Planning a Precision Mechanism, with spare materials for failures | 0.1.0 | yes | **works** (planning only) |
| **Making** a Precision Mechanism on one deployer and one depot | 0.2.0 | yes, restarted at each of 413 points | not tested |
| Depot bench with deployer, spout, press and saw together | 0.2.0 | yes, restarted at every point | not tested |
| Setting up and changing machines on screen, also from the controller | 0.2.0 | yes | not tested |
| All recipes kept on a big disk | 0.2.0 | yes | not tested |
| Exclusions, priorities, offline blocks, keep in stock, emergency stop | 0.1.0 | yes | not tested |
| Fluids: count, search, send to an output tank | 0.1.0 | yes | not tested |
| Mixer; mechanical crafters; belt-fed assembly line; distillation tower | 0.1.0 | yes, one imitation of each | not tested |
| Other chest-fed machines (press, saw, mill, crusher, fan, drain, furnace, electrolyzer) | 0.1.0 | same code as the mixer, no test of their own | not tested |
| Terminal computers, advanced monitors, diagnostics | 0.1.0 | yes | not tested |
| Restarts and random failures | 0.1.0 | yes, nothing lost | not tested |

Read from the installed mod files rather than guessed: Create's crafters, saws, deployers, millstones, crushing wheels, depots, basins, drains and vaults expose an inventory; basins, spouts, drains and tanks expose fluids; crafters never give items back; Petrochem's distillation controller and outputs expose fluids, and its electrolyzer exposes only energy. For the bench: a deployer above a depot uses up its item in the same tick the depot item changes, a depot takes a new item only when completely empty, and a saw gives nothing back except onto the depot in front of it.

## Next stages
1. **One Precision Mechanism on the server.** Fix whatever the real blocks do differently.
2. **More machines worked directly**, without chests: basins, millstones, crushing wheels, furnaces with their fuel.
3. **Sequences with tools that are kept**, such as a wrench held by the deployer. They are refused for now.
4. **Fluids and fuel.** Refinery modes, limits for by-products, steam and fuel supply, sending fuel to several tanks.
5. **Production.** Targets, repeating orders, priorities, time estimates, "craft as many as possible".
6. **Power and statistics.** Speed and stress readings, throughput and failure rates in logs of a fixed size.
7. **Pocket terminal** over an Ender Modem. Anyone can listen to and send on Ender Modem channels, so it needs signed messages with replay protection before it may move a single item.
8. **Warehouses and logistics.** Several sites, each with its own controller.
9. **MCNet**, optional. CSN stays usable without it.

Upgrades keep `/csn/state`. A change to its format will come with a conversion, not a reset.
