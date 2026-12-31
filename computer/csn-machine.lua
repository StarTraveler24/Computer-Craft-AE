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

local KINDS = { "create:mixing", "create:compacting", "create:pressing", "create:milling", "create:crushing",
  "create:cutting", "create:deploying", "create:filling", "create:emptying", "create:splashing",
  "create:haunting", "create:item_application", "smelting", "blasting", "smoking", "petrochem:distilling", "petrochem:electrolyzing" }

local function setup()
  local function ask(q, default)
    write(q .. (default and " [" .. default .. "]" or "") .. ": ")
    local a = read()
    return a ~= "" and a or default
  end
  local function block(q, kind, optional)
    local names = {}
    for _, n in ipairs(modem.getNamesRemote()) do
      if modem.hasTypeRemote(n, kind) then names[#names + 1] = n end
    end
    table.sort(names)
    if #names == 0 and optional then return nil end
    print(q)
    for i, n in ipairs(names) do print(" " .. i .. " " .. n) end
    while true do
      local a = ask("number" .. (optional and " (empty = none)" or ""))
      if not a and optional then return nil end
      if names[tonumber(a)] then return names[tonumber(a)] end
    end
  end
  print("What does this machine do?")
  for i, k in ipairs(KINDS) do write(i .. "=" .. k:gsub("^create:", "") .. "  ") end
  print()
  local kind
  repeat
    local a = ask("number or recipe type")
    kind = KINDS[tonumber(a)] or (a and not tonumber(a) and a)
  until kind
  local cfg = { m = { kind } }
  cfg.input = block("Where do ITEMS go in?", "inventory", true)
  cfg.output = block("Where do finished ITEMS come out?", "inventory", true)
  cfg.fluidIn = block("Where do FLUIDS go in?", "fluid_storage", true)
  cfg.fluidOut = block("Where do FLUIDS come out?", "fluid_storage", true)
  if not (cfg.input or cfg.fluidIn) or not (cfg.output or cfg.fluidOut) then
    error("A machine needs at least one input and one output", 0)
  end
  if kind == "create:mixing" or kind == "create:compacting" or kind:find("petrochem") then
    local h = ask("Heat: none, heated or superheated", "none")
    cfg.heat = h ~= "none" and h or nil
  end
  cfg.batch = tonumber(ask("Most recipes to load at once", "8")) or 8
  cfg.side = ask("Redstone side that runs it (empty = always on)")
  cfg.invert = cfg.side and ask("Does redstone STOP it (clutch)? y/n", "y") == "y" or nil
  assert(U.save(PATH, cfg))
  print("Saved.")
  return cfg
end

local cfg = (...) ~= "setup" and U.load(PATH) or setup()
local net = Net.new(modem, modem.getNameLocal())

local function power(on)
  if cfg.side then redstone.setOutput(cfg.side, on ~= (cfg.invert or false)) end
end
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
    if msg.t == "run" then power(true) net:reply(msg, { ready = ready() })
    elseif msg.t == "stop" then power(false) net:reply(msg, { ready = ready() }) end
  end)
end, function()
  while true do
    net:send("all", { t = "hello", role = "machine", cfg = cfg, ready = ready() })
    sleep(4)
  end
end)
