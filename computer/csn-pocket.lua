-- CSN on a pocket computer: the controller's screens, from anywhere, over an Ender Modem.
-- This device keeps one secret that belongs to it alone. Lost it? Remove it at the controller.
local U = require("csn.util")
local C = require("csn.crypt")
local UI = require("csn.ui")
local PATH = "/csn/state/pocket"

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
  UI.paint(t)
  t.setBackgroundColour(colours.black)
  t.clear()
  for i, s in ipairs({ ... }) do line(i, s, i == 1 and colours.yellow or colours.white) end
end

local mine = U.load(PATH)
if (...) == "pair" then mine = nil end
local function save() local ok, err = U.save(PATH, mine) if not ok then error("Cannot save: " .. tostring(err), 0) end end
if not mine then
  local text, bad = "", nil
  while true do
    page("Pair with CSN", "", "At the controller: Setup,", "+ Pair a pocket computer.", "Type the 20 letters here", "and press Enter:", "", (text:gsub("%w%w%w%w%w", "%0 ")) .. "_", "", bad or "")
    local e, a = os.pullEvent()
    C.stir(e, a)
    if e == "char" and a:match("%w") and #text < 20 then text, bad = text .. a:upper(), nil
    elseif e == "paste" then text = (text .. a:upper():gsub("[^%w]", "")):sub(1, 20)
    elseif e == "key" and a == keys.backspace then text = text:sub(1, -2)
    elseif e == "key" and a == keys.enter then
      local code = C.readCode(text)
      if code then mine = { key = C.hex(C.keyOf(code)), channel = C.channelOf(code) } save() break end
      bad = "That is not a whole code"
    end
  end
end

local link, state, heard, seq, news, pin = nil, "Calling CSN...", nil, 0, nil, nil
local got -- the last notification we have
local asked -- { n, e }: our half of a connection being made
modem.open(mine.channel)

local function send(msg) if link then modem.transmit(mine.channel, mine.channel, C.seal(link.up, textutils.serialiseJSON(msg))) end end
local function status()
  if news and link then line(h, news.text, colours.black, news.level == "bad" and colours.orange or colours.lime)
  else line(h, state, link and heard and colours.lightGrey or colours.orange) end
end
local function call()
  C.stir("call")
  -- Later than anything sent before, also after a restart within the same moment.
  mine.last = math.max(os.epoch("utc"), (mine.last or 0) + 1)
  asked = { n = C.random(16), e = mine.last }
  modem.transmit(mine.channel, mine.channel, { t = "h1", n = asked.n, e = asked.e, m = C.hmac(C.bytes(mine.key), "h1" .. asked.n .. ("%d"):format(asked.e)) })
end
local function hello() send({ t = "screen", w = w, h = h - 1, seq = seq, got = got, name = os.getComputerLabel and os.getComputerLabel() or nil }) end
local function askPin(left)
  pin = pin or ""
  page("CSN", "", "PIN of this device:", ("*"):rep(#pin) .. "_", "", left and left < 5 and left .. " tries left" or "")
  status()
end

local function onMessage(msg)
  if type(msg) ~= "table" then return end
  if msg.t == "h2" and asked and type(msg.n) == "string" and #msg.n == 16 then
    if C.equal(C.hmac(C.bytes(mine.key), "h2" .. asked.n .. msg.n), msg.m) then
      link, asked, seq, heard = C.session(C.bytes(mine.key), asked.n, msg.n), nil, -1, os.clock()
      state = "Connected"
      hello()
    end
  elseif msg.t == "d" and link then
    local text = C.open(link.down, msg)
    local m = text and textutils.unserialiseJSON(text)
    if type(m) ~= "table" then return end
    heard = os.clock()
    if m.t == "key" and type(m.key) == "string" and #m.key == 64 then
      -- Saved before it is used: if this fails, the old one still works and we are sent it again.
      mine.key = m.key
      save()
      link = nil
      call()
    elseif m.t == "pin" then askPin(m.left)
    elseif m.t == "ok" and pin then pin, seq = nil, -1 hello()
    elseif m.t == "gone" then link, state = nil, m.why askPin() pin = nil page("CSN", "", tostring(m.why)) status()
    elseif m.t == "note" then
      if type(m.id) == "number" then got = math.max(got or 0, m.id) end
      news = { text = tostring(m.text), level = m.level }
      status()
      for _, n in ipairs(peripheral.getNames()) do
        if peripheral.hasType(n, "speaker") then pcall(peripheral.call, n, "playNote", m.level == "good" and "bell" or "bass") end
      end
    elseif m.t == "frame" and type(m.lines) == "table" then
      pin = nil
      if seq == -1 then UI.paint(t) end
      local whole = m.all or seq ~= -1 and m.seq == seq + 1
      for _, l in ipairs(m.lines) do
        if type(l[1]) == "number" and l[1] < h then t.setCursorPos(1, l[1]) t.blit(l[2], l[3], l[4]) end
      end
      seq = whole and m.seq or -1
      status()
    end
  end
end

page("CSN", "", "Calling the controller...", "", "It must be loaded: keep", "its chunks force-loaded,", "or be near it.", "", "Removed there? Pair again:", "hold Ctrl+T, then type", "csn-pocket pair")
status()
call()
local timer = os.startTimer(3)
while true do
  local e, a, b, c, d = os.pullEvent()
  C.stir(e, a, b, c)
  if e == "modem_message" and b == mine.channel then onMessage(d)
  elseif e == "timer" and a == timer then
    timer = os.startTimer(3)
    if link and os.clock() - heard > 12 then link, state = nil, "No contact. Trying again..." status() end
    if link then if not pin then hello() else send({ t = "alive" }) end else call() end
  elseif pin then
    if e == "char" and a:match("%d") and #pin < 12 then pin = pin .. a askPin()
    elseif e == "key" and a == keys.backspace then pin = pin:sub(1, -2) askPin()
    elseif e == "key" and a == keys.enter then send({ t = "pin", pin = pin }) pin = "" end
  elseif e == "mouse_click" and c == h then news = nil status()
  elseif e == "mouse_click" or e == "mouse_scroll" or e == "char" or e == "key" then send({ t = "ev", e = { e, a, b, c } })
  elseif e == "term_resize" then w, h = t.getSize() seq = -1 hello() end
end
