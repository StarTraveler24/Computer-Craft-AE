# CSN setup

**Status: alpha.** Storage and turtle crafting work on the Warzone server. The rest has passed simulated tests only; [the roadmap](ROADMAP.md) says which is which. Start with cheap items.

## Install commands
Type the command on the computer it belongs to, then `reboot` (the diagnostic computer has its own next step).

**Diagnostic computer**
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua diagnostic
```
**Central controller** (one per network, Advanced Computer)
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua controller
```
**Storage terminal** (optional extra screen, Advanced Computer)
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua terminal
```
**Pocket computer** (Advanced, crafted together with an Ender Modem)
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua pocket
```
**Crafting turtle**
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua turtle
```
**Machine computer** (only for machines switched by redstone)
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua machine
```
To update any of them later: `csn-update`, then `reboot`. Settings and jobs are kept. Add ` v0.5.2-alpha` after the part name to stay on this exact version. To go back to an older one, finish or cancel all jobs, remove machines that version did not have, then for example `csn-update v0.4.0-alpha`.

## Cables and modems
1. Put a **wired modem** on each chest, vault, tank, turtle and computer. Use the thin modem (sneak-right-click to place it on a chest) or the full-block one.
2. Join them all with **networking cable**.
3. **Right-click every modem so its ring turns red.** A dark modem means that block is invisible to CSN. Computers and turtles need this too.
4. One modem per chest, vault or tank is enough, even for big vaults.

```
 [vault]m====cable====m[deposit chest]
                |
 [controller]m==+==m[output chest]
                |
            m[turtle]     m = wired modem, ring red
```

> **Chests, barrels, shulker boxes, vaults, drawers and fluid tanks on the cable become CSN storage by themselves after about 10 seconds.** Do not connect a private chest unless you set it to `ignore` right away. Furnaces, basins, depots and unknown blocks are left alone.

## Controller
On **Storage**, tap a block to set what it is for:

| Role | Meaning |
|---|---|
| `auto` | storage blocks are used as storage, everything else is left alone |
| `storage` | always storage |
| `deposit` | emptied into storage all the time: put items here |
| `output` | things you send arrive here |
| `ignore` | reserved for you: never emptied, never filled |

You need one `deposit` chest and one `output` chest. To send fluids, also set a tank to `output`.

**Priority**: blocks with a higher number fill first and empty last. Use it for drawers or a bulk vault.

## Screens
| Screen | What it does |
|---|---|
| Items | search, tap an item, set an amount, **Send** |
| Craft | search, **Recipe** to look, **Craft** to calculate, **Start** to begin. Nothing moves before Start |
| Jobs | progress, resume, cancel (once = finish what is in the machines, twice = stop now) |
| Refinery | fuels and other fluids with change per minute, tank size, time until empty or full, towers, engines, and what holds things up |
| Stats | what was made, used, put in and taken out in the last hour, day or month, and how long each machine worked |
| Machines | every turtle and machine; add, change, test and remove machines |
| Storage | roles and priorities |
| Network | current problems, what holds work up, what happened lately, power, what is offline, free disk |
| Setup | [targets](#targets-keep-in-stock), recipe pack, scan speed, text size |
| **STOP** | freezes all item and fluid movement and switches machines off until **RESUME ALL**, also across restarts |

Yellow items are partly reserved for a job.

**Fetch** on an item page brings the chosen amount to the output chest. It uses what is in stock, crafts the rest, and keeps it reserved for you until it lies there. **Later** and **Sooner** on Jobs change which job goes first.

## Pocket computers: CSN from anywhere
*Simulated only so far.*

You need an **Ender Modem** (wireless, purple) touching the controller, in addition to its wired modem, and an **Advanced Pocket Computer** crafted together with a second Ender Modem. Update the controller to v0.5.1 or later first.

1. On the pocket computer run the install command above, then `reboot`. It asks for a code.
2. On the controller (or a terminal on the cable): **Setup**, **+ Pair a pocket computer**, then choose what it may do.
3. Type the 20 letters into the pocket computer and press Enter. The code works once, for 10 minutes. Let nobody else see it.

| May | Allows |
|---|---|
| `look` | see everything, change nothing |
| `use` | also send, fetch, craft, and manage jobs |
| `full` | also settings, machines, targets and STOP |

**Order from far away, collect at home**: open **Craft**, choose the item and amount, tap **Fetch**. The finished items wait in your output chest and the pocket computer tells you when they are ready. Tap the bottom line to dismiss a message. What you missed while it was off is told when it connects. Attach a speaker to the controller to hear it at the base.

**The base must be loaded.** CSN stops when its chunks unload. FTB Chunks in this pack allows **2 force-loaded chunks** per team by default and only keeps them loaded while a team member is online; the server may use other limits. Controller, modems, chests, machines and engines all have to be inside them. If the pocket computer keeps saying "No contact", this is the usual reason. Nothing is lost: work goes on when the base loads again.

**Security**
- Every message is encrypted and accepted once. Listening in, recording and repeating messages, or pretending to be another computer does not help an attacker. Names and computer IDs are not trusted.
- **Lost or stolen?** Setup, tap the device, **Remove**. It is worthless at once.
- Set a **PIN** there if others might pick up your pocket computer. Five wrong tries lock it until you unlock it at the controller.
- Devices can only be paired, changed or unlocked from a screen on the cable. Anyone who can touch those screens can do that, so keep them behind walls.
- The secret is stored unencrypted on both computers. Whoever can open files on the controller or the pocket computer has it.
- Somebody can still jam the radio by sending a lot of messages. CSN then closes that channel for half a minute, reports it and goes on working.

## Targets: keep in stock
Open an item or fluid, choose an amount, then:

| Button | Meaning |
|---|---|
| **Keep** | the least there should be. Below it, CSN makes more |
| **Limit** | the most. Making more fills up to here. Without **Keep** it is only a limit, useful for by-products |
| **Priority** 0-9 | higher ones are made first and get scarce ingredients |

CSN starts nothing by itself that:
- would put a by-product above its **Limit**, or needs tank or chest room that is not there;
- has no machine with power;
- uses up the reserve of something equally or more important.

The reason is shown on **Setup**, **Refinery** and the item's own page. Jobs you start yourself ignore limits and reserves, but warn you before **Start**.

By-products that only sometimes appear are not counted in advance.

**Tank sizes.** ComputerCraft cannot tell how much a tank holds. CSN learns it when the tank is full once, or you set it: Storage, the tank, **+8** (one Create tank block holds 8 buckets). Until then the size is left out and does not hold work back.

A single recipe already loaded into a turtle can still finish after STOP. A machine without a redstone side cannot be switched off, but gets nothing new.

## Crafting turtles
Put a crafting table in slot 1 and run `equip 1 left`. Place the turtle beside a wired modem. Add as many as you like; they share the work. Whatever is in the turtle is moved to storage.

## Depot bench: one deployer, one depot
CSN puts the item on the depot and hands each ingredient to the deployer itself. No belts, chests or sorting. One bench makes every sequenced assembly whose steps are all "deploying", one after another, such as the Precision Mechanism.

```
   [deployer]m   facing DOWN, turning, hand empty, no filter
      (air)      exactly one empty block
    [depot]m     nothing on it
                 m = wired modem, ring red
```
- The deployer must be in its normal **use** mode, not punch (a wrench on its hand end switches it), and must not get a redstone signal.
- Nothing else may use this deployer or depot: no funnels, belts or hoppers.
- No machine computer is needed.

**Set it up at the controller:** Machines, **+ Add a machine**, **Depot bench**. With one free deployer and one free depot on the cable both are filled in for you; otherwise choose them. Put any item on a depot to see which one it is: its contents show in the list. Then **Next**, **Next**, **Save**.

If a machine computer already uses these two blocks, open that machine instead and tap **Edit**, or choose another kind for it first.

**More stations.** Add a press, a spout or a saw, each with its **own** depot, for sequences that need them. CSN carries the item from depot to depot. Press and spout also sit two blocks above their depot. A saw faces up and points at the depot that catches its result; it is the least proven of the four.

While it works, Jobs shows the step, like "Step 7 of 15". If a step does not happen within 30 seconds the job says what to check, and after about 4 minutes it pauses. Fix it and tap **Resume**: it goes on with the same item. A failed result is stored and another attempt is made while materials last. After a restart CSN looks at the depot and the deployer to see how far it was; it never repeats a step that has happened.

Stopping a job with the second Cancel stores the unfinished item. CSN does not use such items again; put one back on the depot by hand if you want to finish it.

## Machines worked directly
Put a wired modem on the machine's own block. That is all: no chests, belts, funnels or machine computer. At the controller choose Machines, **+ Add a machine**, and the kind. If only one free block fits, CSN fills it in and you just press **Save**.

| Kind | Modem goes on | Build |
|---|---|---|
| Mixer over a basin | the basin | mixer above, turning |
| Press over a basin | the basin | press above, turning |
| Electrolyzer over a basin | the basin | electrolyzer above, powered |
| Press over a depot | the depot | press two blocks above it |
| Millstone | the millstone | turning |
| Crushing wheels | the **gap between the two wheels** (a full-block modem touching it, at the front or back), and the depot | a depot right below the gap; both wheels turning inwards |
| Furnace, blast furnace, smoker | the furnace | nothing else |
| Distillation tower | the distillation controller and **every** distillation output | see [Refinery](#refinery) |

- Nothing else may fill or empty these blocks. A basin must have no belt, chest, depot or tank beside its lower edge that it could pour into: products have to stay in the basin.
- CSN loads one recipe at a time, takes out every product (items and fluids, also by-products), and leaves the machine empty.
- A basin holds one stack of each item and 1000 mB of each fluid. A recipe that needs more is refused.
- With Petrochem, light gases leak out of an open basin. Put its basin shroud on top for recipes with gases, or the job will come up short.
- **Test the connections** also counts the block's slots. If they are not what CSN expects, the machine is refused rather than guessed at.

**Heat.** Blaze burners cannot be reached by a computer. Either fuel them yourself and set **Heat**, or let a deployer do it:
```
  [mixer]
  (air)
  [basin]m
  [burner]<-[deployer]m    in use mode, turning, pointing at the burner
```
Under Options, **Burners fed by**, choose that deployer. CSN puts fuel in its hand only while a heated recipe runs, swaps to blaze cakes for superheated ones, and takes the rest back afterwards. It loads the basin only after it has seen the burner take fuel, because the same ingredients without heat can be another recipe.

**Furnace fuel** is set under Options (charcoal at first). CSN keeps a few pieces in the furnace while it works. If fuel runs out, the job says so and goes on when there is more. Use **Keep** on charcoal to have it made in time.

A millstone and crushing wheels never give back what was put in. If one stops turning, its items stay inside and are used when it turns again.

## Refinery
CSN plans the whole chain by itself: ask for gasoline and it desalts, distills and mixes what is needed, using the server's own recipes. By-products are stored, so keep free tanks for them: **a full tank stops the tower.**

**Towers.** The mode is set by hand on each distillation controller and CSN cannot change it, so use one tower per mode and choose the same mode under Options.

| Mode | Makes | Needs |
|---|---|---|
| Flash | desalted oil into oil, light naphtha, LPG | steam. CSN supplies it from storage |
| Atmospheric | oil into oil residue, diesel, kerosene, heavy naphtha | a 3x3 tank and burning blaze burners |
| Vacuum | oil residue into heavy residue, heavy gas oil, fuel oil | burning blaze burners, and a pump that keeps taking the air out of the controller |

- Put a modem on the controller and on each output. A tower needs at least as many outputs as its recipe has products. With several towers, choose only the outputs that belong to the one you are setting up.
- Burners can be fed by deployers, as [above](#machines-worked-directly). Choose one deployer for each burner.
- Do not connect the vacuum pump's air line to CSN storage.
- A little fluid, less than one recipe, can stay in the controller. It is used next time.

**Desalting** is an electrolyzer over a basin. **Steam** is a heated mixer recipe from water. **Gasoline** is a heated mixer recipe too.

## Engines, fuel and power
**Engine or turbine, kept fuelled** (Machines, **+ Add a machine**): put a modem on the engine and choose it. CSN suggests a fuel it burns and keeps the tank filled to the amount you set. It takes only what no job has reserved. One entry can fill several engines with the same fuel.

**Making more:** when fuel or steam runs low, CSN crafts more if it has a recipe and materials. This also covers charcoal for furnaces and burners. Turn it off with "Make more when it runs out: no" if you want to keep the raw materials.

**Gauges:** under a machine's Options, **Power shown by**, choose a Speedometer, a Stressometer, or a block that stores electric power, each with its own modem. The machine gets no new work while the shaft stands still, is overstressed, or the power is out, and the job says why. Several machines can share one gauge. The readings are on the Network screen.

**Engines that run only when needed** (*simulated only so far*)

1. Put a gauge with a modem on the shaft or battery the engine feeds.
2. In the options of every machine on that shaft: **Power shown by**, choose this gauge.
3. In the engine's options: **Runs: when needed**, and **Its power shown by** the same gauge.
4. Give the engine a switch: a **Redstone Relay** (4 stone, 4 redstone, 1 wired modem) touching the engine, joined to the cable. Choose it at **Switched by relay**.

When a machine has work, CSN starts one engine, and another if the shaft stays overstressed or still. A minute after the last work they are switched off. A battery is charged when it drops below a quarter, up to nine tenths.

- A full signal **stops** small and medium Petrochem engines, and a clutch as well, so leave "Redstone signal" at "stops it" for them.
- The relay gives its signal on **all six sides**. Keep other redstone away from it. Each engine entry needs its own relay.
- Turbines ignore redstone. Put a relay and a clutch behind them, or use no relay: then CSN only stops refuelling, and the engine runs until its tank is empty. A small "Keep filled to" makes that shorter.
- If the controller itself is switched off or unloaded, a relay keeps its last signal.
- The emergency stop also switches off these engines, and stops fuel and water. Engines without a relay burn what they have.

**Steam engine boiler:** choose **Steam engine boiler, given water**, then the fluid tank the engines are attached to (with a modem), and its level. CSN gives it exactly enough water, 10 mB per tick for each level, and none when it is not needed. Heat is your job: burners under the boiler. A boiler cannot be read, so CSN does not know its real level or whether it is hot. Attach the steam engine **before** you connect the tank, otherwise it is just a storage tank.

## Find machines
Machines, **Find machines** lists machines on the cable that are not set up yet. Green ones are certain: tap one, or **Add all**. Where CSN cannot know, for example what hangs above a basin, it asks. Looking moves nothing. A machine you add is emptied into storage when it is idle, so do not add a furnace you use by hand.

## Setting up machines on screen
Used at the controller (Machines, **+ Add a machine**, or a machine and **Edit**), on its monitors and terminals, and on a machine computer.

- Type to search. Tap a row to choose it.
- Keyboard only: arrows choose a row, **Enter** uses it, **Tab** goes to the next page.
- Kinds that fit the blocks on your cable come first.
- The last page lists mistakes in red. Nothing is saved until they are gone. **Test the connections** looks into every block without moving anything.
- **Run by** says which computer switches the machine. "This controller" is enough for machines that are always on. Redstone needs a machine computer beside the clutch.
- A machine cannot be changed while a job is using it.

## Machine computers
Only needed for redstone. Place the computer beside a wired modem, install, `reboot`. It then shows up under Machines and can be set up there or on its own screen. `csn-machine setup` opens the settings again on the computer itself (hold Ctrl+T first if CSN is running).

Many machines need no chests at all: see [machines worked directly](#machines-worked-directly). The rest of this section is for the others, or for lines you already have.

**Staging chests:** give each machine its own input and output (chest, barrel, depot, basin or tank), each with a modem. Never share one between machines; CSN refuses to use the second one. Leftovers in them are moved to storage.

**Redstone:** put a **clutch** in the machine's shaft and run redstone to it from the computer. A clutch stops with power, so set Redstone to "STOPS it (clutch)". Leave the side on "none" to keep the machine always on.

**Speedometer:** if one touches the computer, CSN sees when the machine is not turning.

| Machine | Input | Output |
|---|---|---|
| Press, saw, deployer | chest feeding a belt or depot | chest catching the result |
| Mixer, press on basin | chest feeding the basin | chest it drains into |
| Millstone, crushing wheels | chest feeding it by funnel or chute | chest below |
| Spout, drain | item chest + the spout's or drain's tank | chest, and a tank for drained fluid |
| Rows of furnaces | chest feeding them | chest below. Fuel them yourself |
| Electrolyzer | the basin under it | the same basin |
| Mechanical crafters | set up below | the chest the last crafter points into |
| Assembly line | one chest feeding the line | one chest for finished and failed items |

**Mechanical crafters:** every crafter needs its own wired modem, and a redstone side is required. Setup asks you to put one item into each crafter in turn, so it learns where each one is. One wall can make every recipe that fits inside it. Give it an output chest: crafters that find no recipe throw their items out there.

**Belt-fed assembly lines:** one line makes one item (you give its name). CSN supplies all ingredients at once and counts what really comes out, so failed attempts are simply repeated. The line itself, with its deployers and belts, must sort and use the ingredients. A deployer holding a tool that is not used up must be given it by hand. For most items the [depot bench](#depot-bench-one-deployer-one-depot) is simpler.

## First test on the server
1. Install **diagnostic** on a computer with a wired modem on your cable. Run `csn-diag`. Check that each block is listed and that chests show `list, pushItems, pullItems` and tanks show `tanks, pushFluid`. It changes nothing.
2. Install the **controller**. Connect one spare chest, a deposit chest and an output chest. Set the roles.
3. Put 64 cobblestone in the deposit chest. It should appear under Items. Send 10 back.
4. Press STOP, put something in the deposit chest and check it stays there. Press RESUME ALL.
5. Add a turtle. Craft 1 chest from logs.
6. During a second craft, break the controller's program with a restart (hold Ctrl+R). Check that the job finishes and nothing is missing.
7. Walk away until the area unloads, come back, and check that it carries on.
8. Build a [depot bench](#depot-bench-one-deployer-one-depot) and craft 1 Precision Mechanism.

If something is wrong, report the **Network** screen and `csn-report.txt` (`pastebin put csn-report.txt`; the paste is public and lists your blocks and contents).

## When things go wrong
| Situation | Result |
|---|---|
| Storage chunk unloads | Its items show as offline, not as gone |
| Turtle or machine unloads | The job waits and carries on when it returns |
| Controller restarts | It asks each worker what it did, puts leftovers away and continues |
| Bench interrupted, by restart or unloading | It carries on with the same item at the same step |
| Machine interrupted at an unclear moment | CSN waits until it is quiet, collects everything and plans the rest again. It may make a few extra |
| A machine makes nothing four times | The job pauses and says which machine |
| Storage is full | Items stay where they are and a warning shows |
| Job cannot be saved (full disk) | No crafting starts |
| No internet | Storage still works. Crafting works for recipes already saved; a controller with over 20 MB of free disk saves them all |

If the server itself crashes, Minecraft may roll chests back to its last save while computers keep newer files. CSN goes by what is really in the chests, but a job's count can then be off.

## Limits for now
- CSN never runs recipes that are only known from JEI (TaCZ workbenches), need specific item data (potions, damaged items), copy data between items, or have unknown amounts (Explosive Arsenal vats).
- Items with different data (enchanted, damaged, renamed) are stored and sent as they are, but not used as ingredients.
- Spare containers such as buckets are put back in storage, but plans do not count on them.
- CSN fuels engines, furnaces and burners (with a deployer) and can switch engines, but building enough of them, and heating boilers, is up to you.
- The mode of a distillation controller, and pumping air out of a vacuum tower, are done by hand.
- One controller per cable. The controller and everything it uses must be in loaded chunks.
