-- CSN machine controller: tells the network what a Create machine (or furnace) can do,
-- and switches it on only while there is work. Run "csn-machine setup" once.
local U = require("csn.util")
local Net = require("csn.net")
local PATH = "/csn/state/machine"

local modem = U.wiredModem()
if not modem then error("Place a wired modem next to this computer", 0) end
while not modem.getNameLocal() do
  print("Right-click the wired modem so it turns red...")
  sleep(3)
end

-- { recipe type, what to build }
local KINDS = {
  { "create:pressing", "press" }, { "create:mixing", "mixer" }, { "create:compacting", "press on basin" },
  { "create:crushing", "crushing wheels" }, { "create:milling", "millstone" }, { "create:cutting", "saw" },
  { "create:deploying", "deployer" }, { "create:item_application", "deployer on blocks" },
  { "create:filling", "spout" }, { "create:emptying", "drain" },
  { "create:splashing", "fan + water" }, { "create:haunting", "fan + soul fire" },
  { "create:mechanical_crafting", "mechanical crafters" }, { "create:sequenced_assembly", "assembly line" },
  { "smelting", "furnace" }, { "blasting", "blast furnace" }, { "smoking", "smoker" },
  { "petrochem:distilling", "distillation tower" }, { "petrochem:electrolyzing", "electrolyzer" },
}

local function ask(q, default)
  write(q .. (default and " [" .. default .. "]" or "") .. ": ")
  local a = read()
  return a ~= "" and a or default
end

local function withKind(kind)
  local names = {}
  for _, n in ipairs(modem.getNamesRemote()) do
    if modem.hasTypeRemote(n, kind) then names[#names + 1] = n end
  end
  table.sort(names)
  return names
end

-- Pick one block, or several when many is set.
local function block(q, kind, many)
  local names = withKind(kind)
  if #names == 0 then return nil end
  print(q)
  for i, n in ipairs(names) do print(" " .. i .. " " .. n) end
  while true do
    local a = ask(many and "numbers, like 1 3 (empty = none)" or "number (empty = none)")
    if not a then return nil end
    local got, ok = {}, true
    for x in a:gmatch("%S+") do
      if names[tonumber(x)] then got[#got + 1] = names[tonumber(x)] else ok = false end
    end
    if ok and #got == 1 then return got[1] end
    if ok and many and #got > 1 then return got end
  end
end

-- Crafters are only numbered, so find each one by watching where an item appears.
local function crafterWall()
  local w, h
  repeat w = tonumber(ask("How many crafters WIDE")) until w and w >= 1 and w <= 9
  repeat h = tonumber(ask("How many crafters HIGH")) until h and h >= 1 and h <= 9
  local names, used, grid = {}, {}, {}
  for _, n in ipairs(withKind("inventory")) do
    if modem.getTypeRemote(n) == "create:mechanical_crafter" then names[#names + 1] = n end
  end
  if #names < w * h then
    error("Only " .. #names .. " crafters are on the cable. Each one needs its own wired modem, switched on.", 0)
  end
  print("Stop the crafters' rotation first. Then put one item into each crafter as asked, facing their front.")
  for y = 1, h do
    grid[y] = {}
    for x = 1, w do
      print("Row " .. y .. " from the top, number " .. x .. " from the left...")
      while not grid[y][x] do
        for _, n in ipairs(names) do
          local list = not used[n] and modem.callRemote(n, "list")
          if list and next(list) then grid[y][x], used[n] = n, true break end
        end
        sleep(0.2)
      end
    end
  end
  print("Done. Take the items out again.")
  return grid
end

local function setup()
  print("What is this machine?")
  local line = {}
  for i, k in ipairs(KINDS) do line[i] = i .. " " .. k[2] end
  textutils.pagedPrint(table.concat(line, "\n"), 8)
  local kind
  repeat
    local a = ask("number or recipe type")
    kind = KINDS[tonumber(a)] and KINDS[tonumber(a)][1] or (a and a:find("%a") and a)
  until kind
  local cfg = { m = { kind } }
  if kind == "create:mechanical_crafting" then
    cfg.grid = crafterWall()
  else
    cfg.input = block("Where do ITEMS go in?", "inventory")
    cfg.fluidIn = block("Where do FLUIDS go in?", "fluid_storage")
  end
  cfg.output = block("Where do finished ITEMS come out?", "inventory", true)
  cfg.fluidOut = block("Where do FLUIDS come out?", "fluid_storage", true)
  if not (cfg.input or cfg.fluidIn or cfg.grid) or not (cfg.output or cfg.fluidOut) then
    error("A machine needs at least one input and one output", 0)
  end
  if kind == "create:mixing" or kind == "create:compacting" or kind:find("petrochem") then
    local h = ask("Heat: none, heated or superheated", "none")
    cfg.heat = h ~= "none" and h or nil
  end
  if kind == "petrochem:distilling" then
    cfg.mode = "DISTIL_" .. ask("Mode set on the controller: flash, atmospheric or vacuum", "atmospheric"):upper()
  end
  if kind == "create:sequenced_assembly" then
    repeat cfg.only = ask("Item this line makes (like create:precision_mechanism)") until cfg.only and cfg.only:find(":")
    cfg.quiet = tonumber(ask("Longest time between two products, in seconds", "90")) or 90
  end
  if not cfg.grid then cfg.batch = tonumber(ask("Most recipes to load at once", cfg.only and "1" or "8")) or 8 end
  repeat
    cfg.side = ask(cfg.grid and "Side whose redstone starts the crafters" or "Redstone side that runs it (empty = always on)")
    local ok = not cfg.side
    for _, s in ipairs(redstone.getSides()) do if s == cfg.side then ok = true end end
  until ok and (cfg.side or not cfg.grid)
  if cfg.side and not cfg.grid then
    cfg.invert = ask("Does redstone STOP it (clutch)? y/n", "y") == "y" or nil
  end
  assert(U.save(PATH, cfg))
  print("Saved.")
  return cfg
end

local cfg = (...) ~= "setup" and U.load(PATH) or setup()
local net = Net.new(modem, modem.getNameLocal())

local function power(on)
  if cfg.side then redstone.setOutput(cfg.side, on ~= (cfg.invert or false)) end
end
local lastRun, pulsed = 0, nil
power(false) -- after a restart, wait for the controller to say what is loaded

-- With a speedometer touching this computer we can tell if the machine is turning.
local function speed()
  for _, n in ipairs(peripheral.getNames()) do
    if #n <= 6 and peripheral.getType(n) == "Create_Speedometer" then -- directly beside us
      return peripheral.call(n, "getSpeed")
    end
  end
end
local function ready() local s = speed() return s == nil or s ~= 0 end

print("CSN machine " .. net.me .. ": " .. table.concat(cfg.m, ", "))
parallel.waitForAny(function()
  net:listen(function(msg)
    if msg.t == "run" then
      lastRun = os.clock()
      if not cfg.grid then power(true)
      elseif pulsed ~= msg.task then
        -- One pulse per task starts the crafters even when some of them are empty.
        pulsed = msg.task
        power(true) sleep(0.3) power(false)
      end
      net:reply(msg, { ready = ready() })
    elseif msg.t == "controller" and msg.stopped then power(false)
    elseif msg.t == "stop" then power(false) net:reply(msg, { ready = ready() }) end
  end)
end, function()
  while true do
    -- Nobody is watching the output any more: stop before it overflows.
    if os.clock() - lastRun > 60 then power(false) end
    net:send("all", { t = "hello", v = U.VERSION, role = "machine", cfg = cfg, ready = ready() })
    sleep(4)
  end
end)
