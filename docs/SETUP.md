# CSN setup

**Status: alpha.** Tested in a simulated world, not yet on the real server. Start with one spare chest and cheap items, and follow the [first test](#first-test-on-the-server).

## Install commands
Type the command on the computer it belongs to, then `reboot` (the machine and diagnostic computers have their own next step).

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
**Crafting turtle**
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua turtle
```
**Machine controller** (one computer per machine)
```
wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua machine
```
To update any of them later: `csn-update`, then `reboot`. Settings and jobs are kept. Add ` v0.1.0-alpha` after the part name to stay on this exact version; `csn-update v0.1.0-alpha` goes back to it.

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
| Machines | every turtle and machine, what it does and whether it turns |
| Storage | roles and priorities |
| Network | current problems, what is offline, recipe source, free disk |
| Setup | items kept in stock, recipe pack, scan speed, text size |
| **STOP** | freezes all item and fluid movement and switches machines off until **RESUME ALL**, also across restarts |

**Keep** on an item page makes CSN craft it whenever stock falls below the chosen amount. Yellow items are partly reserved for a job.

A single recipe already loaded into a turtle can still finish after STOP. A machine without a redstone side cannot be switched off, but gets nothing new.

## Crafting turtles
Put a crafting table in slot 1 and run `equip 1 left`. Place the turtle beside a wired modem. Add as many as you like; they share the work. Whatever is in the turtle is moved to storage.

## Machine controllers
Place the computer beside a wired modem, install, then:
```
csn-machine setup
reboot
```
It asks what the machine is, where things go in and out, and which redstone side runs it.

**Staging chests:** give each machine its own input and output (chest, barrel, depot, basin or tank), each with a modem. Never share one between machines; CSN refuses to use the second one. Leftovers in them are moved to storage.

**Redstone:** put a **clutch** in the machine's shaft and run redstone to it from the computer. A clutch stops with power, so answer `y` to "Does redstone STOP it". Leave the side empty to keep the machine always on.

**Speedometer:** if one touches the computer, CSN sees when the machine is not turning.

| Machine | Input | Output |
|---|---|---|
| Press, saw, deployer | chest feeding a belt or depot | chest catching the result |
| Mixer, press on basin | the basin | the basin, or a chest it drains into |
| Millstone, crushing wheels | chest feeding it by funnel or chute | chest below |
| Spout, drain | item chest + the spout's or drain's tank | chest, and a tank for drained fluid |
| Furnace | the furnace | the furnace. Keep it fuelled yourself |
| Distillation tower | the controller block | each output block (choose several, like `1 2 3`). Give the mode set on the controller |
| Electrolyzer | the basin under it | the same basin |
| Mechanical crafters | set up below | the chest the last crafter points into |
| Assembly line | one chest feeding the line | one chest for finished and failed items |

**Mechanical crafters:** every crafter needs its own wired modem, and a redstone side is required. Setup asks you to put one item into each crafter in turn, so it learns where each one is. One wall can make every recipe that fits inside it. Give it an output chest: crafters that find no recipe throw their items out there.

**Assembly lines:** one line makes one item (you give its name). CSN supplies all ingredients at once and counts what really comes out, so failed attempts are simply repeated. The line itself, with its deployers and belts, must sort and use the ingredients. A deployer holding a tool that is not used up must be given it by hand.

## First test on the server
1. Install **diagnostic** on a computer with a wired modem on your cable. Run `csn-diag`. Check that each block is listed and that chests show `list, pushItems, pullItems` and tanks show `tanks, pushFluid`. It changes nothing.
2. Install the **controller**. Connect one spare chest, a deposit chest and an output chest. Set the roles.
3. Put 64 cobblestone in the deposit chest. It should appear under Items. Send 10 back.
4. Press STOP, put something in the deposit chest and check it stays there. Press RESUME ALL.
5. Add a turtle. Craft 1 chest from logs.
6. During a second craft, break the controller's program with a restart (hold Ctrl+R). Check that the job finishes and nothing is missing.
7. Walk away until the area unloads, come back, and check that it carries on.
8. Add one machine, with a batch of 1.

If something is wrong, report the **Network** screen and `csn-report.txt` (`pastebin put csn-report.txt`; the paste is public and lists your blocks and contents).

## When things go wrong
| Situation | Result |
|---|---|
| Storage chunk unloads | Its items show as offline, not as gone |
| Turtle or machine unloads | The job waits and carries on when it returns |
| Controller restarts | It asks each worker what it did, puts leftovers away and continues |
| Machine interrupted at an unclear moment | CSN waits until it is quiet, collects everything and plans the rest again. It may make a few extra |
| A machine makes nothing four times | The job pauses and says which machine |
| Storage is full | Items stay where they are and a warning shows |
| Job cannot be saved (full disk) | No crafting starts |
| No internet | Storage still works. Crafting works for recipes already saved |

If the server itself crashes, Minecraft may roll chests back to its last save while computers keep newer files. CSN goes by what is really in the chests, but a job's count can then be off.

## Limits for now
- CSN never runs recipes that are only known from JEI (TaCZ workbenches), need specific item data (potions, damaged items), copy data between items, or have unknown amounts (Explosive Arsenal vats).
- Items with different data (enchanted, damaged, renamed) are stored and sent as they are, but not used as ingredients.
- Spare containers such as buckets are put back in storage, but plans do not count on them.
- Heat, power, steam and fuel for machines are up to you. CSN stores these fluids but does not burn or feed them by itself.
- One controller per cable. No wireless or pocket terminal yet.
