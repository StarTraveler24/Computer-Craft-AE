-- CSN storage terminal: a second screen for the controller, anywhere on the same cable.
-- Uses this computer's screen and every advanced monitor touching it. Shows only what the
-- controller draws, and that is a login page until somebody logs in.
local Client = require("csn.client")
if not term.current().isColour() then error("A terminal needs an advanced computer", 0) end
local modem, me = Client.cable("computer")
local net = Client.new("terminal", modem, me)

local screens = { term = { t = term.current(), seq = 0 } }
for _, n in ipairs(peripheral.getNames()) do
  if #n <= 6 and peripheral.hasType(n, "monitor") and peripheral.call(n, "isColour") then
    local m = peripheral.wrap(n)
    m.setTextScale(0.5)
    screens[n] = { t = m, seq = 0, touch = true }
  end
end

local function hello()
  for id, s in pairs(screens) do
    local w, h = s.t.getSize()
    if w ~= s.w or h ~= s.h then s.w, s.h, s.seq = w, h, -1 end
    net:send({ t = "screen", screen = id, w = w, h = h, seq = s.seq, touch = s.touch })
  end
end
local function waiting(text)
  for _, s in pairs(screens) do
    local w = s.t.getSize()
    Client.paint(s.t)
    s.t.setBackgroundColour(colours.black)
    s.t.setTextColour(colours.orange)
    s.t.clear()
    s.t.setCursorPos(1, 1)
    for y = 1, math.ceil(#text / w) do s.t.setCursorPos(1, y) s.t.write(text:sub((y - 1) * w + 1, y * w)) end
    s.seq = -1
  end
end
local function frame(m)
  local s = screens[m.screen]
  if not s or type(m.lines) ~= "table" then return end
  -- A gap means a lost message: ask for the whole screen again.
  local whole = m.all or s.seq ~= -1 and m.seq == s.seq + 1
  for _, l in ipairs(m.lines) do s.t.setCursorPos(1, l[1]) s.t.blit(l[2], l[3], l[4]) end
  s.seq = whole and m.seq or -1
end

local pass = { mouse_click = "term", mouse_scroll = "term", char = "term", key = "term" }
while true do
  if not net.mine then net:pair() end
  waiting(net.state .. "... (N: type a new code)")
  net:start()
  while net.mine do
    local ev = table.pack(os.pullEvent())
    local what, m = net:feed(table.unpack(ev, 1, ev.n))
    if what == "msg" and m.t == "frame" then frame(m)
    elseif what == "up" then for _, s in pairs(screens) do s.seq = -1 end hello()
    elseif what == "beat" and net.link then hello()
    elseif what == "down" or ev[1] == "csn_link" and not net.link then local text = net.state .. ". " .. (net.why or "") waiting(text:find("N:", 1, true) and text or text .. " (N: type a new code)") end
    local id = pass[ev[1]] or ev[1] == "monitor_touch" and screens[ev[2]] and ev[2]
    if id then net:send({ t = "ev", screen = id, e = { ev[1], ev[2], ev[3], ev[4] } })
    elseif ev[1] == "term_resize" or ev[1] == "monitor_resize" then hello() end
  end
end
