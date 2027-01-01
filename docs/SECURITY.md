# CSN security

**Status: alpha.** Everything here has passed simulated attacks ([results](#test-results)). Nothing of it has been confirmed on the Warzone server yet.

On the screen, **Security** is under **More**.

CSN decides who may use *CSN*. It cannot decide who may use your cable. Read the next section first; it matters more than any password.

## What software cannot do
1. **Whoever gets a computer onto the storage cable can empty your chests without asking CSN.** CC:Tweaked lets every computer on a cable call `pushItems` on every chest on it. No password, key or program changes that. A turtle with a modem or somebody breaking a wall is enough.
2. **Whoever can use the shell or read the files of a CSN computer owns it.** Device secrets are stored readable, because the computer has to use them by itself after a restart. Encrypting them would only hide the key next to the lock.
3. **Any computer on the cable can switch off or restart the others** through the `computer` peripheral. CSN recovers, but cannot prevent it.
4. **Anyone can jam radio** by sending a lot. Storage and crafting go on; pocket computers lose contact.
5. **Server operators** can read and change everything.

So: walls, claims and separate cables protect the chests. CSN protects everything that goes through CSN.

## How to build it
```
   OUTSIDE (anyone)        |  YOUR CLAIM, closed room, chunk loaded
                           |
 [deposit chest]--hopper---+->[deposit]m===+===m[vaults, chests, tanks]
                           |               |
 [public chest]<--hopper---+--[output]m====+===m[machines, turtles]
                           |               |
                           |        [controller]m   (Ender Modem on it)
                           |
  [pocket computer] ~ ~ ~ encrypted radio ~ ~ ~ ^
```
- **No cable, modem or CSN computer where others can reach it.** Goods cross the wall by hopper, chute or belt, never by cable. That is what the deposit and output chests are for.
- Keep the whole cable inside chunks your team has **claimed**, where the server allows it. Deny block use and breaking to everybody else, and check explosions.
- The **controller** is the most important block. Put it in the innermost room.
- **Screens for guests**: use a pocket computer, or a terminal on a [public cable](#separate-cables). A terminal on the storage cable belongs inside.
- Do not connect another faction's or a shared cable to yours. If you must exchange goods, use one chest with a hopper on each side.
- Keep the owner's account for owning. Use an operator or member account on pocket computers you carry around.

## Separate cables
What CC:Tweaked does (read in the source of 1.120.2, the server's version):
- A computer reaches only what is on a cable its own modem touches. Two modems on one computer do **not** join their cables.
- `pushItems` and `pullItems` find only blocks on the *same* cable, whoever calls them.
- A modem that is **red** also offers the computer behind it to everybody on that cable, who can switch it off or restart it. A **dark** modem still works for the controller.
- Two **full-block** modems next to each other, or two cables that touch, are one cable.

So the controller can stand between several cables, and somebody who gets at one of them gets at that one only:

```
 [storage, turtles]===m[controller]m---[terminals for others]      public
                            m
                            |
 [link chest, link tanks]===+===[refinery machines]                 work
   (a modem of each cable)
```
| Use | What CSN does with it | What an intruder on that cable gets |
|---|---|---|
| storage | everything | **everything in it** |
| work | machines, gauges, relays; never storage | what is in the machines and, for a moment, in the links |
| public | talks to enrolled terminals; never touches a block | nothing; can disturb the terminals |
| off | no ordinary CSN storage/work/terminal traffic; dedicated AP possession checks only when configured | **raw AP access if you put an Inventory Manager here** |

Rules for building:
1. Leave **an empty block** between cables of different use everywhere, and never put two full-block modems side by side.
2. The controller's modem on a public cable must be **dark**. CSN warns when it is red. It may be dark on the other cables too.
3. Put no chest and no wireless modem on a public cable.
4. The storage cable still needs walls and a claim. Separate cables make the dangerous part smaller; they do not remove it.

**Security, Networks** shows each cable, warns when two are connected, and lists computers nobody let in. A computer with a dark modem is **not** in that list and can still empty every chest on its cable. Setting it up: [SETUP](SETUP.md#several-cables).

## Collection points
A collection point is a chest, barrel or tank given to certain people ([SETUP](SETUP.md#collection-points)). CSN decides who can have things *sent* there. **It does not lock the chest.** Whoever can open it takes what is in it. That is why finished orders stay in the storage until their owner stands there and taps Collect.

To lock the way to it, the modpack has these. CSN neither needs nor controls them, and none has been tested together with it:
- your faction's claim, with block use denied to others (the simplest)
- SecurityCraft: keycard reader, keypad, reinforced blocks and doors. One small room for each person works with any chest
- Cuffed: padlock and safe; Storage Drawers: personal key. Try first whether a wired modem can still fill a locked one

## First start
1. Install the controller and `reboot`. Its **own screen** asks for the owner's name and password. Do this right away: until then, the first person at that screen can do it.
2. **Write the recovery code on paper.** It is shown once.
3. **Security, People, + Add somebody** for everyone else. They get a password that works once.
4. Enroll every turtle, machine computer and terminal: [Devices](#devices).

There is no default password. Passwords have 4 to 64 characters (12 or more strongly recommended); obvious and repeated passwords are still refused. Use one you use nowhere else, because other players may run fake login screens. An advanced monitor's keyboard has letters, digits, `_`, `:` and space.

## Coming from v0.5.2
Nothing is deleted. Storage roles, machines, targets, jobs and paired pocket computers are kept.

1. Finish or cancel running jobs if you can. Jobs that need a turtle wait until step 5.
2. On **every** CSN computer: `csn-update`, then `reboot`. Start with the controller.
3. Register the owner at the controller's own screen. Deposits are put away in the meantime.
4. Pocket computers connect as before, but ask for a login. PINs are gone.
5. **Security, Devices** lists each turtle, machine computer and terminal that wants to join. Tap it, make a code, type it on that computer. Machines keep their settings, but look at them once before you accept them.

Directly worked machines (deployer, basin, furnace) have no computer and need nothing. To undo the update: `csn-update back`. That also takes away all protection described here.

## People
| Permission | Viewer | Member | Operator | Admin | Owner |
|---|---|---|---|---|---|
| See everything (`view`) | x | x | x | x | x |
| Open and close the deposit chests (`deposit`) | | x | x | x | x |
| Take items (`items`), fluids (`fluids`) | | x | x | x | x |
| Start jobs, stop their own (`craft`) | | x | x | x | x |
| Stop and reorder jobs of others (`cancel`) | | | x | x | x |
| Set what is kept in stock (`targets`) | | | x | x | x |
| STOP, resume, restart (`power`) | | | x | x | x |
| Start a lockdown (`lockdown`) | | | x | x | x |
| Set up machines (`machines`), storage (`storage`) | | | | x | x |
| Use protected things, approve requests (`restricted`) | | | | x | x |
| Enroll and remove devices (`pair`) | | | | x | x |
| Manage people and security settings, lift a lockdown (`accounts`) | | | | x | x |
| Install updates and recipe packs (`update`) | | | | x | x |
| Read, check and export the log (`records`) | | | | x | x |
| Change administrators and owners, open a shell, new recovery code | | | | | x |

**Custom** starts with `view` only; tap permissions on or off. Nobody can give a permission they do not have, or change somebody of their own rank or above. The last owner cannot be removed.

`deposit` only covers opening and closing the deposit chests. Whoever can reach the chest itself can put things in.

The controller checks every action. A button shown by mistake, or a changed program on a terminal or pocket computer, gets nothing more.

**By radio and on a public cable** you can send, fetch, craft, manage jobs and targets, STOP, start a lockdown, approve requests, and lock or remove people and devices. Everything else needs a screen on the storage cable or a work cable, also for the owner. A device paired as "only look" stays that, whoever logs in.

**Logging out**: tap **Lock**, or wait 5 minutes. At most 12 hours. Both can be changed in Settings. Restarting the controller logs everybody out. Security settings ask for the password again if you gave it more than 5 minutes ago.

**Wrong passwords**: after five, that device waits 15 seconds, then longer, up to 15 minutes. So does the account, but never at the controller's own screen: nobody can lock the owner out from elsewhere.

## Limits
Members have these limits a day, others none. The same limits exist for a week (Monday to Sunday, UTC), and "used up by one job". They start without a value. Change them under People, per person.

| Items | At once | Fluids | Crafted | Used up by jobs | Jobs at once |
|---|---|---|---|---|---|
| 4,096 | 1,024 | 64,000 mB | 2,048 | 8,192 | 3 |

**Protect** on an item's page:

| Setting | Effect |
|---|---|
| needs approval | a request goes to the administrators |
| nobody but administrators | refused |
| at most a day, a week | for each person; more needs approval |
| always leave in the storage | no person and no job goes below it, automatic jobs included |

Things **made of** a protected item count too, by what the recipes use, four recipes deep. So iron cannot be had as hoppers or blocks. If CSN cannot look it up, it asks an administrator. Turn it off with "Counts in things made of it".

Targets set by somebody without `restricted` cannot use protected things. **Restrict** on a chest (Storage) takes that chest out of everything: only administrators can send from it, and no job uses it.

A day is a real day in UTC. Items count when they are sent, fetched or set aside for you. An order you give back on the same day does not count; anything already handed out does.

**Whole mods and tags**: Security, Protected things, **+ A mod or tag** (`@create`, `#c:ingots`). CSN learns the tags of an item when it is in the storage or in a recipe. For an item whose tags it does not know, a department's tag rule asks an administrator. For things *made of* such an item it cannot tell, so protect important items by name.

## Departments
**Security, Departments.** Tap a suggestion or make your own, then tap the people in.

| Part | What it does |
|---|---|
| What they may have or use up | rules for an item, tag or mod: yes, needs approval, no. An item goes before a tag, a tag before a mod, then "everything else" |
| Limits for all together | a day, a week, one job, jobs at once. Everybody in it uses the same amount |
| A rule's own limit | so many of one thing a day or a week, for all together |
| Their jobs come first at | 1 to 20; ordinary jobs have 10 |
| They also may | extra rights, for example setting up machines. Never people, devices, storage or protected things |
| Their jobs run on | all machines, or only the chosen ones |

- The limits of the person count as well.
- Somebody in several departments always works for one of them. **Working for** on the Security page changes it. Each one's rules apply to what is done for it.
- Somebody taken out of it loses its rights at once. Their running jobs get nothing more.
- Administrators are not bound by the rules, but count towards the limits.
- Departments limit what CSN hands out. Whoever can open the chests is not limited by anything.

## Two people
**Security, Settings, What needs two people.** Tap what one person alone should not do, for example `vault`, `protect`, `install update` or `lift lockdown`. The first person does it as usual; it then waits under **Requests** for up to a day, until somebody else with the same right agrees at the same kind of screen.

- As soon as one action needs two people, changing roles and resetting passwords do too. Otherwise one person could make a second one.
- There must be two people with the right, and two who manage accounts.
- A lockdown and locking people or devices never need two: they have to be fast.
- **The way around**: the owner's recovery code switches it all off, or an owner who lost the second person would be locked out. If you want protection against a single owner, give the code to somebody else.

## Devices
Every turtle, machine computer, terminal and pocket computer has a secret of its own.

1. Install CSN on it and `reboot`. It shows "Join CSN".
2. At a screen on the cable: **Security, Devices**, tap its name (or **+ Pair a pocket computer**). For a turtle or machine, **go and look whether that block is yours**.
3. Type the 20 letters on it within 10 minutes.

The code is replaced by a random secret at once, which changes every week. A turtle or machine is bound to its block name; at another place it has to be approved again. Unknown computers are only listed.

| Situation | What to do |
|---|---|
| Lost or stolen | **Remove**. It is worthless at once |
| Not sure | **Lock**, later **Unlock** (a possession-loss lock cannot be unlocked; re-enroll at the controller) |
| Somebody had access to it | Remove it, reinstall CSN, enroll it again |
| Work on a cable computer | "Open its shell for work" (owner). Holding Ctrl+T does nothing there |
| It says "Calling" for ever | Press **N** on it and enroll it again |

## Pocket possession and personal delivery

**Draft, not in the signed rc1.** AP's linked Memory Card grants the Inventory Manager access to a player's inventory. CSN must never expose that peripheral to another player, another faction, a public network, or a computer outside the trusted controller room. Keep the AP cable physically isolated from storage and all other cables, the controller modem dark, and protect all of the blocks and cable from interaction/breaking. A dark modem on an intruder's computer may be invisible: checking the cable does not replace physical protection.

- An enrolled pocket is useless without a controller-side binding. The binding is to one existing CSN account, the real linked player name and UUID, and the exact computer ID stored on the physical pocket in that player's main inventory. Only the owner can bind it at the controller. Names, health, UUIDs and item IDs supplied over radio are never accepted as possession evidence.
- Before wireless login, incoming messages, sensitive screen draws and actions, the server checks the linked player, health, and item ID using AP. It polls bound devices roughly every second, even when turned off. On failure the controller persists a possession-loss lock, drops sessions and closes that device's radio channel. A password, copied pocket files, reboot, respawn, or recovered item cannot unlock it. Remove its old enrollment and pair with a new code at the controller. If there is doubt, remove it as soon as possible from the controller.
- The pocket is not a store of player inventory data. Personal items do not count as storage. No radio command can select a different player, invoke arbitrary AP methods, or remove anything from personal inventory. Only the guarded direct delivery path calls AP to insert plain, requested stock into an empty main-inventory slot. This uses the normal CSN permission, quota, reserve, protected-item and approval checks, and verifies the exclusive delivery chest. The player may always collect leftovers by hand from the protected chest.
- AP does not provide a guaranteed death event through the detector API. A normal death that drops the pocket fails the possession check before the next authorized action, even if the player has respawned. A very short death/respawn with keepInventory, or a death and recovery while the controller is unloaded, might not be observed. Logout, unavailable or disabled AP methods and missing inventory metadata also fail closed; the player will need re-enrollment even after a benign outage. Polling and the AP transfer are not an atomic game-server transaction; do not test on valuable items.
- A copied key alone is not enough to log in. A copied key *plus* the account password may still be usable while the original pocket remains on the rightful player. Four-character passwords are weak if guessed or hashes are copied. Use a longer unique password for the owner, keep the controller physically protected, and give carried accounts the least rights they need.
- The controller cannot detect events while its chunk is unloaded and cannot provide remote services then. It checks current possession on reconnect. A server operator, or anybody with direct access to either protected cable or the Inventory Manager, is outside this software's security boundary.

Setup: [Pocket computers](SETUP.md#pocket-computers-csn-from-anywhere). Test before use: [Warzone checklist](TEST-CHECKLIST.md).

## Lockdown
**Security, LOCKDOWN**, also by radio. It survives restarts.

- No sending, no new jobs, no automatic production, no enrolling. Settings can only be changed by administrators at a cable screen.
- What is already in turtles and machines is finished and stored, so nothing is lost or left lying about. Jobs and reservations stay.
- **Lift** it at a screen on the cable, as administrator, with your password.

STOP is different: it freezes *all* movement. Use STOP when a machine misbehaves, lockdown when a person does. **Everything needs approval** in Settings is the middle way.

CSN never starts a lockdown by itself because of messages, so an attacker cannot switch your base off that way. The only exception is a damaged security file.

## Incidents
**Security, Incidents** lists what looked wrong, the most serious first. Type to search. Tap one to see what it means, look in the log, lock whoever it was, or close it with **Dealt with**. The list survives restarts. 120 are kept, and small ones cannot push out serious ones.

| Class | Meaning |
|---|---|
| confirmed violation | somebody who had logged in, or an enrolled device, did it |
| suspicious | an attack or a mistake; anybody may be behind it |
| ordinary event | nearly always harmless, such as an unloaded chunk |

| Kind | Severity | CSN can do by itself |
|---|---|---|
| Trying what is not allowed (8 times a minute) | high, confirmed | pause the account, lockdown |
| A trusted device floods CSN | high, confirmed | lock the device, lockdown |
| Large withdrawals in 5 minutes | medium | pause the account, lockdown |
| A trusted device is elsewhere; machine settings changed at a computer | medium | lock the device, lockdown |
| Wrong passwords (5 in 10 minutes) | medium | lock that device |
| Forged or repeated messages; too much traffic | medium | nothing but a warning |
| Unknown computers calling | low | nothing but a warning |
| A computer nobody let in (after 2 minutes on a private cable) | medium | approval for everything, lockdown |
| Goods left the storage without CSN | low, medium if protected | approval for everything, lockdown |
| Cables are connected; a settings file was changed outside CSN | high | approval for everything, lockdown |
| Blocks went away | info | approval for everything, lockdown |

Out of the box CSN only warns. Change it under **What CSN does**.

- **Strangers cannot lock you out.** What anybody can cause by sending messages can never lock an account or start a lockdown.
- A lockdown that CSN starts ends after 30 minutes (Settings), unless somebody taps LOCKDOWN to make it last. An owner is never paused.
- **Goods that left without CSN**: CSN compares each chest with its last look. It sees *that* something is gone, not *who* took it. From 512 items of a kind within 5 minutes it tells you; of a protected item from the first one. Taking things by hand, hoppers and other computers count too. If you do that a lot, raise the number in Settings. What happens while the controller is off is not seen.
- **A changed settings file**: each file ends with a hash. This finds a careless change. Somebody who knows CSN can write the hash anew.
- Pocket computers get security notifications if the last person who logged in there may read the log or start a lockdown.

CSN never acts against other computers.

**Who took what** shows items and buckets for each person and department today and this week, and the last things handed out. It covers what went through CSN.

## The log
**Security, Security log**: who, on which device, what, how much really moved, and why something was refused. Type to search. **Export** writes `csn-security-log.txt`. It holds no passwords, codes or secrets. The newest 8 files of 400 lines are kept (Settings).

Each line contains a hash of the one before. **Check** finds changed or missing lines and shows the last hash. Somebody with access to the files can still rewrite the whole log. Note the last hash elsewhere now and then if you want to notice that.

## When something happened
1. **LOCKDOWN**, from wherever you are.
2. Look at the walls and the cable. Is there a modem, computer or turtle that is not yours? Break it. If somebody was on the cable, CSN's log does **not** show what they took: compare the stock with Stats.
3. Security, Incidents: what does CSN say? Then remove devices you do not have in your hands, end sessions, lock accounts.
4. Read the log: filter **Refused** and **Taken out**. Export it.
5. If somebody could reach the controller's files: reinstall CSN on it, delete `/csn/state/accounts`, `/csn/state/accounts.bak` and `/csn/state/devices`, register again and enroll everything again. All old secrets are worthless then.
6. Lift the lockdown.

## Recovery
| Lost | Way back |
|---|---|
| Password of anyone but the owner | People, that person, **New password** |
| Owner's password | **Lost the password** at the controller's own screen, with the recovery code. You get a new code |
| Both | Somebody has to get at the controller's files (server staff), or build a new controller. The items are in your chests either way |
| Controller destroyed | [Backups](#backups), if there is a backup computer and you have the backup code |
| Accounts file damaged | CSN uses its copy. If both are damaged, nobody can log in or register, and holding Ctrl+T works again: delete `/csn/state/accounts` and `/csn/state/accounts.bak`, `reboot`, register |
| Device list damaged | Enroll the devices again |
| CSN does not start after an update | Wait for "CSN stopped", press **S**, give the owner's password, `csn-update back` |

There is no other way in, on purpose.

**Never share the folder `/csn/state`.** `accounts`, `devices`, `link`, `backup` and `restore` hold password hashes and secrets. The file `config` (roles, machines, targets) holds none.

## Backups
Optional. [Setting it up](SETUP.md#backups) takes one more computer. The backup computer has no key: whoever steals it can lose your backups, not read or change them. Nothing is sent to GitHub or anywhere outside your cable.

| In a backup | Not in it |
|---|---|
| settings, storage roles, machines, targets, rules | secrets of devices |
| accounts with password hashes, departments, used-up limits | the backup code and key |
| jobs, orders, incidents, the security log | items, statistics, recipes |

**The backup code** has 20 letters and is shown once. With the code *and* a backup, anybody can read your settings and try passwords, so keep the paper away from the base. A new code is for later backups; earlier ones still need the old code.

**Versions**: the last 12, one a day for two weeks, one a week for two months. When the disk is full the oldest go first, never the last three. Once a day CSN reads the newest back and checks it. A failed backup is shown under problems after two intervals.

**Going back**: Security, Backups, tap the computer, then a date. Only an owner, only at the controller's own screen, with the password. Running jobs must be finished first. Items are not moved.

| What | After going back |
|---|---|
| Settings, machines, roles, targets, security settings | as they were then. Look through Settings |
| Rules for items | as then, but what protects more today stays. Mods, tags, restricted chests and "two people" too |
| People who have an account now | unchanged |
| People who have none now | back, but **locked** |
| Devices | unchanged. Removed ones do not come back |
| Protection against repeated messages | untouched |
| Limits used up today | the higher number counts |
| Jobs, orders | only if there are none now. Jobs come back paused; what was made already is stock. Orders must be confirmed, because they may have been collected since |

**New controller**
1. Install it, register yourself as owner, connect the cable.
2. On the backup computer press **N** when it says that there is no contact. Its backups stay. Enroll it at the new controller.
3. Security, Backups, **Use another code**, type the code from the paper. Then tap the backup computer and a date.
4. Enroll all other devices again: Devices lists them. Unlock the people you still want.
5. Write down the new recovery code. The old one is void.

If the old controller was **stolen**, its files hold all secrets, also the backup key. Make a new backup code, give everybody a new password, and remove the old block from the cable.

What backups do not protect against: somebody who destroys the backup computer as well, and an owner who means harm.

## Updates
`csn-update` (or Security, Updates) installs a release only if its list of files is signed (Ed25519) with the key that is already on your computer, and every file matches the list (SHA-256). A checksum next to a download would prove nothing, because whoever changes one changes both.

Public key of CSN releases:
```
fa8c5336314be9459be92c089e39e052d8c8c773b0220813e4514889d9872d2c
```
- The first installation has to trust GitHub and HTTPS. Compare the beginning of the key the installer prints.
- The private key is on the maintainer's own computer only. If it is ever lost or stolen, there will be a new key and a new installation by hand.
- An older release is refused unless you ask: `csn-update <version> older`. Releases before v0.6.0 are not signed and cannot be installed this way.
- All files are checked first and then switched in one step that survives a power cut. The version before is kept: `csn-update back`.
- "Update all devices" only sends a version number. Each device downloads and checks by itself.
- The Warzone recipe pack is part of the signed release. Packs from elsewhere work but are marked "NOT signed".

## How the messages are protected
| Need | Used |
|---|---|
| Secrecy and authenticity | ChaCha20, then HMAC-SHA-256 (encrypt-then-MAC), separate keys for each direction and connection |
| Session | both sides add 128 random bits; HMAC proves both know the secret |
| Repeats, order | counters in every connection; each connection must be newer than the last |
| Passwords | PBKDF2-HMAC-SHA-256, 10,000 rounds, 128-bit salt each |
| Releases | Ed25519 |

These are published standards, checked against their published examples. The combination was written for CSN, and **no independent expert has reviewed it**.

Limits of ComputerCraft:
- **No secure random numbers.** CSN mixes the timing of events, keys pressed and a stored seed through SHA-256. That is the best available, not the same as a real generator.
- **Lua is slow**, so 10,000 rounds are far below what a website uses today. Somebody who copies the accounts file can try many passwords on a real computer. Long passwords help.
- **No forward secrecy**: whoever recorded your radio *and* later gets a device's secret can read what was recorded since the last weekly change.
- The time and size of messages can be seen by anyone.

## Test results
v0.7.3-alpha, all passed. Run them with `tests/test_controller.lua security-<part>`.

| Part | Checks | What is tried |
|---|---|---|
| `people` | 35 | 179 forbidden actions, one for each role and permission; 256 senseless values; climbing to a higher role; made-up and expired sessions; an hour of guessing passwords from seven devices (21 tries got through); first owner; recovery code; damaged accounts |
| `limits` | 26 | getting around limits by restart, other device, crafting, stock targets, many jobs, many requests; protected items as other products; reserves; restricted chests; lockdown over a restart |
| `wire` | 20 | replaying all traffic of the cable; pretending to be a turtle, machine, terminal or controller; wrong keys; senseless and huge messages; floods during a job; an enrolled turtle that lies; copied secrets after removal |
| `radio` | 8 | secrets in the log; a changed log; stolen pocket computers |
| `nets` | 33 | a stranger's computer on each kind of cable; a bigger cable that wants to be the storage; a turtle on the public cable; faked and real connections between cables; wrong links; full storage; missing modem and missing link |
| `netcrash` | 2 | power cut at 147 points while goods cross between cables |
| `stations` | 26 | somebody else's collection point and orders; lending; giving back and quotas; power cut at each of 111 points of an order |
| `depts` | 46 | rules by item, tag and mod, also for what is made of them; shared limits; twelve requests at the same moment from three screens; weeks; machines; agreeing to one's own request, from the wrong place, twice, too late, or as a puppet |
| `watch` | 34 | ordinary work without a false alarm; theft from a chest; a stranger's computer; every forbidden automatic answer, also written into the settings file; 500 forged messages; 400 small incidents to hide a serious one; edited files; who is told |
| `backup` | 60 | reading a backup without the code; 120 ways of damaging one; exchanged, relabelled and missing ones; a full disk; restoring on the same and on a new controller; removed devices, deleted accounts and used-up limits; jobs and orders; a backup computer that answers nonsense |
| `backupcrash` | 2 | power cut at each of 79 points of a restore and 16 points of storing a backup |
| `boot` | 15 | Ctrl+T; changed files, list and signature; foreign signature; old release; power cut at each of 49 points of an update |
| `screens`, `migration` | 38 | every Security page by hand; moving from v0.5.2 |
| `from060` | 13 | files written by the real v0.6.0: accounts, rules, used-up limits, an open request, a waiting job, a turtle and a pocket computer go on without a new code; enrolling a backup computer and moving it to another controller |
| `pocket` | 29 | recorded, changed, forged and flooding radio messages; lost messages |

After each attack on the cable or on permissions the items in the whole world are counted, and settings and devices compared.

The older tests pass as well: storage, crafting, machines, refinery, power, and restarts at every point of crafting, benches, machines, refinery, fetching and pairing.

**Not tested, because it needs the server**: how long a login and a signature check take there, how CSN feels with many players, other mods that move items or break blocks, and everything under [What software cannot do](#what-software-cannot-do).

"Simulated" means: the real programs, on CC:Tweaked's own Lua engine, in an imitation world with hostile computers, people and power cuts. It cannot show how other mods, the server's settings or real players behave.
