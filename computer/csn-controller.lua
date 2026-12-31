-- CSN storage controller. One per network. Needs an advanced computer on a wired modem.
local U = require("csn.util")
local Net = require("csn.net")
local Store = require("csn.store")
local Jobs = require("csn.jobs")
local UI = require("csn.ui")
local recipeLib = require("csn.recipes")
local PATH = "/csn/state/config"

local modem = U.wiredModem()
if not modem then error("Place a wired modem next to this computer and connect your chests", 0) end

local cfg, damaged = U.load(PATH)
if damaged then
  error("/csn/state/config is damaged. Delete it to set up block roles again.", 0)
end
cfg = cfg or {}
cfg.workers = cfg.workers or {}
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
  local names = {}
  for _, w in pairs(workers) do
    for _, k in ipairs({ "input", "output", "fluidIn", "fluidOut" }) do
      if w.cfg and w.cfg[k] then names[w.cfg[k]] = true end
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
local jobs = Jobs.new(store, net, recipes, workers)

local function onMessage(msg)
  if msg.t == "hello" and (msg.role == "turtle" or msg.role == "machine") then
    local w = workers[msg.from] or {}
    local known = cfg.workers[msg.from]
    local new = textutils.serialise({ msg.role, msg.cfg or false }, { compact = true, allow_repetitions = true })
    workers[msg.from] = w
    w.role, w.cfg, w.ready, w.used, w.seen = msg.role, msg.cfg, msg.ready, msg.used, os.clock()
    if not known or known.print ~= new then
      cfg.workers[msg.from] = { role = msg.role, cfg = msg.cfg, print = new }
      saveConfig()
      claim()
    end
  elseif msg.t == "controller" and msg.id ~= os.getComputerID() then
    problems.twin = "Another controller (computer " .. msg.id .. ") is on this cable. Crafting is stopped."
  end
end

local pending = {}
local core = {
  store = store, jobs = jobs, recipes = recipes, workers = workers,
  run = function(fn) pending[#pending + 1] = fn os.queueEvent("csn_work") end,
  forget = function(name) workers[name], cfg.workers[name] = nil, nil saveConfig() claim() end,
  status = function()
    local offline = 0
    for _, inv in pairs(store.invs) do if inv.role == "storage" and inv.online == false and not inv.fresh then offline = offline + 1 end end
    return problems.twin or jobs.halted or problems.config or store.warnings.full or jobs.warning or problems.engine
      or (#store:withRole("deposit") == 0 and store.scans > 0 and "Set a deposit and an output chest in System")
      or (offline > 0 and offline .. " storage blocks are offline (unloaded?)") or store.warnings.alias
  end,
}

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
  forever("storage", function() store:scan() os.queueEvent("csn_draw") end, 3),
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
    while true do net:send("all", { t = "controller", id = os.getComputerID() }) sleep(10) end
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
