-- CSN machine computer: tells the network what a machine can do, and switches it on by
-- redstone only while there is work. Set it up here (csn-machine setup) or at the controller.
local U = require("csn.util")
local Client = require("csn.client")
local PATH = "/csn/state/machine"

local modem, me = Client.cable("computer")

-- The set-up screen, the same one the controller uses. Returns the settings, or nil if cancelled.
local function setup(old)
  local UI, Wizard = require("csn.ui"), require("csn.wizard")
  local pending, result, done = {}, nil, false
  local host = { call = function(...)
    local r = table.pack(pcall(modem.callRemote, ...))
    if r[1] then return table.unpack(r, 2, r.n) end
  end }
  function host.blocks()
    local out = {}
    for _, n in ipairs(modem.getNamesRemote()) do out[#out + 1] = { name = n, types = { modem.getTypeRemote(n) } } end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
  end
  function host.run(fn) pending[#pending + 1] = fn os.queueEvent("csn_work") end
  function host.save(cfg) local ok, err = U.save(PATH, cfg) if ok then result = cfg end return ok, err end
  function host.close() done = true os.queueEvent("csn_done") end
  local ui = UI.new({ store = { cfg = {} }, run = host.run, status = function() end }, term.current())
  ui.wizard, ui.tab = Wizard.new(host, old), "Machines"
  local function draw() ui:frame(function(_, _, h) ui.wizard:draw(ui, 1, h - 1) end) end
  parallel.waitForAny(function()
    draw()
    local timer = os.startTimer(1)
    while not done do
      local e, a, b, c = os.pullEvent()
      if e == "timer" and a == timer then timer = os.startTimer(1) draw()
      elseif ui:handle(e, a, b, c) and not done then draw() end
    end
  end, function()
    while true do
      while #pending > 0 do table.remove(pending, 1)() end
      os.pullEvent("csn_work")
    end
  end)
  term.setBackgroundColour(colours.black)
  term.setTextColour(colours.white)
  term.clear()
  term.setCursorPos(1, 1)
  return result
end

local cfg = U.load(PATH)
if (...) == "setup" then cfg = setup(cfg) or cfg end
-- Without settings it still reports in, so that the controller can set it up.
cfg = cfg or { m = {} }
local blank = #cfg.m == 0 and not cfg.stations
local net = Client.new("machine", modem, me)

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

-- Enrolled first, set up after: then the controller can do the rest.
if not net.mine then net:pair() end
term.clear() term.setCursorPos(1, 1)
if not blank then print("CSN machine " .. me .. ": " .. (cfg.label or cfg.stations and "depot bench" or table.concat(cfg.m, ", "))) end
parallel.waitForAny(function()
  if not blank then while true do os.pullEvent("csn_never") end end
  while true do
    net.busy = true
    if setup() then os.reboot() end
    net.busy = nil
    print("Not set up. Waiting for the controller (Machines, " .. me .. ", Edit).")
    print("Press any key to set it up here.")
    os.pullEvent("key")
    sleep(0.2)
  end
end, function()
  -- Obeys only the controller it was enrolled with.
  net:serve(function(msg)
    if msg.t == "config" then
      local new = U.tidyCfg(msg.cfg)
      local ok, err = false, "these settings make no sense"
      if new then ok, err = U.save(PATH, new) end
      if ok then cfg = new end
      net:reply(msg, { saved = ok, err = not ok and tostring(err) or nil })
      if ok then
        power(false)
        sleep(0.5)
        os.reboot()
      end
    elseif msg.t == "run" then
      lastRun = os.clock()
      if not cfg.grid then power(true)
      elseif pulsed ~= msg.task then
        -- One pulse per task starts the crafters even when some of them are empty.
        pulsed = msg.task
        power(true) sleep(0.3) power(false)
      end
      net:reply(msg, { ready = ready() })
    elseif msg.t == "stop" then power(false) net:reply(msg, { ready = ready() }) end
  end, function() return { t = "hello", v = U.VERSION, cfg = cfg, ready = ready() } end)
end, function()
  while true do
    -- Nobody is watching the output any more: stop before it overflows.
    if os.clock() - lastRun > 60 then power(false) end
    sleep(4)
  end
end)
