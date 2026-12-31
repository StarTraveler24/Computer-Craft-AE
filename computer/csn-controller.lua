-- CSN storage controller. One per network. Needs an advanced computer on a wired modem.
local U = require("csn.util")
local Net = require("csn.net")
local Store = require("csn.store")
local Jobs = require("csn.jobs")
local UI = require("csn.ui")
local Terminals = require("csn.terminals")
local recipeLib = require("csn.recipes")
local PATH = "/csn/state/config"

local modem = U.wiredModem()
if not modem then error("Place a wired modem next to this computer and connect your chests", 0) end

local cfg, damaged = U.load(PATH)
if damaged then
  error("/csn/state/config is damaged. Delete it to set up block roles again.", 0)
end
cfg = cfg or {}
cfg.workers, cfg.stock = cfg.workers or {}, cfg.stock or {}
local problems = {}
local function saveConfig()
  local ok, err = U.save(PATH, cfg)
  problems.config = not ok and "Cannot save settings: " .. tostring(err) or nil
end

local net = Net.new(modem, "controller")
local store = Store.new(modem, cfg, saveConfig)

-- Machines are remembered, so their chests are never mistaken for storage while they are unloaded.
local workers = {}
for name, w in pairs(cfg.workers) do workers[name] = { role = w.role, cfg = w.cfg } end
local function claim()
  local names, order = {}, {}
  for n in pairs(workers) do order[#order + 1] = n end
  table.sort(order)
  for _, n in ipairs(order) do
    local w = workers[n]
    w.conflict = nil
    for _, list in ipairs(w.cfg and { U.blocks(w.cfg), U.crafters(w.cfg) } or {}) do
      for _, b in ipairs(list) do
        -- Two machines sharing a chest would take each other's items.
        if names[b] and names[b] ~= n then w.conflict = b .. " is already used by " .. names[b]
        else names[b] = n end
      end
    end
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
  while true do sleep(1800) recipes:refresh() end
end

claim()
local notes, terminals = {}, nil
local jobs = Jobs.new(store, net, recipes, workers)

local function onMessage(msg)
  if msg.t == "hello" and (msg.role == "turtle" or msg.role == "machine") then
    local w = workers[msg.from] or {}
    local known = cfg.workers[msg.from]
    local new = textutils.serialise({ msg.role, msg.cfg or false }, { compact = true, allow_repetitions = true })
    workers[msg.from] = w
    w.role, w.cfg, w.ready, w.used, w.seen, w.v = msg.role, msg.cfg, msg.ready, msg.used, os.clock(), msg.v
    if not known or known.print ~= new then
      cfg.workers[msg.from] = { role = msg.role, cfg = msg.cfg, print = new }
      saveConfig()
      claim()
    end
  elseif msg.t == "term" then terminals:message(msg)
  elseif msg.t == "controller" and msg.id ~= os.getComputerID() then
    problems.twin = "Another controller (computer " .. msg.id .. ") is on this cable. Crafting is stopped."
  end
end

local pending = {}
local core = {
  store = store, jobs = jobs, recipes = recipes, workers = workers,
  run = function(fn) pending[#pending + 1] = fn os.queueEvent("csn_work") end,
  forget = function(name) workers[name], cfg.workers[name] = nil, nil saveConfig() claim() end,
  notes = notes, save = saveConfig,
  terminals = function() return terminals:count() end,
}
local function announce()
  net:send("all", { t = "controller", id = os.getComputerID(), stopped = cfg.stopped })
end
-- The stop is saved, so it also holds after a restart.
function core.stop(on)
  cfg.stopped = on or nil
  saveConfig()
  announce()
  os.queueEvent("csn_draw")
end
function core.problems()
    local out, offline = {}, 0
    local function add(p) if p then out[#out + 1] = p end end
    add(cfg.stopped and "EMERGENCY STOP: nothing moves until you press RESUME ALL")
    for _, inv in pairs(store.invs) do if inv.role == "storage" and inv.online == false and not inv.fresh then offline = offline + 1 end end
    add(problems.twin) add(jobs.halted) add(problems.config) add(store.warnings.full) add(jobs.warning) add(problems.engine)
    add(problems.storage) add(problems.deposit) add(problems.stock)
    add(#store:withRole("deposit") == 0 and store.scans > 0 and "Set a deposit and an output chest in Storage" or nil)
    for n, w in pairs(workers) do
      add(w.conflict and n .. ": " .. w.conflict)
      add(w.v and w.v ~= U.VERSION and n .. " runs CSN " .. w.v .. "; run csn-update there" or nil)
    end
    add(offline > 0 and offline .. " storage blocks are offline (unloaded?)" or nil)
    add(store.warnings.alias)
    return out
end
function core.status() return core.problems()[1] end
terminals = Terminals.new(net, core)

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
  function() net:listen(function(msg)
    local ok, err = pcall(onMessage, msg)
    if not ok then problems.engine = tostring(err) end
  end) end,
  forever("storage", function()
    local t = os.clock()
    store:scan()
    store.took = os.clock() - t
    os.queueEvent("csn_draw")
    -- Large networks are looked at less often, so CSN never spends most of its time looking.
    sleep(math.max(cfg.scan or 3, store.took * 3))
  end, 0),
  forever("stock", function()
    if os.clock() - core.started > 20 and next(cfg.stock) and not problems.twin then jobs:restock(cfg.stock, notes) end
  end, 15),
  function() terminals:run() end,
  forever("deposit", function() store:sweepDeposits() end, 1),
  forever("recipes", loadRecipes, 60),
  forever("engine", function()
    -- Wait until the storage and the workers have had time to show up.
    if os.clock() - core.started < 12 or store.scans < 2 or problems.twin then return end
    jobs:tick()
  end, 0.5),
  function()
    while true do
      while #pending > 0 do table.remove(pending, 1)() end
      os.pullEvent("csn_work")
    end
  end,
  function()
    while true do announce() sleep(10) end
  end,
  function() UI.new(core, term.current()):run() end,
}
core.started = os.clock()
for _, name in ipairs(peripheral.getNames()) do
  if peripheral.hasType(name, "monitor") and peripheral.call(name, "isColour") then
    tasks[#tasks + 1] = function() UI.new(core, peripheral.wrap(name), name):run() end
  end
end
parallel.waitForAny(table.unpack(tasks))
