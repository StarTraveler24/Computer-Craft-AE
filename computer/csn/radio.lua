-- Pocket computers over an Ender Modem. Everyone on the server can listen and send, so:
--  * each device has its own secret, typed in once and replaced right after; it is never sent openly
--  * names, computer ids and distances prove nothing and are not looked at
--  * every message is encrypted, and is accepted once, in order, in its own connection
--  * a device may only do what it was given here, and is checked again at every press
--  * nobody can pair, change or unlock a device over radio
-- A connection: h1 (device: random, time) -> h2 (controller: random) -> sealed messages.
local U = require("csn.util")
local C = require("csn.crypt")
local R = {}
R.__index = R
local LIMIT, WINDOW, CALM = 60, 5, 30 -- worthless messages per 5 s before a channel is closed for 30 s
local TRIES = 5

local function now() return os.epoch("utc") end

--- devices = cfg.pockets, saved by save(): { [id] = { name, key, channel, rights, ... } }
function R.new(core, terminals)
  local self = setmetatable({ core = core, terminals = terminals, links = {}, shut = {}, junk = {} }, R)
  self.cfg = core.store.cfg
  self.cfg.pockets = self.cfg.pockets or {}
  return self
end

--- The wireless modem, if there is one: beside the controller, or anywhere on the cable.
function R:find()
  if self.modem and peripheral.getType(self.side) then return self.modem end
  self.modem, self.side = nil, nil
  for _, n in ipairs(peripheral.getNames()) do
    if peripheral.hasType(n, "modem") and peripheral.call(n, "isWireless") then self.modem, self.side = peripheral.wrap(n), n break end
  end
  self:tune()
  return self.modem
end

-- Listen only where a device is expected.
function R:tune()
  if not self.modem then return end
  self.byChannel = {}
  for id, d in pairs(self.cfg.pockets) do
    if not d.locked and (not d.code or now() < d.expires) then self.byChannel[d.channel] = id end
  end
  for ch in pairs(self.opened or {}) do if not self.byChannel[ch] or self.shut[ch] then pcall(self.modem.close, ch) end end
  self.opened = {}
  for ch in pairs(self.byChannel) do
    if not self.shut[ch] and pcall(self.modem.open, ch) then self.opened[ch] = true end
  end
end

-- ------------------------------------------------------------- set up, only from screens on the cable

function R:pair(rights)
  if not self:find() then return nil, "Connect an Ender Modem first" end
  local n = 0
  for _ in pairs(self.cfg.pockets) do n = n + 1 end
  if n >= 16 then return nil, "16 devices is the most" end
  for id, d in pairs(self.cfg.pockets) do if d.code then self:remove(id) end end
  local code = C.code()
  local id = C.hex(C.random(6))
  self.cfg.pockets[id] = { name = "new device", key = C.hex(C.keyOf(code)), channel = C.channelOf(code), rights = rights, code = code, expires = now() + 600000, last = 0 }
  self.core.save()
  self:tune()
  return id
end
function R:remove(id)
  self.cfg.pockets[id] = nil
  self.links[id] = nil
  self.terminals.all["pocket|" .. id] = nil
  self.core.save()
  self:tune()
end
function R:change(id, field, value)
  local d = self.cfg.pockets[id]
  if not d then return end
  if field == "pin" then d.pin, d.bad = value and C.hex(C.hmac(C.bytes(d.key), "pin" .. value)) or nil, nil
  else d[field] = value end
  if field == "locked" then d.bad = nil end
  self.links[id] = nil -- it has to connect again under the new rules
  self.terminals.all["pocket|" .. id] = nil
  self.core.save()
  self:tune()
end
function R:online(id) local l = self.links[id] return l and l.active and os.clock() - l.active.heard < 15 or false end

-- ------------------------------------------------------------- connections

function R:send(id, msg)
  local l, d = self.links[id], self.cfg.pockets[id]
  if not l or not l.active or not d or not self.modem then return end
  pcall(self.modem.transmit, d.channel, d.channel, C.seal(l.active.keys.down, textutils.serialiseJSON(msg)))
end

-- Pushed to whoever is there; what a device missed it hears when it connects again.
function R:note(e)
  if e.level == "info" then return end
  for id, d in pairs(self.cfg.pockets) do
    if self:online(id) and self.links[id].active.open then
      self:send(id, { t = "note", level = e.level, text = e.text, id = e.id })
    end
  end
end

function R:hello(id, d, msg)
  if type(msg.n) ~= "string" or #msg.n ~= 16 or type(msg.e) ~= "number" then return false end
  -- Written this way round, NaN fails as well.
  if not (msg.e > (d.last or 0) and msg.e < 2 ^ 52) or msg.e % 1 ~= 0 then return false end
  local l = self.links[id] or { waiting = {} }
  self.links[id] = l
  if l.asked and l.asked == msg.m then return false end -- a real device never asks twice alike
  for _, hex in ipairs({ d.next or false, d.key }) do
    local key = hex and C.bytes(hex)
    if key and C.equal(C.hmac(key, "h1" .. msg.n .. ("%d"):format(msg.e)), msg.m) then
      l.asked = msg.m
      local mine = C.random(16)
      -- It becomes the connection only when the device proves that it can read the answer.
      table.insert(l.waiting, 1, { keys = C.session(key, msg.n, mine), at = msg.e, new = hex == d.next, heard = os.clock() })
      l.waiting[4] = nil
      pcall(self.modem.transmit, d.channel, d.channel, { t = "h2", n = mine, m = C.hmac(key, "h2" .. msg.n .. mine) })
      return true
    end
  end
  return false
end

function R:open(id, msg)
  local l = self.links[id]
  if not l then return nil end
  local text = l.active and C.open(l.active.keys.up, msg)
  if text then return text, l.active end
  for i, s in ipairs(l.waiting) do
    text = C.open(s.keys.up, msg)
    if text then
      table.remove(l.waiting, i)
      l.active = s
      local d = self.cfg.pockets[id]
      d.last = s.at -- anything recorded before this moment is worthless from now on
      if s.new then d.key, d.next, d.code, d.expires = d.next, nil, nil, nil self:tune() end
      self.core.save()
      self.terminals.all["pocket|" .. id] = nil
      return text, s
    end
  end
end

function R:receive(side, channel, msg)
  if side ~= self.side then return end
  local id = (self.byChannel or {})[channel]
  local d = id and self.cfg.pockets[id]
  if not d or self.shut[channel] then return end
  local good = false
  if type(msg) == "table" and type(msg.m) == "string" and #msg.m <= 32 then
    if msg.t == "h1" then good = self:hello(id, d, msg)
    elseif msg.t == "d" and type(msg.b) == "string" and #msg.b <= 2000 then
      local text, link = self:open(id, msg)
      if text then
        good = true
        local m = textutils.unserialiseJSON(text)
        if type(m) == "table" then self:message(id, d, link, m) end
      end
    end
  end
  if not good then
    -- Somebody else is sending here. Checking takes time, and a full queue would hurt the storage.
    local j = self.junk[channel]
    if not j or os.clock() - j.at > WINDOW then j = { at = os.clock(), n = 0 } self.junk[channel] = j end
    j.n = j.n + 1
    if j.n > LIMIT then
      self.shut[channel], self.junk[channel] = os.clock() + CALM, nil
      self:tune()
      self.core.jobs:event("bad", "Radio flooded: " .. d.name .. " is cut off for a moment")
    end
  end
end

function R:message(id, d, link, m)
  link.heard = os.clock()
  if not link.new and d.code then
    -- First contact: replace the typed code by a secret nobody has seen on a screen.
    if not d.next then d.next = C.hex(C.random(32)) self.core.save() end
    return self:send(id, { t = "key", key = d.next })
  end
  if d.name == "new device" then
    local name = type(m.name) == "string" and m.name:gsub("[^%w %-_]", ""):sub(1, 20) or ""
    d.name = name:find("%w") and name or "Pocket " .. id:sub(1, 4)
    self.core.save()
  end
  if d.pin and not link.open then
    if m.t == "pin" and type(m.pin) == "string" then
      if C.equal(C.hex(C.hmac(C.bytes(d.key), "pin" .. m.pin:sub(1, 12))), d.pin) then d.bad = nil link.open = true self.core.save()
      else
        d.bad = (d.bad or 0) + 1
        if d.bad >= TRIES then d.locked = true end
        self.core.save()
        if d.locked then
          self:send(id, { t = "gone", why = "Locked after wrong PINs. Unlock it at the controller." })
          self.links[id] = nil
          self:tune()
          self.core.jobs:event("bad", d.name .. " was locked after " .. TRIES .. " wrong PINs")
          return
        end
      end
    end
    if not link.open then return self:send(id, { t = "pin", left = TRIES - (d.bad or 0) }) end
  end
  if not link.open or not link.told then
    link.open, link.told = true, true
    local missed = {}
    d.seen = math.min(d.seen or self.core.stats.last, self.core.stats.last)
    for _, e in ipairs(self.core.stats.events) do
      if e.id > d.seen and e.level ~= "info" then missed[#missed + 1] = e end
      if #missed > 5 then table.remove(missed, 1) end
    end
    for _, e in ipairs(missed) do self:send(id, { t = "note", level = e.level, text = e.text, id = e.id }) end
    self.core.save()
  end
  -- Told only counts once the device says so: it may have been switched off a moment ago.
  if type(m.got) == "number" and m.got > d.seen and m.got <= self.core.stats.last then d.seen = m.got self.core.save() end
  local name = "pocket|" .. id
  if m.t == "screen" and type(m.w) == "number" and type(m.h) == "number" then
    local t = self.terminals:open(name, m.w, m.h, m.seq, function(frame) self:send(id, frame) end)
    t.ui.rights = d.rights
    self:send(id, { t = "ok" })
  elseif m.t == "pin" or m.t == "alive" then self:send(id, { t = "ok" })
  elseif m.t == "ev" and type(m.e) == "table" then
    local e = m.e
    local kind, a = e[1], e[2]
    -- Only what a keyboard and a touch screen can produce.
    if (kind == "mouse_click" or kind == "mouse_scroll") and type(a) == "number" and type(e[3]) == "number" and type(e[4]) == "number"
      or kind == "key" and type(a) == "number" or kind == "char" and type(a) == "string" and #a == 1 then
      self.terminals:event(name, kind, a, e[3], e[4])
    end
  end
end

function R:run()
  self:find()
  local timer = os.startTimer(5)
  while true do
    local e, a, b, _, msg = os.pullEvent()
    if e == "modem_message" then self:receive(a, b, msg)
    elseif e == "timer" and a == timer then
      timer = os.startTimer(5)
      for ch, till in pairs(self.shut) do if os.clock() >= till then self.shut[ch] = nil end end
      for id, d in pairs(self.cfg.pockets) do if d.code and now() >= d.expires then self:remove(id) end end
      self:find()
      self:tune()
    end
  end
end

return R
