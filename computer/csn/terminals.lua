-- Screens elsewhere: terminal computers on the cable and pocket computers. Each gets its own screen,
-- drawn here and sent as text, so it stores nothing and cannot get out of step with the controller.
-- Only enrolled devices get this far (links.lua), and on each of them somebody has to log in.
local UI = require("csn.ui")
local Possession = require("csn.possession")
local T = {}
T.__index = T
local SCREENS = 6 -- of one device

-- Something the window API can draw on, remembering only the finished lines.
local function screen(w, h)
  local s, y = { lines = {} }, 1
  function s.getSize() return w, h end
  function s.setCursorPos(_, b) y = b end
  function s.blit(text, fg, bg) s.lines[y] = { text, fg, bg } end
  function s.isColour() return true end
  function s.getPaletteColour() return 0, 0, 0 end
  for _, n in ipairs({ "setCursorBlink", "setTextColour", "setBackgroundColour", "setPaletteColour", "clear", "clearLine" }) do
    s[n] = function() end
    s[(n:gsub("Colour", "Color"))] = s[n]
  end
  s.isColor, s.getPaletteColor = s.isColour, s.getPaletteColour
  return s
end

function T.new(core) return setmetatable({ core = core, all = {} }, T) end

function T:count()
  local n = 0
  for _ in pairs(self.all) do n = n + 1 end
  return n
end

--- Forget the screens of a device, and log out whoever was on them.
function T:close(device)
  for id, t in pairs(self.all) do
    if t.device == device then t.ui:logout("connection ended") self.all[id] = nil end
  end
end

--- A message from an enrolled device. Nothing in it is taken for granted.
function T:message(device, d, m, send)
  local name = type(m.screen) == "string" and m.screen:match("^%l+$") and #m.screen <= 6 and m.screen or "term"
  local id = device .. "|" .. name
  local t = self.all[id]
  if m.t == "screen" then
    local w, h = m.w, m.h
    if type(w) ~= "number" or type(h) ~= "number" or w ~= w or h ~= h then return end
    w, h = math.floor(math.max(20, math.min(164, w))), math.floor(math.max(10, math.min(81, h)))
    if not t or t.w ~= w or t.h ~= h then
      local n = 0
      for _, x in pairs(self.all) do if x.device == device then n = n + 1 end end
      if not t and n >= SCREENS then return end
      if t then t.ui:logout("screen changed") end
      local s = screen(w, h)
      local place = { kind = self.core.links:placeOf(d), name = d.name, id = device, cap = d.rights or "look" }
      t = { w = w, h = h, out = s, sent = {}, seq = 0, device = device, ui = UI.new(self.core, s, m.touch == true and name or nil, place) }
      t.ui.remote = true
      self.all[id] = t
    elseif m.seq ~= t.seq then t.sent = {} end -- it missed something: send everything again
    t.name, t.send, t.seen = name, send, os.clock()
  elseif t and type(m.e) == "table" then
    local kind, a, b, c = m.e[1], m.e[2], m.e[3], m.e[4]
    local function n(v) return type(v) == "number" and v > -1000 and v < 1000 and v % 1 == 0 end
    -- Only what a keyboard and a touch screen can produce.
    if (kind == "mouse_click" or kind == "mouse_scroll") and n(a) and n(b) and n(c) or kind == "key" and n(a) or kind == "char" and type(a) == "string" and #a == 1 then
      t.ui:handle(kind, a, b, c)
    elseif kind == "monitor_touch" and t.ui.name and n(b) and n(c) then t.ui:handle(kind, t.ui.name, b, c) end
  end
  os.queueEvent("csn_term")
end

function T:draw(t)
  local d = self.core.links.devices[t.device]
  if not d or d.locked then return end
  if d.kind == "pocket" and not Possession.check(self.core,t.device) then return end
  t.ui:draw()
  local lines
  local whole = next(t.sent) == nil
  for y, l in pairs(t.out.lines) do
    local key = l[1] .. l[2] .. l[3]
    if t.sent[y] ~= key then lines = lines or {} lines[#lines + 1], t.sent[y] = { y, l[1], l[2], l[3] }, key end
  end
  if lines then
    t.seq = t.seq + 1
    t.send({ t = "frame", screen = t.name, seq = t.seq, all = whole, lines = lines })
  end
end

function T:run()
  local timer = os.startTimer(1)
  while true do
    local e, a = os.pullEvent()
    if e == "csn_term" or e == "csn_draw" or e == "timer" and a == timer then
      if e == "timer" then
        timer = os.startTimer(1)
        -- Also watch bound pockets that are not displaying a screen (dropped, shut off).
        for id, d in pairs(self.core.links.devices) do
          if d.kind == "pocket" and d.possession and not d.locked then Possession.check(self.core,id) end
        end
      end
      for id, t in pairs(self.all) do
        -- A short loss of contact does not log anybody out; being idle does (guard.lua).
        local d = self.core.links.devices[t.device]
        if d and d.kind == "pocket" and (d.locked or not d.possession) then t.ui:logout("pocket locked") self.all[id] = nil
        elseif os.clock() - t.seen > 60 then t.ui:logout("no contact") self.all[id] = nil
        elseif os.clock() - t.seen < 15 then self:draw(t) end
      end
    end
  end
end

return T
