# CSN setup

**Status:** tested in a simulated world, not yet on the real server. Try it with a few cheap items first.

## What you need
- 1 **Advanced Computer** for the controller, and optionally Advanced Monitors
- **Wired modems** and networking cable reaching every chest, tank, turtle and machine chest
- For crafting: a **Crafting Turtle** (a turtle with a crafting table equipped)
- For Create machines: one computer per machine

Everything must be on the same cable. **Right-click each wired modem so it turns red**, or the block stays invisible. One modem per chest, vault or tank is enough.

## 1. Controller
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua controller
reboot
```
Chests, barrels, shulker boxes, vaults, drawers and fluid tanks become storage after about 10 seconds. **Do not connect a private chest unless you want it used.** Other blocks, such as furnaces and basins, are left alone.

Open **System** and tap a block to change its role:

| Role | Meaning |
|---|---|
| `storage` | used for storage |
| `deposit` | emptied into storage all the time: put items here |
| `output` | things you request arrive here |
| `ignore` | never touched |

Set one deposit chest and one output chest. For fluids, set a tank to `output`.

## 2. Terminal
- **Items**: type to search, tap an item, choose an amount, **Send**. On a monitor, tap `Find:` for a keyboard.
- **Craft**: search, tap, choose an amount, **Craft**. This shows what it uses or what is missing. Nothing moves until **Start**.
- **Jobs**: progress, resume and cancel. Tap Cancel once to finish what is already in the machines, twice to stop at once.

Yellow items have some reserved for a job. Reserved items cannot be withdrawn from the terminal, but anyone can still take them out of the chest by hand.

## 3. Crafting turtles
Place the turtle beside a wired modem on the cable, then:
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua turtle
reboot
```
Add as many as you like. Keep the turtle's inventory for CSN: whatever is in it is moved to storage.

## 4. Create machines
Give each machine its own input and output (a chest or tank each), with modems on the cable. Put a computer beside a modem, then:
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua machine
csn-machine setup
reboot
```
Setup asks what the machine does, which blocks are its inputs and outputs, its heat, and an optional redstone side that switches it (for example through a clutch). A speedometer touching the computer lets CSN see when the machine has stopped.

- These chests are for CSN only. **Leftovers in them are moved to storage.**
- Several machines can do the same recipe type.
- Furnaces work too: choose `smelting` and keep them fuelled.

## What happens when things go wrong
| Situation | Result |
|---|---|
| Storage chunk unloads | Its items show as offline, not as gone |
| Turtle or machine unloads | The job waits and carries on when it returns |
| Controller restarts | It asks each worker what it did, puts leftovers away and continues |
| Machine interrupted at an unclear moment | CSN waits until it is quiet, collects everything and plans the rest again. It may make a few extra |
| Storage is full | Items stay where they are and a warning shows |
| Job cannot be saved (full disk) | No crafting starts |
| No internet | Storage still works. Crafting works for recipes already saved |

If the server itself crashes, Minecraft may roll chests back to its last save while computers keep newer files. CSN goes by what is really in the chests, but a job's count can then be off.

## Limits for now
- Not automated: sequenced assembly, mechanical crafters, TaCZ workbenches, recipes that need specific item data (potions, damaged items), and recipes whose product is only a chance.
- Casings are made by applying metal to wood by hand. Stock them, or set up a deployer as `create:item_application`.
- One controller per cable. No wireless or pocket terminal yet.
- Only the spare containers a turtle returns (such as buckets) are put back; they are not counted in plans.

## Tests
```
java -cp cobalt.jar tests/RunLua.java tests/test_controller.lua <CC lua folder>
```
See [RECIPE-PACKS.md](RECIPE-PACKS.md#tests) for where those two come from.
