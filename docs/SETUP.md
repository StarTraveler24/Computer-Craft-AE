# CSN setup

**Status: alpha.** Storage and turtle crafting work on the Warzone server. The rest has passed simulated tests only; [the roadmap](ROADMAP.md) says which is which. Start with cheap items.

## The basic installation
This is a complete CSN. Everything else in this guide is optional.

- 1 **Advanced Computer**: the controller
- a **wired modem** on it and on every chest, joined with **networking cable**
- **chests**, barrels, vaults or drawers
- recommended: one chest to put things in, one to take things out
- for automatic crafting: 1 **crafting turtle** (a turtle with a crafting table) with a wired modem

**1. Connect.** Right-click every modem so its ring turns **red**. See [Cables and modems](#cables-and-modems).

**2. Controller.** On the computer type this, then `reboot`:
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua controller
```
**3. Owner.** It asks for your name and a password. Write the recovery code on paper.

**4. First steps.** The next screen goes through the rest. Tap a line to choose the deposit and the output chest; the list shows what is in each chest. You find this page again under **More, Setup**.

**5. Turtle.** Put a crafting table in slot 1, run `equip 1 left`, then:
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua turtle
```
After `reboot` it shows up on the first-steps page. Tap it, let it join, and type the code on the turtle.

Done. Search something on **Items**, tap it, choose an amount, **Craft**.

Before you store valuables, read the first two sections of [the security guide](SECURITY.md). Then use [the test checklist](TEST-CHECKLIST.md).

**Updating**: `csn-update`, then `reboot`, on each computer, the controller first. Accounts, devices, settings and jobs are kept, and only signed releases are installed. `csn-update back` returns to the version before. Coming from v0.5.2? [These five steps](SECURITY.md#coming-from-v052).

### Optional computers
Same command, other last word. Each then shows "Join CSN": at the controller choose **More, Security, Devices**, tap it, and type the code there.

| Last word | For |
|---|---|
| `terminal` | another screen on the cable |
| `pocket` | a pocket computer, made with an Ender Modem |
| `machine` | machines switched by redstone |
| `backup` | keeps encrypted backups |
| `diagnostic` | lists the blocks on the cable, changes nothing. Run `csn-diag` |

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

### Several cables
Optional. One cable for everything works as before. Why you may want more: [SECURITY](SECURITY.md#separate-cables).

1. Put another wired modem on a free side of the controller, with a cable that touches the first one **nowhere**.
2. **More, Security, Networks**, tap the new modem, choose what it is for. CSN restarts.

**Terminals for others**: right-click the controller's modem until it is **dark**. The terminal's own modem must be red. Enroll the terminal under **More, Security, Devices**.

**Refinery or power apart**: put the machines on the new cable, and between the cables
- one chest with a modem of **each** cable on it, for items
- one tank with both modems for **each** fluid a recipe needs at the same time

Both modems of a link must be red, and the link empty. Then **More, Security, Networks**, the work cable, **+ Add a link**, and tap the block's name on each cable. CSN puts one item or 1 mB in to check that both names are the same block, and takes it back. All blocks of one machine must be on one cable. Gauges and relays need no link. This makes loading slower by a few game ticks for each move.

Going back to v0.6.0 with several modems: that version uses the modem with the most blocks. Take the others off first.

### Collection points
1. Connect a chest, barrel or tank to the storage cable.
2. **Storage**, tap it, **Station**, then **Whose collection point?** and tap the people. To lend it, type hours first and tap the name in the lower list.
3. Their orders go there from now on. **Fetch** makes it and keeps it in the storage: open **Jobs**, tap the order, **Collect now** when you stand there. **Give back** makes it stock again. **Send** puts things out at once.

An order nobody collects is stock again after 3 days (Settings). "Orders: are put in at once" on its page skips the waiting. People without a collection point use the shared output chest. To allow only collection points, set the shared chest to **ignore**.

### Backups
1. Put a computer with a red wired modem on the **storage cable**, in another room or chunk than the controller if you can. Run the install command for a backup computer, `reboot`, and enroll it under **More, Security, Devices**. Two in different places are better.
2. At the controller's own screen: **More, Security, Backups, Make a backup code**. Write it on paper.
3. **Back up now**. After that it happens by itself.

Going back, and what to do with a new controller: [SECURITY](SECURITY.md#backups).

## Controller
On **More, Storage**, tap a block to set what it is for:

| Role | Meaning |
|---|---|
| `auto` | storage blocks are used as storage, everything else is left alone |
| `storage` | always storage |
| `deposit` | emptied into storage all the time: put items here |
| `output` | things you send arrive here |
| `ignore` | reserved for you: never emptied, never filled |

One `deposit` and one `output` chest make life easier. To send fluids, also set a tank to `output`.

**Priority**: blocks with a higher number fill first and empty last. Use it for drawers or a bulk vault.

## Screens
| Screen | What it does |
|---|---|
| Items | everything stored, and everything that can be crafted |
| Jobs | progress of each step, resume, cancel (once = finish what is in the machines, twice = stop now) |
| Stock | [targets](#targets-keep-in-stock): what CSN keeps in stock, and why it is not making more |
| Machines | every turtle and machine; find, add, change, test and remove machines |
| More | the pages below |
| **Lock** | logs you out |
| **STOP** | freezes all item and fluid movement and switches machines off until **RESUME ALL**, also across restarts |

Under **More**: **Storage** (roles and priorities), **Setup** (first steps, recipe pack, scan speed, text size), **Network** (problems, what holds work up, power, what is offline), **Stats**, **Refinery**, and [**Security**](SECURITY.md).

**Items**
- Type to search. All words must fit. `@create` shows one mod.
- **Show** switches between all, stored and craftable. **Sort** goes through amount, name and mod. Without a search, things you have none of are left out.
- **Right-click** sends a stack at once. On a monitor or pocket computer, tap and use **Send**.
- Tap an item, choose an amount, then **Send**, **Craft** or **Fetch**. **Craft** shows the plan first: what is missing and why, what is used, every step, and what else comes out. Nothing moves before **Start**.
- **Options** has the limit, the priority and the protection of an item.

Yellow items are partly reserved for a job.

**Fetch** on an item page brings the chosen amount to the output chest. It uses what is in stock, crafts the rest, and keeps it reserved for you until it lies there. **Later** and **Sooner** on Jobs change which job goes first.

## Pocket computers: CSN from anywhere

**Pending a signed release and Warzone testing.** The existing signed rc1 does not have the possession lock or personal delivery described below.

You need an **Ender Modem** on the controller, an **Advanced Pocket Computer** crafted with a second Ender Modem, a linked **Advanced Peripherals Inventory Manager** for each player, and a **Player Detector**. All personal-inventory blocks must be within protected claims. Do not put them on the usual storage cable.

1. Link a Memory Card to the intended Minecraft player and insert it into that player's Inventory Manager.
2. Put the Inventory Manager and Player Detector on a separate wired cable to a spare controller side. Activate the modems exposing those two blocks, but keep the controller's modem on this cable **dark**. In **More, Security, Networks** set this cable to **off**. It must contain only Inventory Managers and Player Detectors. No chest modem, other computer, or other cable may join this cable.
3. On the pocket computer install the signed release when available, then `reboot`. At the controller: **More, Security, Devices, + Pair a pocket computer**. Choose its maximum rights (use/member rather than owner/full for a carried terminal).
4. Type the one-time enrollment code into the pocket. It will show **Pocket locked** with its Computer ID. Keep this exact pocket in the actual player's main inventory.
5. For optional direct item delivery: place a **single chest or barrel** next to the manager, with its wired modem on the **storage cable only**. Make it a collection point assigned solely to the matching account, with no guests or departments. Put exactly one plain, cheap marker item in it. Note the peripheral name and the direction of the chest from the Inventory Manager (up/down/north/south/east/west).
6. At the controller's own screen, sign in as owner. Open **More, Security, Devices**, choose the new pocket, then **Bind player and pocket**. Enter the player's Minecraft name (matching their CSN account), the ID shown on the pocket, the Inventory Manager and Player Detector peripheral names, and optionally the collection chest name and direction. The controller verifies the linked card, player UUID, health, actual pocket item and marker. Remove the marker before use.
7. Log in with your individual CSN password. Previously paired pockets also need binding. All pockets without a valid binding are denied access.

**To inventory** on a stored, plain item sends up to 64 items directly to empty main inventory slots, subject to the normal withdrawal limits, item protections and approval rules. No items are ever pulled out of your personal inventory or shared as stock. If the backpack is full, collect the remainder from your protected chest. Empty the chest before the next direct delivery. **Fetch** still crafts items for collection; retrieve from storage once they are available.

**Death, drop, theft, logout, missing manager, or unverifiable possession:** the controller locks a bound pocket and revokes its connection and screens when detected. Recovery requires the owner to remove its enrollment and pair it again with a fresh code at the controller. There is no client-only unlock. See [security details](SECURITY.md#pocket-possession-and-personal-delivery).

**The base must be loaded.** CSN stops when its chunks unload. Warzone reportedly disallows forced chunk loading. Keep a teammate near the base if required and allowed by the server. Controller, modems, chests, machines and engines all have to be inside them. If the pocket computer keeps saying "No contact", this is the usual reason. Nothing is lost: work goes on when the base loads again.

**Lost or stolen?** Security, Devices, tap it, **Remove**. It is worthless at once. More in [the security guide](SECURITY.md#devices).

## Targets: keep in stock
Open an item or fluid, choose an amount, then:

**Limit** and **Priority** are behind **Options**.

| Button | Meaning |
|---|---|
| **Keep** | the least there should be. Below it, CSN makes more |
| **Limit** | the most. Making more fills up to here. Without **Keep** it is only a limit, useful for by-products |
| **Priority** 0-9 | higher ones are made first and get scarce ingredients |

CSN starts nothing by itself that:
- would put a by-product above its **Limit**, or needs tank or chest room that is not there;
- has no machine with power;
- uses up the reserve of something equally or more important.

The reason is shown on **Stock**, **Refinery** and the item's own page. Jobs you start yourself ignore limits and reserves, but warn you before **Start**.

By-products that only sometimes appear are not counted in advance.

**Tank sizes.** ComputerCraft cannot tell how much a tank holds. CSN learns it when the tank is full once, or you set it: Storage, the tank, **+8** (one Create tank block holds 8 buckets). Until then the size is left out and does not hold work back.

A single recipe already loaded into a turtle can still finish after STOP. A machine without a redstone side cannot be switched off, but gets nothing new.

## Crafting turtles
Add as many as you like; they share the work. Whatever is in a turtle is moved to storage. Empty buckets and bottles go back to the storage and are used again.

If the server makes something else than the recipe says, the job pauses and names it, instead of using up more.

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

**Tools.** For polishing, CSN gives the deployer **sand paper** (any of the three kinds), makes it if there is none, uses started pieces first and takes the rest back. Recipes where the deployer holds an axe or another tool that is not used up work the same way. This is how electron tubes get their polished rose quartz.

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
Only needed for redstone. Place the computer beside a wired modem, install, `reboot`. Enroll it (More, Security, Devices). It then shows up under Machines and can be set up there or on its own screen. Settings changed on the machine computer itself are used only after somebody accepts them under Machines.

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
Follow [the test checklist](TEST-CHECKLIST.md).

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
- Empty vanilla buckets and bottles are planned with. Empty containers of other mods are stored when they turn up, but plans do not count on them.
- What cannot be made automatically, and why, is listed in [the recipe audit](RECIPE-AUDIT.md).
- CSN fuels engines, furnaces and burners (with a deployer) and can switch engines, but building enough of them, and heating boilers, is up to you.
- The mode of a distillation controller, and pumping air out of a vacuum tower, are done by hand.
- One controller per cable. The controller and everything it uses must be in loaded chunks.
