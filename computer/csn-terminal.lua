-- CSN storage terminal: a second screen for the controller, anywhere on the same cable.
-- Uses this computer's screen and every advanced monitor touching it.
local U = require("csn.util")
local Net = require("csn.net")
local UI = require("csn.ui")

local modem = U.wiredModem()
if not modem then error("Place a wired modem next to this computer", 0) end
while not modem.getNameLocal() do
  print("Right-click the wired modem so it turns red...")
  sleep(3)
end
if not term.current().isColour() then error("A terminal needs an advanced computer", 0) end
local net = Net.new(modem, modem.getNameLocal())

local screens = { term = { t = term.current(), seq = 0 } }
for _, n in ipairs(peripheral.getNames()) do
  if #n <= 6 and peripheral.hasType(n, "monitor") and peripheral.call(n, "isColour") then
    local m = peripheral.wrap(n)
    m.setTextScale(0.5)
    screens[n] = { t = m, seq = 0, touch = true }
  end
end
local heard

local function hello()
  for id, s in pairs(screens) do
    local w, h = s.t.getSize()
    if w ~= s.w or h ~= s.h then s.w, s.h, s.seq = w, h, -1 end
    net:send("controller", { t = "term", screen = id, w = w, h = h, seq = s.seq, touch = s.touch })
  end
end

local function waiting(text)
  for _, s in pairs(screens) do
    UI.paint(s.t)
    s.t.setBackgroundColour(colours.black)
    s.t.setTextColour(colours.orange)
    s.t.clear()
    s.t.setCursorPos(1, 1)
    s.t.write(text)
    s.seq = -1
  end
end
waiting("Looking for the CSN controller...")

parallel.waitForAny(function()
  net:listen(function(msg)
    local s = msg.t == "frame" and screens[msg.screen]
    if s then
      heard = os.clock()
      -- A gap means a lost message: ask for the whole screen again.
      local whole = msg.seq == s.seq + 1 or msg.all
      if msg.all == nil then whole = whole or msg.seq == 1 or s.seq == -1 end -- a controller older than v0.5.1
      for y, l in pairs(msg.lines) do
        s.t.setCursorPos(1, y)
        s.t.blit(l[1], l[2], l[3])
      end
      s.seq = whole and msg.seq or -1
    elseif msg.t == "controller" then heard = os.clock() end
  end)
end, function()
  while true do
    hello()
    sleep(4)
    if heard and os.clock() - heard > 25 then heard = nil waiting("The controller does not answer. Is it loaded?") end
  end
end, function()
  local pass = { mouse_click = "term", mouse_scroll = "term", char = "term", key = "term" }
  while true do
    local ev = table.pack(os.pullEvent())
    local id = pass[ev[1]] or ev[1] == "monitor_touch" and screens[ev[2]] and ev[2]
    if id then net:send("controller", { t = "term", screen = id, ev = { ev[1], ev[2], ev[3], ev[4] } })
    elseif ev[1] == "term_resize" or ev[1] == "monitor_resize" then hello() end
  end
end)
