# Changelog

Everything listed has passed simulated tests. What has been confirmed on the Warzone server is marked in [the roadmap](docs/ROADMAP.md).

## v1.0.0-rc2
Repairs letting a turtle join, which failed on the Warzone server with v1.0.0-rc1. No new features. Settings, accounts, jobs and enrolled devices stay as they are.

**What was wrong**
- A turtle accepted only the answer to its newest call, and called again every 3 seconds. Where an answer takes longer than that, as on a busy server, it never connected. Now the answer to any of its last 10 calls counts. Each answer is still good for one connection only.
- It said "Joined" as soon as the code was saved, whatever the controller thought. With a slow server or one wrong letter the turtle said "Joined" and the controller "waiting for the code", for ever.
- Both were reproduced. Which of them happened on Warzone is not known; both are repaired.

**Now**
- A turtle, machine or backup computer shows: *Waiting for enrollment code*, *Authenticating*, *Waiting for confirmation*, *Connected*, *Authentication failed* or *Connection lost*, with the reason and what to do. *Connected* appears only after the controller has finished the enrollment.
- The last letter of a code is a check: a mistyped letter is noticed before anything is sent.
- Press **N** to type another code at any time while it is not connected. Nothing has to be installed again.
- The controller shows how far a device is, also when a wrong code was typed there.
- Modem channels are opened again regularly, in case the modem has forgotten them. A fault in the message part is shown in the bottom line instead of being hidden.

Encryption, secrets of each device, replay protection and signed updates are unchanged. To help with wrong codes the controller tells a computer on the cable whether a code is waiting for its name; never the code or anything made from it.

## v1.0.0-rc1
The candidate for 1.0. It adds no new systems; it makes storage and crafting reliable and simpler. **It becomes 1.0 when [the checklist](docs/TEST-CHECKLIST.md) has passed on the Warzone server.**

**Fixed**
- `create:polished_rose_quartz` was missing from the recipe pack, so nothing that needs an electron tube could be made from raw materials. The filter for decorations had removed it.
- Without wool, and in similar circles of recipes, planning gave up with "too complicated" and named the wrong missing materials. This concerned 210 items when starting from raw materials, now none.
- Empty buckets and bottles could fall on the ground beside a turtle when it had no room.
- A craft that gives something else than expected was repeated. Now the job pauses and names it.

**Crafting**
- Deployers use sand paper and tools that are not used up. CSN supplies them and takes them back.
- Plans count empty buckets and bottles, and show what else comes out.
- Missing materials come with the reason: no such machine, only by hand, or has to be gathered.
- Large orders take about half the time in the simulator.

**Terminal**
- **Items** shows stored and craftable things together, with filters, sorting and `@mod`. The Craft tab is gone. Right-click sends a stack.
- Five tabs: Items, Jobs, Stock, Machines, More. Storage, Setup, Network, Stats, Refinery and Security are under More.
- **First steps** leads through a new installation. Only chests are required.
- Problems of storage and crafting come before those of optional parts.

**Lighter**
- Chests where nothing happens are asked less often when there are more than 64. Deposit chests are looked at every second.

**Documents**
- [Recipe audit](docs/RECIPE-AUDIT.md): 2,916 of 3,425 things can be made, and why the others cannot.
- [Test checklist](docs/TEST-CHECKLIST.md) for the server.

## v0.7.3-alpha
**Encrypted backups**
- New part `backup`: one or more computers on the storage cable that keep backups of the controller. They cannot read them. Without one, everything works as before.
- Saved are settings, machines, storage roles, targets, accounts, departments, rules, jobs, orders, incidents and the security log. No device secrets.
- Made by itself every 6 hours (Settings). Earlier versions are kept, and the newest is read back and checked once a day.
- The owner can go back to any of them, also on a new controller with the backup code. A restore happens completely or not at all, also with a power cut in the middle.
- An old backup brings back no removed device, no deleted account that can log in, no used-up limit and no weaker protection of an item.

**Security page**
- New page Backups. The Devices page lists what has to be enrolled again after a restore.

## v0.7.2-alpha
**Incidents**
- CSN keeps a list of what looked wrong until somebody has dealt with it: how serious, how often, confirmed or only suspicious, and what to do.
- New things it notices: goods that leave the chests without CSN, computers on a private cable that nobody let in, cables that get connected, settings files changed outside CSN, blocks that went away.
- For each kind you choose what CSN does: only note it, warn, pause the account, lock the device, require approval for everything, or a lockdown that ends by itself. What strangers can cause by sending messages can never do more than warn.

**Security page**
- Shows open incidents by severity. New pages: Incidents (searchable), What CSN does, Who took what.
- Security notifications go only to pocket computers on which somebody logs in who may read the log or start a lockdown. Everybody got them before.

## v0.7.1-alpha
**Departments**
- Groups of people with their own rules (item, tag or whole mod), daily and weekly limits, job priority, extra rights and machines. Limits count for everybody in the group together.
- Collection points can be given to a department.

**Limits and approvals**
- Weekly limits, and a limit for what one job may use up. A job above it goes to an administrator.
- Whole mods and tags can be protected for everybody.
- Things made of a protected item are now followed four recipes deep instead of three.
- Chosen actions can need a second person. Giving out roles and passwords then needs one too.

**Fixed**
- Two devices of one person asking at the same moment could both get the same rest of a daily limit, or start one job too many.
- Jobs that could not be planned are no longer counted towards the limit.

Accounts, limits and rules of v0.7.0 stay as they are.

## v0.7.0-alpha
**Separate cables**
- Each wired modem on the controller has one written-down purpose: storage, work (refinery, power), public (terminals only) or off. A new modem is never used until an administrator says what it is for.
- Machines can be on a cable of their own. Goods cross only through a link: a chest or tank with a modem of each cable on it.
- Terminals on a public cable. Accounts, devices and settings cannot be changed from there.
- Warnings: cables that touch, a lit modem on a public cable, a storage modem that is gone, computers nobody let in.

**Collection points**
- Personal chests and tanks to hand things out, given to people for good or for some hours.
- Finished orders stay in the storage, set aside, until their owner taps Collect. Not collected or given back: they are stock again.

**Changed**
- With several wired modems the controller used to pick the one with the most blocks at every start. Now the choice is kept. A cable outside with many blocks on it could otherwise have been taken for the storage.
- Monitors and speakers are only used on the storage and work cables.

One cable works as before; nothing has to be set up.

## v0.6.0-alpha
Accounts, roles, limits, protected items, approvals, lockdown, security log, enrolled devices, signed updates.

## v0.5.2-alpha
Engines and boilers run on demand. Machines are found by themselves.

## v0.5.1-alpha
Paired pocket computers over an Ender Modem.

## v0.5.0-alpha
Production targets, fetching, refinery and statistics pages.

## v0.4.0-alpha
Refinery towers worked directly, engines kept fuelled, power gauges.

## v0.3.0-alpha
Basins, millstones, crushing wheels, presses and furnaces worked directly.

## v0.2.0-alpha
Sequenced assembly on one deployer and depot. Machine setup on screen.

## v0.1.0-alpha
Storage controller, crafting planner, terminals, turtles, machine computers, diagnostics.
