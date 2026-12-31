# CSN status and roadmap

**Simulated** = passes automated tests that run the real programs on CC:Tweaked's own Lua engine, against imitation chests, tanks and machines.
**In-game** = seen working on the Warzone server. Nothing has reached this yet.

## v0.1.0-alpha
| Feature | Simulated | In-game |
|---|---|---|
| Find chests, vaults, drawers and tanks; roles, exclusions, priorities | yes | not tested |
| Search, deposit, send items | yes | not tested |
| Fluids: count, search, send to an output tank | yes | not tested |
| Unloaded blocks shown as offline | yes | not tested |
| Crafting with several turtles, reservations, cancel, resume | yes | not tested |
| Keep in stock; emergency stop | yes | not tested |
| Mixer; mechanical crafters; assembly line; distillation tower | yes, one imitation of each | not tested |
| Press, saw, deployer, mill, crusher, fan, spout, drain, furnace, electrolyzer | uses the same code as the mixer, no test of its own | not tested |
| Terminal computers and advanced monitors | yes | not tested |
| Diagnostics, machine setup, installer | yes | not tested |
| Restart at every step (213 points), 40 random runs of failures | yes, nothing lost | not tested |
| Recipes from GitHub | yes | not tested; needs HTTP on the server |

Read from the installed mod files rather than guessed: Create's crafters, saws, deployers, millstones, crushing wheels, depots, basins, drains and vaults expose an inventory; basins, spouts, drains and tanks expose fluids; crafters never give items back; Petrochem's distillation controller and outputs expose fluids, and its electrolyzer exposes only energy.

## Next stages
1. **Fix what the first server test finds.** Real blocks come before new features.
2. **Fluids and refining.** Upper limits for by-products, steam and fuel supply, pausing a refinery when a product tank is full.
3. **Pocket terminal.** Advanced Pocket Computer over an Ender Modem. Anyone can listen to and send on Ender Modem channels, so this needs signed messages with replay protection before it may move a single item.
4. **More automation.** Item data in recipes, returned containers in plans, machine queues by priority, recipe favourites.
5. **Scale.** Measure large networks on the server, then spread the scanning over several computers if needed.

Upgrades keep `/csn/state`. A change to its format will come with a conversion, not a reset.
