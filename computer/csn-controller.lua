-- CSN storage controller. One per network. Needs an advanced computer on a wired modem.
local U = require("csn.util")
local C = require("csn.crypt")
local Links = require("csn.links")
local Guard = require("csn.guard")
local Audit = require("csn.audit")
local Store = require("csn.store")
local Jobs = require("csn.jobs")
local UI = require("csn.ui")
local Terminals = require("csn.terminals")
local Stats = require("csn.stats")
local Power = require("csn.power")
local discover = require("csn.discover")
local kinds = require("csn.kinds")
local recipeLib = require("csn.recipes")
local PATH = "/csn/state/config"

local modem, modemSide = U.wiredModem()
if not modem then error("Place a wired modem next to this computer and connect your chests", 0) end

local cfg, damaged = U.load(PATH)
if damaged then
  error("/csn/state/config is damaged. Delete it to set up block roles again.", 0)
end
cfg = cfg or {}
cfg.workers, cfg.stock, cfg.rules = cfg.workers or {}, cfg.stock or {}, cfg.rules or {}
local problems = {}
local function saveConfig()
  local ok, err = U.save(PATH, cfg)
  problems.config = not ok and "Cannot save settings: " .. tostring(err) or nil
end

C.gather("/csn/state/seed")
local store = Store.new(modem, cfg, saveConfig)

-- Machines are remembered, so their chests are never mistaken for storage while they are unloaded.
local workers = {}
-- "here": worked by this computer itself, without a computer of its own.
for name, w in pairs(cfg.workers) do workers[name] = { role = w.role, cfg = w.cfg, here = w.here, ready = w.here } end
local function claim()
  local names, order = {}, {}
  for n in pairs(workers) do order[#order + 1] = n end
  table.sort(order)
  for _, n in ipairs(order) do
    local w = workers[n]
    w.conflict = nil
    for _, list in ipairs(w.cfg and { U.owned(w.cfg) } or {}) do
      for _, b in ipairs(list) do
        -- Two machines sharing a chest would take each other's items.
        if names[b] and names[b] ~= n then w.conflict = b .. " is already used by " .. names[b]
        else names[b] = n end
      end
    end
    if w.changed then w.conflict = "Settings were changed at that computer. Look at them here and accept or edit them." end
  end
  store:claim(names)
end

-- Recipes are optional: storage keeps working without internet.
local recipes = { problem = "still loading", make = function(self) return nil, self.problem end }
local function loadRecipes()
  while not recipes.manifest do
    local pack, err = recipeLib.open()
    if pack then
      recipes.problem = nil
      setmetatable(recipes, getmetatable(pack))
      for k, v in pairs(pack) do recipes[k] = v end
      recipes.make = nil
    else
      recipes.problem = err
      sleep(60)
    end
  end
  while true do
    -- With plenty of disk, keep every recipe here: faster, and crafting works without internet.
    if fs.getFreeSpace("/") > 20000000 then
      local ok, err = recipes:sync(function(n, all) recipes.saved = n .. "/" .. all .. " files" sleep(0.1) end)
      recipes.saved = ok and "all recipes" or "stopped: " .. tostring(err)
    end
    sleep(1800)
    recipes:refresh()
  end
end

claim()
local notes, terminals = {}, nil
local links
local jobs, stats = Jobs.new(store, { ask = function(_, ...) return links:ask(...) end }, recipes, workers), Stats.new()
jobs.stats = stats
function store.ledger(kind, key, n) stats:add(kind, key, n) end

local function printOf(role, c) return textutils.serialise({ role, c or false }, { compact = true, allow_repetitions = true }) end
-- A worker reports in. links.lua has made sure that it is the one that was enrolled for this block;
-- what it says is still checked, and new settings are not used before somebody here accepts them.
local function onWorker(d, m)
  local name = d.block
  local new = d.kind == "machine" and U.tidyCfg(m.cfg) or nil
  if d.kind == "machine" and not new then return end
  local w, known = workers[name] or {}, cfg.workers[name]
  if w.here then return end
  workers[name] = w
  w.role, w.seen, w.ready, w.used = d.kind, os.clock(), m.ready, type(m.used) == "number" and m.used or 0
  w.v = type(m.v) == "string" and m.v:sub(1, 20) or "?"
  if w.ready ~= nil then w.ready = w.ready == true end
  local print = printOf(d.kind, new)
  if known and known.role == d.kind and (d.kind == "turtle" or printOf(d.kind, U.tidyCfg(known.cfg)) == print) then
    w.cfg = known.cfg
    if w.changed then w.changed = nil claim() end
  elseif d.fresh or not known and (d.kind == "turtle" or #new.m == 0 and not new.stations and not new.supply) then
    -- Just enrolled by an administrator: this is what they looked at.
    w.cfg, w.changed = new, nil
    cfg.workers[name] = { role = d.kind, cfg = new }
    saveConfig()
    claim()
  elseif not w.changed or printOf(d.kind, w.changed) ~= print then
    w.changed, w.cfg = new, known and known.cfg or { m = {} }
    if not known then cfg.workers[name] = { role = d.kind, cfg = w.cfg } saveConfig() end
    claim()
    links.core.guard:suspect("changed", d.name, "reports other machine settings; they have to be accepted")
  end
  if d.fresh then d.fresh = nil links:save() end
end

local pending = {}
local core = {
  store = store, jobs = jobs, stats = stats, recipes = recipes, workers = workers,
  run = function(fn) pending[#pending + 1] = fn os.queueEvent("csn_work") end,
  notes = notes, save = saveConfig, audit = Audit.new(function() return links and links.core.guard:setting("keep") or 8 end),
  terminals = function() return terminals end, worker = onWorker,
}
local guard = Guard.new(core)
core.guard, jobs.guard = guard, guard
links = Links.new(core, modem, modemSide)
core.links = links
local function working(name)
  for _, j in ipairs(jobs.state.jobs) do for _, t in ipairs(j.tasks) do if t.w == name then return j.id end end end
end
core.busy = working
function core.restart() core.run(function() sleep(1) os.reboot() end) end
--- A new device proved that it has the code.
function core.enrolled(_, d)
  if d.kind == "turtle" or d.kind == "machine" then d.fresh = true end
  core.audit:add({ d = d.name, a = "joined", w = Links.KINDS[d.kind], ok = true })
  jobs:event("info", d.name .. " has joined as a " .. Links.KINDS[d.kind])
end
--- Settings that were changed at a machine computer.
function core.accept(name)
  local w = workers[name]
  if not w or not w.changed then return nil, "Nothing to accept" end
  if working(name) then return nil, "It is busy with job #" .. working(name) end
  w.cfg, w.changed = w.changed, nil
  cfg.workers[name] = { role = "machine", cfg = w.cfg }
  saveConfig()
  claim()
  return true
end
--- The block an enrolled computer sits at got another name (it was broken and placed again).
function core.moveDevice(id, block)
  local d = links.devices[id]
  local old = d.block
  if working(old) then return nil, "It is busy with job #" .. working(old) end
  if workers[old] and not workers[old].here then
    workers[block], workers[old] = workers[old], nil
    cfg.workers[block], cfg.workers[old] = cfg.workers[old], nil
    saveConfig()
    claim()
  end
  if d.name == old then d.name = block end
  return links:change(id, "block", block)
end
function core.forget(name)
  if not workers[name] then return nil, "No such machine" end
  if (workers[name].here or jobs:online(name)) and working(name) then return nil, "It is busy with job #" .. working(name) end
  local relay = workers[name] and workers[name].cfg and workers[name].cfg.relay
  workers[name], cfg.workers[name] = nil, nil
  saveConfig()
  claim()
  if relay then core.run(function() core.power:release(relay) end) end
  return true
end

-- What the machine set-up screen needs. old = the machine being changed, if any.
function core.machineHost(old)
  local host = { call = function(...) return store:call(...) end, run = core.run }
  function host.blocks()
    local out = {}
    for _, n in ipairs(modem.getNamesRemote()) do
      local used = store.claimed[n]
      out[#out + 1] = { name = n, types = { modem.getTypeRemote(n) }, used = used ~= old and used or nil }
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
  end
  -- Computers without a machine, and the one that already runs this machine.
  function host.computers()
    local out = {}
    for n, w in pairs(workers) do
      if w.role == "machine" and not w.here and jobs:online(n) and (n == old or #(w.cfg.m or {}) == 0 and not w.cfg.stations) then out[#out + 1] = n end
    end
    table.sort(out)
    return out
  end
  function host.known(id)
    if not recipes.manifest then return nil end
    local ns, path = id:match("^([^:]+):(.+)$")
    return recipes.manifest.items[ns] ~= nil and recipes.manifest.items[ns][path] ~= nil
  end
  return host
end
-- Called by guard.lua when somebody may do this.
function core.saveMachine(old, new, by)
    if old and not workers[old] or by and not (workers[by] and workers[by].role == "machine") then return nil, "No such machine" end
    local here = {}
    for _, n in ipairs(modem.getNamesRemote()) do here[n] = true end
    for _, b in ipairs(U.owned(new)) do
      local used = store.claimed[b]
      if used and used ~= old and used ~= by then return nil, b .. " is already used by " .. used end
      if not here[b] and not used then return nil, b .. " is not on the cable" end
    end
    local relay = old and workers[old] and workers[old].cfg and workers[old].cfg.relay
    if old and working(old) then return nil, "It is busy with job #" .. working(old) end
    -- Its computer learns the settings first; if it does not answer, nothing changes.
    local function tell(name, c)
      local r = links:ask(name, { t = "config", cfg = c }, 5)
      return r and r.saved, not r and name .. " does not answer. Update it with csn-update?" or r and tostring(r.err)
    end
    if by then
      local ok, err = tell(by, new)
      if not ok then return nil, err end
    end
    if old and old ~= by then
      if workers[old] and not workers[old].here then
        local ok, err = tell(old, { m = {} })
        if not ok then return nil, err end
        workers[old].cfg = { m = {} }
        cfg.workers[old] = { role = "machine", cfg = { m = {} } }
      elseif by then workers[old], cfg.workers[old] = nil, nil end
    end
    local name = by or old and workers[old] and workers[old].here and old
    if not name then
      local n = 1
      while workers["machine_" .. n] do n = n + 1 end
      name = "machine_" .. n
    end
    local w = workers[name] or { role = "machine", here = not by or nil, ready = not by or nil }
    workers[name], w.cfg = w, new
    cfg.workers[name] = { role = "machine", cfg = new, here = w.here }
    saveConfig()
    claim()
    w.signal = nil
    if relay and relay ~= new.relay then core.run(function() core.power:release(relay) end) end
    if problems.config then return nil, problems.config end
    return true
end
-- The stop is saved, so it also holds after a restart.
function core.stop(on)
  cfg.stopped = on or nil
  saveConfig()
  if on then for id, d in pairs(links.devices) do if d.kind == "machine" then links:send(id, { t = "stop" }) end end end
  jobs:event(on and "bad" or "info", on and "Emergency stop" or "Resumed after the emergency stop")
  os.queueEvent("csn_draw")
end
function core.problems()
    local out, offline = {}, 0
    local function add(p) if p then out[#out + 1] = p end end
    for _, p in ipairs(guard:problems()) do add(p) end
    add(cfg.stopped and "EMERGENCY STOP: nothing moves until you press RESUME ALL")
    for _, inv in pairs(store.invs) do if inv.role == "storage" and inv.online == false and not inv.fresh then offline = offline + 1 end end
    add(links.twin and "Another CSN controller (computer " .. links.twin.id .. ") says it is on this cable" or nil)
    add(cfg.shut and "The deposit chests are closed" or nil)
    add(#guard.state.requests > 0 and #guard.state.requests .. " requests wait for approval (Security)" or nil)
    do
      local n = 0
      for _, x in ipairs(links:strangers()) do if cfg.workers[x.block] then n = n + 1 end end
      add(n > 0 and n .. " turtles or machines must be enrolled again: Security, Devices" or nil)
    end
    add(jobs.halted) add(problems.config) add(store.warnings.full) add(jobs.warning) add(problems.engine)
    add(problems.storage) add(problems.deposit) add(problems.stock)
    add(#store:withRole("deposit") == 0 and store.scans > 0 and "Set a deposit and an output chest in Storage" or nil)
    for n, w in pairs(workers) do
      add(w.conflict and n .. ": " .. w.conflict)
      add(w.lack)
      add(w.off and "Power " .. w.off .. " (" .. (w.cfg.label or n) .. ")")
      add(w.v and w.v ~= U.VERSION and n .. " runs CSN " .. w.v .. "; run csn-update there" or nil)
    end
    for _, j in ipairs(jobs.state.jobs) do add(j.state == "paused" and "Job #" .. j.id .. " is paused: " .. tostring(j.note)) end
    add(stats.problem)
    add(offline > 0 and offline .. " storage blocks are offline (unloaded?)" or nil)
    add(store.warnings.alias)
    return out
end
function core.status() return core.problems()[1] end
-- What keeps work from going faster, worst first.
function core.bottlenecks()
  local out = {}
  for _, j in ipairs(jobs.state.jobs) do if j.state == "paused" then out[#out + 1] = "Job #" .. j.id .. " " .. U.pretty(j.key) .. " is paused: " .. tostring(j.note) end end
  for _, k in ipairs(U.sorted(notes)) do
    if not notes[k]:find("^being made") and not notes[k]:find("^started") then out[#out + 1] = U.pretty(k) .. " is short: " .. notes[k] end
  end
  for m, s in pairs(stats:sums("wait", "minutes", 10)) do
    if s >= 120 then
      local k = kinds.of({ m = { m }, direct = true }) or {}
      out[#out + 1] = "One more " .. (m == "crafting" and "crafting turtle" or k.name or m) .. " would help: work waited " .. math.floor(s / 60 + 0.5) .. " of the last 10 minutes"
    end
  end
  for k in pairs(store.live) do
    if k:sub(1, 1) == "~" then
      local room, size, sure = store:fluidRoom(k)
      if sure and size > 0 and room < size * 0.02 then out[#out + 1] = "Tanks for " .. U.pretty(k) .. " are full" end
    end
  end
  return out
end
terminals = Terminals.new(core)
local power = Power.new(store, jobs, workers)
core.power = power
--- Look for machines nobody has set up yet; done(list, others) when finished.
function core.discover(done)
  local host = core.machineHost()
  core.run(function() done(discover.find(host, function(k) return store:count(k) end)) os.queueEvent("csn_draw") end)
end
function stats.note(e)
  links:note(e)
  if e.level == "info" then return end
  for _, n in ipairs(peripheral.getNames()) do
    if peripheral.hasType(n, "speaker") then pcall(peripheral.call, n, "playNote", e.level == "good" and "bell" or "bass") end
  end
end

-- A fault in one part is shown and retried; it must not take the storage down.
local function forever(name, fn, pause)
  return function()
    while true do
      local ok, err = pcall(fn)
      if not ok then
        if err == "Terminated" then error(err, 0) end
        problems[name] = name .. ": " .. tostring(err)
      elseif problems[name] then problems[name] = nil end
      sleep(pause)
    end
  end
end

local tasks = {
  forever("storage", function()
    local t = os.clock()
    store:scan()
    store.took = os.clock() - t
    os.queueEvent("csn_draw")
    -- Large networks are looked at less often, so CSN never spends most of its time looking.
    sleep(math.max(cfg.scan or 3, store.took * 3))
  end, 0),
  forever("stock", function()
    if os.clock() - core.started > 20 and not guard:held() then jobs:restock(jobs:targets(), notes) end
  end, 15),
  function() terminals:run() end,
  forever("power", function()
    if os.clock() - core.started > 8 and store.scans > 1 then power:run() end
  end, 2),
  forever("messages", function() links:run() end, 1),
  forever("statistics", function()
    if store.scans > 2 then stats:sample(store.live) end
    stats:save()
  end, 10),
  forever("deposit", function() store:sweepDeposits() end, 1),
  forever("recipes", loadRecipes, 60),
  forever("engine", function()
    -- Wait until the storage and the workers have had time to show up.
    if os.clock() - core.started < 12 or store.scans < 2 then return end
    jobs:tick()
  end, 0.5),
  function()
    while true do
      while #pending > 0 do table.remove(pending, 1)() end
      os.pullEvent("csn_work")
    end
  end,
  function() UI.new(core, term.current(), nil, { kind = "own", name = "controller" }):run() end,
}
core.started = os.clock()
for _, name in ipairs(peripheral.getNames()) do
  if peripheral.hasType(name, "monitor") and peripheral.call(name, "isColour") then
    tasks[#tasks + 1] = function() UI.new(core, peripheral.wrap(name), name, { kind = "cable", name = "monitor " .. name }):run() end
  end
end
parallel.waitForAny(table.unpack(tasks))
