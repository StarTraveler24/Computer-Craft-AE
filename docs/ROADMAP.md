# CSN status and roadmap

**Simulated** = passes automated tests that run the real programs on CC:Tweaked's own Lua engine, against imitation chests, tanks and machines.
**In-game** = confirmed by the owner on the Warzone server. "Not tested" means exactly that.

| Feature | Since | Simulated | In-game (Warzone) |
|---|---|---|---|
| Letting a turtle or machine join: slow servers, wrong and expired codes, a screen that says what is going on | 1.0.0-rc2 | yes, restarted at every point; also run on the computer core of CC:Tweaked 1.120.2 | **failed in rc1**, rc2 not tested |
| Installing a controller, registering the owner, chest roles, loading the Warzone pack | 1.0.0-rc1 | yes | **works** |
| One list of stored and craftable things; filters, sorting, right-click to send; First steps page | 1.0.0-rc1 | yes | not tested |
| Sand paper and other tools held by a deployer (electron tubes) | 1.0.0-rc1 | yes, restarted at every point | not tested |
| Empty buckets and bottles planned with and never dropped | 1.0.0-rc1 | yes | not tested |
| A turtle notices when the server makes something else | 1.0.0-rc1 | yes | not tested |
| 150 chests: changes by hand seen within 20 seconds | 1.0.0-rc1 | yes | not tested |
| Recipes and programs from GitHub | 0.1.0 | yes | **works** |
| Controller, wired discovery, finding chests | 0.1.0 | yes | **works** |
| Storing and moving items; deposit and output chests | 0.1.0 | yes | **works** (again with 1.0.0-rc1) |
| Turtle and machine computers reporting in | 0.1.0 | yes | **works** |
| Crafting through several levels (shafts, cogwheels, planks, iron ingots and nuggets) | 0.1.0 | yes | **works** |
| Planning a Precision Mechanism, with spare materials for failures | 0.1.0 | yes | **works** (planning only) |
| **Making** a Precision Mechanism on one deployer and one depot | 0.2.0 | yes, restarted at each of 413 points | not tested |
| Depot bench with deployer, spout, press and saw together | 0.2.0 | yes, restarted at every point | not tested |
| Setting up and changing machines on screen, also from the controller | 0.2.0 | yes | not tested |
| All recipes kept on a big disk | 0.2.0 | yes | not tested |
| Basin with a mixer or press, worked directly: items, fluids, several products | 0.3.0 | yes, restarted at each of 57 and 94 points | not tested |
| Millstone, crushing wheels, furnace, press over a depot, worked directly | 0.3.0 | yes, restarted at each of 156 points | not tested |
| Burners fuelled by a deployer, blaze cakes only when needed; furnace fuel | 0.3.0 | yes | not tested |
| Electrolyzer over a basin, blast furnace, smoker, worked directly | 0.3.0 | same code as basin and furnace, no test of their own | not tested |
| Refinery: petroleum to gasoline through desalting and flash, atmospheric and vacuum towers, with the live recipes | 0.4.0 | yes, restarted at each of 357 points | not tested |
| Engines and turbines kept fuelled; steam and fuel made when short | 0.4.0 | yes (one engine kind) | not tested |
| Work held back by a stopped shaft or empty power | 0.4.0 | yes | not tested |
| Targets with minimum, limit and priority; by-product limits; tank and chest room | 0.5.0 | yes | not tested |
| Fetching to the output chest | 0.5.0 | yes, restarted at each of 77 points | not tested |
| Refinery page, statistics, what holds work up, list of events | 0.5.0 | yes | not tested |
| Pocket computers: pairing, orders, progress, notifications, rights, removal | 0.5.1 | yes, restarted at each point of pairing on both sides | not tested |
| Radio: recorded, changed, forged and flooding messages; every 3rd to 5th message lost | 0.5.1 | yes; encryption checked against published examples | not tested |
| Accounts, roles, limits, protected items, approvals, lockdown, log | 0.6.0 | yes, every forbidden action tried for every role | not tested |
| Enrolled turtles, machines and terminals; forged, repeated and flooding messages on the cable | 0.6.0 | yes | not tested |
| Signed releases, installed in one step, with a way back | 0.6.0 | yes, power cut at each of 49 points; tampered in six ways | not tested |
| Moving from v0.5.2, and from v0.6.0 | 0.6.0, 0.7.3 | yes | not tested |
| Ctrl+T ignored on enrolled computers | 0.6.0 | yes | not tested |
| Speed of logging in and of checking a signature on the server | 0.6.0 | cannot be simulated | not tested |
| Several cables: work and public cable, links, warnings | 0.7.0 | yes, power cut at 147 points; what a stranger reaches on each cable | not tested |
| Collection points, orders set aside until collected | 0.7.0 | yes, power cut at each of 111 points | not tested |
| Departments, weekly limits, rules for mods and tags, limits for one job | 0.7.1 | yes, also with twelve requests at the same moment | not tested |
| Approval by two people | 0.7.1 | yes | not tested |
| Incidents, automatic answers, who took what | 0.7.2 | yes | not tested |
| Noticing goods that leave the chests without CSN | 0.7.2 | yes; ordinary work caused no false alarm in the tests | not tested; depends on what else touches your chests |
| Encrypted backups: making, checking, thinning out | 0.7.3 | yes, also with damaged, exchanged and missing ones; power cut at each of 16 points | not tested |
| Restoring, on the same or a new controller | 0.7.3 | yes, power cut at each of 79 points | not tested |
| Engines started by demand and stopped after it, with a relay or by withholding fuel; several engines; batteries | 0.5.2 | yes | not tested |
| Water for steam engine boilers | 0.5.2 | yes, one imitation boiler | not tested |
| Finding machines on the cable and adding them with one tap | 0.5.2 | yes | not tested |
| Jobs notice when reserved items were taken out by hand (they waited forever before) | 0.5.0 | yes | not tested |
| Exclusions, priorities, offline blocks, keep in stock, emergency stop | 0.1.0 | yes | not tested |
| Fluids: count, search, send to an output tank | 0.1.0 | yes | not tested |
| Mixer; mechanical crafters; belt-fed assembly line; distillation tower | 0.1.0 | yes, one imitation of each | not tested |
| Other chest-fed machines (press, saw, mill, crusher, fan, drain, furnace, electrolyzer) | 0.1.0 | same code as the mixer, no test of their own | not tested |
| Terminal computers, advanced monitors, diagnostics | 0.1.0 | yes | not tested |
| Restarts and random failures | 0.1.0 | yes, nothing lost | not tested |

Read from the installed mod files rather than guessed: Create's crafters, saws, deployers, millstones, crushing wheels, depots, basins, drains and vaults expose an inventory; basins, spouts, drains and tanks expose fluids; crafters never give items back; Petrochem's distillation controller and outputs expose fluids, and its electrolyzer exposes only energy. For the bench: a deployer above a depot uses up its item in the same tick the depot item changes, a depot takes a new item only when completely empty, and a saw gives nothing back except onto the depot in front of it.

For direct machines: a basin has 9 slots for ingredients and 9 for products and refuses an item in a second slot; it uses the recipe with the most ingredients it can find when it starts, so everything is loaded in one tick; millstones and crushing wheels never give back their input; wheels accept one stack while empty and drop products on a depot below; a blaze burner has no inventory, but a deployer feeds it only when it is nearly burnt out.

For power: small and medium Petrochem engines run at (15 - signal) / 15 of their speed, turbines ignore redstone; a boiler shows no contents, accepts any amount of water, and counts the best quarter second of the last two and a half; tanks never report how much they can hold.

## Adding a kind of machine
Machines are described as data in [`kinds.lua`](../computer/csn/kinds.lua): block type, slots, tanks, fuel, what can be taken back. The set-up screen, the job engine and the tests all read that list. For a mod CSN does not know, the same entries can be put in a file `/csn/state/kinds` on the controller, without changing any program:
```
{ { m = "somemod:grinding", name = "Grinder", direct = { block = "somemod:grinder$", ask = "Which grinder?",
    size = 3, slot = 1, outs = { 2, 3 }, batch = 8, hint = "Is it powered?" } } }
```
Give only numbers you have checked: put items in the block and look at `peripheral.call("somemod:grinder_0", "list")`.

## Next stages
1. **Version 1.0.** `v1.0.0-rc2` is the candidate. No new features. The [test checklist](TEST-CHECKLIST.md) is worked through on Warzone and whatever fails is fixed. When its core tests have passed, the same code becomes 1.0.
2. **Small gaps found on the way**, such as machines from [the recipe audit](RECIPE-AUDIT.md) that many items depend on.

Put off until then, and not promised: distributed factories, several sites, economy, more security, more industrial pages, MCNet.

Upgrades keep `/csn/state`. A change to its format will come with a conversion, not a reset.
