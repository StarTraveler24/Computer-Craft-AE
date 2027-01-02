-- CSN on a pocket computer: the controller's screens, from anywhere, over an Ender Modem.
-- This device keeps one secret that belongs to it alone, and that alone opens nothing: somebody has
-- to log in as well. Lost it? Remove it at the controller, or from another pocket computer.
local Client = require("csn.client")
if not term.current().isColour() then error("CSN needs an ADVANCED pocket computer", 0) end
local modem
for _, n in ipairs(peripheral.getNames()) do
  if peripheral.hasType(n, "modem") and peripheral.call(n, "isWireless") then modem = peripheral.wrap(n) break end
end
if not modem then error("Craft this pocket computer together with an Ender Modem first", 0) end

local t = term.current()
local w, h = t.getSize()
local function line(y, text, fg, bg)
  t.setCursorPos(1, y)
  t.setTextColour(fg or colours.white)
  t.setBackgroundColour(bg or colours.black)
  t.write((text .. (" "):rep(w)):sub(1, w))
end
local function page(...)
  Client.paint(t)
  t.setBackgroundColour(colours.black)
  t.clear()
  for i, s in ipairs({ ... }) do line(i, s, i == 1 and colours.yellow or colours.white) end
end

local net = Client.new("pocket", modem)
if (...) == "pair" then net:forget() end
local seq, news, got = -1, nil, nil -- got = the last notification we have

local function status()
  if news and net.link then line(h, news.text, colours.black, news.level == "bad" and colours.orange or colours.lime)
  else
    local s = net.state
    if net.link then -- nothing to add
    elseif s == "Authentication failed" and net.why and #net.why <= w then s = net.why
    elseif #s + 10 <= w then s = s .. " (N: code)" end
    line(h, s, net.link and colours.lightGrey or colours.orange)
  end
end
local function hello() net:send({ t = "screen", w = w, h = h - 1, seq = seq, got = got, name = os.getComputerLabel and os.getComputerLabel() or nil }) end
local function onMessage(m)
  if m.t == "note" then
    if type(m.id) == "number" then got = math.max(got or 0, m.id) end
    news = { text = tostring(m.text), level = m.level }
    status()
    for _, n in ipairs(peripheral.getNames()) do
      if peripheral.hasType(n, "speaker") then pcall(peripheral.call, n, "playNote", m.level == "good" and "bell" or "bass") end
    end
  elseif m.t == "frame" and type(m.lines) == "table" then
    if seq == -1 then Client.paint(t) end
    local whole = m.all or seq ~= -1 and m.seq == seq + 1
    for _, l in ipairs(m.lines) do
      if type(l[1]) == "number" and l[1] < h then t.setCursorPos(1, l[1]) t.blit(l[2], l[3], l[4]) end
    end
    seq = whole and m.seq or -1
    status()
  end
end

while true do
  if not net.mine then net:pair() end
  page("CSN", "", "Calling the controller...", "", "It must be loaded: keep", "its chunks force-loaded,", "or be near it.", "", "Removed there, or a wrong", "code? Press N.")
  status()
  net:start()
  while net.mine do
    local ev = table.pack(os.pullEvent())
    local e, a, b, c = ev[1], ev[2], ev[3], ev[4]
    local what, m = net:feed(table.unpack(ev, 1, ev.n))
    if what == "msg" then onMessage(m)
    elseif what == "up" then seq = -1 hello()
    elseif what == "beat" and net.link then hello()
    elseif e == "csn_link" and not net.link and net.why and (net.mine.trying or not net.was) then
      -- Never been connected since it was switched on: there is room to say what is wrong.
      local lines = { "CSN", "", net.state, "" }
      for i = 1, #net.why, w do lines[#lines + 1] = net.why:sub(i, i + w - 1) end
      page(table.unpack(lines))
      status()
    elseif what == "down" or e == "csn_link" then status()
    elseif e == "mouse_click" and c == h then news = nil status()
    elseif e == "mouse_click" or e == "mouse_scroll" or e == "char" or e == "key" then net:send({ t = "ev", e = { e, a, b, c } })
    elseif e == "term_resize" then w, h = t.getSize() seq = -1 hello() end
  end
end
