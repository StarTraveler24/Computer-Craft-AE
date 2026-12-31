# Changelog

Everything listed has passed simulated tests. What has been confirmed on the Warzone server is marked in [the roadmap](docs/ROADMAP.md).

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
