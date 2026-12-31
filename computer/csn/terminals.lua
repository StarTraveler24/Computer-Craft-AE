-- Terminal computers elsewhere on the cable. Each gets its own screen, drawn here and sent as
-- text, so a terminal stores nothing and cannot get out of step with the controller.
local UI = require("csn.ui")
local T = {}
T.__index = T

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

function T.new(net, core) return setmetatable({ net = net, core = core, all = {} }, T) end

function T:count()
  local n = 0
  for _ in pairs(self.all) do n = n + 1 end
  return n
end

--- A screen somewhere says it is there. seq = the last picture it got. send(frame) reaches it.
function T:open(id, w, h, seq, send, touch)
  local t = self.all[id]
  w, h = math.floor(math.max(20, math.min(164, w))), math.floor(math.max(10, math.min(81, h)))
  if not t or t.w ~= w or t.h ~= h then
    local s = screen(w, h)
    t = { w = w, h = h, out = s, sent = {}, seq = 0, ui = UI.new(self.core, s, touch) }
    t.ui.remote = true
    self.all[id] = t
  elseif seq ~= t.seq then t.sent = {} end -- it missed something: send everything again
  t.send, t.seen = send, os.clock()
  os.queueEvent("csn_term")
  return t
end

function T:event(id, ...)
  if self.all[id] then self.all[id].ui:handle(...) end
  os.queueEvent("csn_term")
end

function T:message(msg)
  local id = msg.from .. "|" .. tostring(msg.screen)
  if msg.w and msg.h then
    self:open(id, msg.w, msg.h, msg.seq, function(frame)
      frame.screen = msg.screen
      -- Terminals of every version expect the line number as the key.
      local lines = {}
      for _, l in ipairs(frame.lines) do lines[l[1]] = { l[2], l[3], l[4] } end
      frame.lines = lines
      self.net:send(msg.from, frame)
    end, msg.touch and msg.screen or nil)
  end
  if type(msg.ev) == "table" then self:event(id, table.unpack(msg.ev, 1, 4)) end
end

function T:draw(t)
  t.ui:draw()
  local lines
  local whole = next(t.sent) == nil
  for y, l in pairs(t.out.lines) do
    local key = l[1] .. l[2] .. l[3]
    if t.sent[y] ~= key then lines = lines or {} lines[#lines + 1], t.sent[y] = { y, l[1], l[2], l[3] }, key end
  end
  if lines then
    t.seq = t.seq + 1
    t.send({ t = "frame", seq = t.seq, all = whole, lines = lines })
  end
end

function T:run()
  local timer = os.startTimer(1)
  while true do
    local e, a = os.pullEvent()
    if e == "csn_term" or e == "csn_draw" or e == "timer" and a == timer then
      if e == "timer" then timer = os.startTimer(1) end
      for id, t in pairs(self.all) do
        if os.clock() - t.seen > 15 then self.all[id] = nil else self:draw(t) end
      end
    end
  end
end

return T
