-- Every other computer CSN talks to: turtles, machine computers and terminals on the cable, and
-- pocket computers over an Ender Modem. Anyone may be listening and sending on both, so:
--  * a device is enrolled by an administrator, with a code typed once and replaced right after
--  * names, computer ids and distances prove nothing; only the secret of that one device does
--  * every message is encrypted, authenticated, and accepted once, in order, in its own connection
--  * a turtle or machine is bound to one block on the cable; elsewhere it has to be approved again
--  * unknown computers may say that they are there. That is all they can do.
-- A connection: h1 (device: random, time) -> h2 (controller: random) -> sealed messages.
local U = require("csn.util")
local C = require("csn.crypt")
local L = {}
L.__index = L
local PATH = "/csn/state/devices"
L.CHANNEL = 4717 -- open announcements on the cable: "I am here", and nothing else
local JUNK, WINDOW, CALM = 60, 5, 30 -- worthless messages per 5 s before a channel is closed for 30 s
local ALL, REAL = 240, 150 -- worthless radio messages of all channels together; real ones of one device
local MOST, AIR = 64, 16 -- devices in all, and by radio
local HELD = 10 -- answers a device may still come back to: on a busy server they take seconds
L.KINDS = { turtle = "crafting turtle", machine = "machine computer", terminal = "terminal", pocket = "pocket computer", backup = "backup computer" }

local function now() return os.epoch("utc") end
local function text(v, most) return type(v) == "string" and #v > 0 and #v <= most and not v:find("[%c\127-\255]") and v or nil end
local function whole(v, a, b) return type(v) == "number" and v >= a and v <= b and v % 1 == 0 end

function L.new(core, nets)
  local self = setmetatable({ core = core, nets = nets, heard = {}, links = {}, shut = {}, junk = {}, rate = {}, seen = {}, tries = {},
    replies = {}, nextId = 0, boot = nil }, L)
  local saved, damaged = U.load(PATH)
  -- Nobody gets in because a file is broken: devices simply have to be enrolled again.
  self.damaged = damaged or nil
  self.state = saved or {}
  self.state.devices, self.state.gone = self.state.devices or {}, self.state.gone or {}
  self.devices = self.state.devices
  -- Before v0.6.0 pocket computers were kept with the ordinary settings.
  local cfg = core.store.cfg
  if cfg.pockets then
    for id, d in pairs(cfg.pockets) do
      if not self.devices[id] and not d.code then
        d.kind, d.pin, d.bad, d.age = "pocket", nil, nil, now()
        self.devices[id] = d
      end
    end
    if self:save() then cfg.pockets = nil core.save() end
  end
  self.boot = C.hex(C.random(6))
  self:listen()
  self:tune()
  return self
end
function L:listen() for _, n in ipairs(self.nets:spoken()) do pcall(n.modem.open, L.CHANNEL) end end
--- Is a block there, on this cable? net = nil means the storage cable.
function L:present(block, net)
  local n = self.nets:side(net) or not net and self.nets.main
  return n and n.use ~= "off" and n.modem.isPresentRemote(block) or false
end

function L:save()
  local ok, err = U.save(PATH, self.state, true)
  self.problem = not ok and "Cannot save the device list: " .. tostring(err) or nil
  return ok
end

--- The wireless modem, if there is one: beside the controller, or on the private cable.
function L:find()
  if self.air and peripheral.getType(self.airSide) then return self.air end
  self.air, self.airSide = nil, nil
  for _, n in ipairs(self.nets:peripherals()) do
    if peripheral.hasType(n, "modem") and peripheral.call(n, "isWireless") then self.air, self.airSide = peripheral.wrap(n), n break end
  end
  self:tune()
  return self.air
end
function L:modemOf(d)
  if d.kind == "pocket" then return self.air, self.airSide end
  local n = self.nets:side(d.net) or not d.net and self.nets.main
  if n and n.use ~= "off" and (n.use ~= "public" or d.kind == "terminal") then return n.modem, n.side end
end
--- Where a screen on this device is: see guard.lua.
function L:placeOf(d)
  if d.kind == "pocket" then return "air" end
  local n = self.nets:side(d.net)
  return n and n.use == "public" and "public" or "cable"
end

-- Listen only where a device is expected.
function L:tune()
  self.byChannel, self.byBlock = {}, {}
  for id, d in pairs(self.devices) do
    if not d.locked and (not d.code or now() < d.expires) then self.byChannel[d.channel] = id end
    if d.block then self.byBlock[d.block] = id end
  end
  self.opened = self.opened or {}
  for ch, m in pairs(self.opened) do
    if not self.byChannel[ch] or self.shut[ch] then pcall(m.close, ch) self.opened[ch] = nil end
  end
  for ch, id in pairs(self.byChannel) do
    local m = self:modemOf(self.devices[id])
    -- Every time, not only once: a modem whose chunk was away or that was replaced has forgotten it.
    if m and not self.shut[ch] and pcall(m.open, ch) then self.opened[ch] = m end
  end
end

-- ------------------------------------------------------------- enrolling. Only guard.lua calls these.

--- Make a code for one new device. Returns its id, or nil and why not.
function L:enroll(kind, block, rights, net)
  if not L.KINDS[kind] then return nil, "Not a kind of device" end
  if kind == "pocket" and not self:find() then return nil, "Connect an Ender Modem first" end
  for id, d in pairs(self.devices) do if d.code then self:remove(id) end end -- one at a time
  local n, air = 0, 0
  for _, d in pairs(self.devices) do n = n + 1 if d.kind == "pocket" then air = air + 1 end end
  if n >= MOST or kind == "pocket" and air >= AIR then return nil, (n >= MOST and MOST or AIR) .. " devices is the most" end
  if block then
    if self.byBlock[block] then return nil, block .. " is enrolled already. Remove it first." end
    if not self:present(block, net) then return nil, block .. " is not on the cable" end
    if net == self.nets.main.side then net = nil end
    if net and self.nets:side(net).use == "public" and kind ~= "terminal" then return nil, "Only terminals may be on a public cable" end
  elseif kind ~= "pocket" then return nil, "Which block?" end
  local code repeat code = C.pairCode() until not self.byChannel[C.channelOf(code)] and C.channelOf(code) ~= L.CHANNEL
  local id = C.hex(C.random(6))
  for i, x in ipairs(self.state.was or {}) do if x.block == block and x.kind == kind then table.remove(self.state.was, i) break end end
  self.devices[id] = { kind = kind, name = block or "new device", block = block, key = C.hex(C.keyOf(code)), channel = C.channelOf(code),
    rights = rights, net = net, code = code, expires = now() + 600000, last = 0 }
  if block then self.seen[block], self.tries[block] = nil, nil end
  if not self:save() then self.devices[id] = nil return nil, self.problem end
  self:tune()
  return id
end
function L:stopEnrolling() for id, d in pairs(self.devices) do if d.code then self:remove(id) end end end
function L:drop(id)
  self.links[id] = nil
  if self.core.terminals then self.core.terminals():close(id) end
end
--- Worthless from this moment on. by = who did it.
function L:remove(id, by)
  local d = self.devices[id]
  if not d then return nil, "No such device" end
  if not d.code then
    self:send(id, { t = "gone" })
    table.insert(self.state.gone, 1, { name = d.name, kind = d.kind, at = now(), by = by })
    self.state.gone[21] = nil
  end
  self.devices[id] = nil
  self:drop(id)
  self:save()
  self:tune()
  return true
end
function L:change(id, field, value)
  local d = self.devices[id]
  if not d then return nil, "No such device" end
  if field == "locked" and value then self:send(id, { t = "gone", locked = true }) end
  d[field] = value
  if field == "block" then d.moved = nil end
  self:drop(id) -- it has to connect again under the new rules
  self:save()
  self:tune()
  return true
end
--- Give a device a new secret the next time it says something.
function L:renew(id) local d = self.devices[id] if not d then return nil, "No such device" end d.age = 0 self:save() return true end

function L:online(id) local l = self.links[id] return l and l.active and os.clock() - l.active.heard < 15 or false end

-- ------------------------------------------------------------- sending

function L:send(id, msg)
  local l, d = self.links[id], self.devices[id]
  local m = d and self:modemOf(d)
  if not l or not l.active or not m then return false end
  return (pcall(m.transmit, d.channel, d.channel, C.seal(l.active.keys.down, textutils.serialiseJSON(msg))))
end

--- Ask the worker at this block something. nil means no answer (perhaps unloaded).
function L:ask(block, msg, timeout)
  local id = self.byBlock[block]
  self.nextId = self.nextId + 1
  local n = self.nextId
  msg.ask = n
  if not id or not self:send(id, msg) then return nil end
  self.replies[n] = id
  local timer = os.startTimer(timeout or 3)
  while type(self.replies[n]) ~= "table" do
    local event, value = os.pullEvent()
    if event == "timer" and value == timer then break end
  end
  os.cancelTimer(timer)
  local r = self.replies[n]
  self.replies[n] = nil
  return type(r) == "table" and r or nil
end

-- Pushed to pocket computers; what one missed it hears when it connects again.
-- Security matters go only to those who may read the log or start a lockdown.
function L:mayHear(d, e)
  if not e.private then return true end
  local accounts = self.core.guard.accounts
  local u = d.rights ~= "look" and d.user and accounts:get(d.user)
  return u and (accounts:can(u, "records") or accounts:can(u, "lockdown")) or false
end
function L:note(e)
  if e.level == "info" then return end
  for id, d in pairs(self.devices) do
    if d.kind == "pocket" and self:online(id) and self.links[id].active.told and self:mayHear(d, e) then self:send(id, { t = "note", level = e.level, text = e.text, id = e.id }) end
  end
end

-- A random word for each cable, so that nobody on one can pretend to have heard the other.
function L:markOf(side)
  self.marks = self.marks or {}
  self.marks[side] = self.marks[side] or C.hex(C.random(8))
  return self.marks[side]
end
function L:announce()
  for _, n in ipairs(self.nets:spoken()) do pcall(n.modem.transmit, L.CHANNEL, L.CHANNEL, { csn = 1, t = "controller", id = os.getComputerID(), boot = self.boot, on = self:markOf(n.side) }) end
end

-- ------------------------------------------------------------- connections

function L:hello(id, d, msg)
  if type(msg.n) ~= "string" or #msg.n ~= 16 then return false end
  if not whole(msg.e, (d.last or 0) + 1, 2 ^ 52) then return false, "replay" end
  local l = self.links[id] or { waiting = {} }
  self.links[id] = l
  if l.asked and l.asked == msg.m then return false, "replay" end -- a real device never asks twice alike
  for _, hex in ipairs({ d.next or false, d.key }) do
    local key = hex and C.bytes(hex)
    if key and C.equal(C.hmac(key, "h1" .. msg.n .. ("%d"):format(msg.e)), msg.m) then
      l.asked = msg.m
      local mine = C.random(16)
      -- It becomes the connection only when the device proves that it can read the answer.
      table.insert(l.waiting, 1, { keys = C.session(key, msg.n, mine), at = msg.e, new = hex == d.next, heard = os.clock() })
      l.waiting[HELD + 1] = nil
      pcall(self:modemOf(d).transmit, d.channel, d.channel, { t = "h2", n = mine, m = C.hmac(key, "h2" .. msg.n .. mine) })
      return true
    end
  end
  return false
end

function L:open(id, msg)
  local l = self.links[id]
  if not l then return nil end
  local plain = l.active and C.open(l.active.keys.up, msg)
  if plain then return plain, l.active end
  for i, s in ipairs(l.waiting) do
    plain = C.open(s.keys.up, msg)
    if plain then
      table.remove(l.waiting, i)
      l.active = s
      local d = self.devices[id]
      d.last = s.at -- anything recorded before this moment is worthless from now on
      if s.new then
        local first = d.code
        d.key, d.next, d.code, d.expires, d.age = d.next, nil, nil, nil, now()
        s.new = nil -- an ordinary connection from now on, which can be given a new secret later
        if first then self.core.enrolled(id, d) end
        self:tune()
      end
      self:save()
      return plain, s
    end
  end
end

function L:receive(side, channel, msg)
  if channel == L.CHANNEL and side ~= self.airSide then return self:discover(msg, side) end
  local id = self.byChannel[channel]
  local d = id and self.devices[id]
  if not d or self.shut[channel] or select(2, self:modemOf(d)) ~= side then return end
  local good, why, most = false, "forged", d.kind == "pocket" and 2000 or 12000
  if type(msg) == "table" and type(msg.m) == "string" and #msg.m <= 32 then
    if msg.t == "h1" then
      local ok, reason = self:hello(id, d, msg)
      good, why = ok, reason or why
    elseif msg.t == "d" and type(msg.b) == "string" then
      if #msg.b > most then why = "oversized"
      else
        local plain, link = self:open(id, msg)
        if plain then
          good = true
          local r = self.rate[id]
          if not r or os.clock() - r.at > WINDOW then r = { at = os.clock(), n = 0 } self.rate[id] = r end
          r.n = r.n + 1
          if r.n > REAL then
            if r.n == REAL + 1 then self.core.guard:suspect("requests", d.name, "sends far too much", { device = id }) end
          else
            local ok, m = pcall(textutils.unserialiseJSON, plain)
            if ok and type(m) == "table" then self:message(id, d, link, m) end
          end
        end
      end
    end
  else why = "malformed" end
  if not good then self:worthless(channel, d, why) end
end

-- Somebody else is sending here. Checking takes time, and a full queue would hurt the storage.
function L:worthless(channel, d, why)
  local function count(key, most)
    local j = self.junk[key]
    if not j or os.clock() - j.at > WINDOW then j = { at = os.clock(), n = 0 } self.junk[key] = j end
    j.n = j.n + 1
    return j.n > most
  end
  self.core.guard:suspect("forged", d.name, why .. " message")
  if count(channel, JUNK) then
    self.shut[channel], self.junk[channel] = os.clock() + CALM, nil
    self:tune()
    self.core.guard:suspect("flood", d.name, "is flooded with worthless messages and cut off for a moment")
  end
  if d.kind == "pocket" and count("air", ALL) then
    for ch, id in pairs(self.byChannel) do if self.devices[id].kind == "pocket" then self.shut[ch] = os.clock() + CALM end end
    self.junk.air = nil
    self:tune()
    self.core.guard:suspect("flood", "The radio", "is flooded: all pocket computers are cut off for a moment")
  end
end

--- How far a device that has a code is, in words for the administrator, and whether that is trouble.
function L:pairing(id)
  local d, l = self.devices[id], self.links[id]
  if not d or not d.code then return nil end
  local t = self.tries[d.block]
  if l and l.active then return "almost done: changing its secret" end
  if l and l.asked then return "right code, answering it" end
  if t and os.clock() - t.at < 15 and t.at - t.since > 4 then return "wrong code typed there", true end
  return "waiting for the code"
end
-- A computer that gets no answer asks why. It is told nothing that helps anybody in: only whether a
-- code is waiting for its name. Whoever asks may be lying, and so may whoever else answers.
function L:hint(msg, net)
  local block = text(msg.from, 60)
  if not block or not self:present(block, net.side) then return end
  local id = self.byBlock[block]
  local d, t = self.devices[id], self.tries[block]
  if net.use == "public" and (msg.kind ~= "terminal" or d and d.kind ~= "terminal") then return end
  if not t or os.clock() - t.at > 20 then
    local n = 0
    for b, x in pairs(self.tries) do if os.clock() - x.at > 20 then self.tries[b] = nil else n = n + 1 end end
    if n >= 16 then return end
    t = { since = os.clock(), at = -9 }
    self.tries[block] = t
  end
  if os.clock() - t.at < 2 then return end
  t.at = os.clock()
  local s = not d and "none" or d.locked and "locked" or self.shut[d.channel] and "busy" or d.code and "code" or "known"
  pcall(net.modem.transmit, L.CHANNEL, L.CHANNEL, { csn = 1, t = "hint", to = block, s = s, heard = d and d.code and self.links[id] and self.links[id].asked and true or nil })
end

-- What unknown computers on the cable say. Only remembered, never acted upon.
function L:discover(msg, side)
  local net = self.nets:side(side)
  if not net or net.use == "off" then return end
  local j = self.junk["open" .. side]
  if not j or os.clock() - j.at > WINDOW then j = { at = os.clock(), n = 0 } self.junk["open" .. side] = j end
  j.n = j.n + 1
  if j.n > 100 then
    if j.n == 101 then self.core.guard:suspect("register", "the cable", "is flooded with announcements") end
    return
  end
  if type(msg) ~= "table" or msg.csn ~= 1 then return end
  if msg.t == "controller" and msg.boot == self.boot then
    -- Our own words, from another cable: the two are connected somewhere. Somebody could also be
    -- carrying them across, which is just as bad to know nothing about.
    local from
    for s, mark in pairs(self.marks or {}) do if mark == msg.on then from = self.nets:side(s) end end
    if from and from ~= net and from.use ~= "off" then
      local a, b = from.side, side
      if a > b then a, b = b, a end
      self.heard[a .. " and " .. b] = { a, b, at = os.clock() }
    end
    return
  end
  if msg.t == "controller" and whole(msg.id, 0, 2 ^ 31) and msg.id ~= os.getComputerID() then self.twin = { id = msg.id, at = os.clock() } return end
  if msg.t == "hello" and msg.try then self:hint(msg, net) end
  local from, kind = text(msg.from, 60), msg.kind or msg.role or (msg.t == "term" and "terminal")
  if msg.t ~= "hello" and msg.t ~= "term" or not from or not L.KINDS[kind] or kind == "pocket" or self.byBlock[from] or net.use == "public" and kind ~= "terminal" then return end
  if not self.seen[from] then
    if not self:present(from, side) then return end
    local n = 0
    for b, s in pairs(self.seen) do if os.clock() - s.at > 30 then self.seen[b] = nil else n = n + 1 end end
    if n >= 16 then return self.core.guard:suspect("register", "the cable", "has too many unknown computers") end
  end
  self.seen[from] = { kind = kind, v = text(msg.v, 20) or "?", at = os.clock(), old = not msg.kind or nil, net = net ~= self.nets.main and side or nil }
end
--- Computers that would like to join: { { block=, kind=, v= }, ... }
function L:strangers()
  local out = {}
  for b, s in pairs(self.seen) do if os.clock() - s.at < 30 and not self.byBlock[b] then out[#out + 1] = { block = b, kind = s.kind, v = s.v, old = s.old, net = s.net } end end
  table.sort(out, function(a, b) return a.block < b.block end)
  return out
end

function L:message(id, d, link, m)
  link.heard = os.clock()
  if not link.new and (d.code or now() - (d.age or 0) > (self.core.guard:setting("rotate")) * 86400000) and os.clock() >= (link.asked or 0) then
    -- First contact: replace the typed code by a secret nobody has seen on a screen. Later: once a week.
    link.asked = os.clock() + (d.code and 0 or 10)
    if not d.next then d.next = C.hex(C.random(32)) self:save() end
    self:send(id, { t = "key", key = d.next })
  end
  if d.code then return end -- until then it can do nothing else
  if d.kind == "pocket" then
    if d.name == "new device" then
      local name = type(m.name) == "string" and m.name:gsub("[^%w %-_]", ""):sub(1, 20) or ""
      d.name = name:find("%w") and name or "Pocket " .. id:sub(1, 4)
      self:save()
    end
    if not link.told then self:catchUp(id, d) link.told = true end
    -- Told only counts once the device says so: it may have been switched off a moment ago.
    if type(m.got) == "number" and m.got > (d.seen or 0) and m.got <= self.core.stats.last then d.seen = m.got self:save() end
  else
    local block = text(m.block, 60)
    if block and block ~= d.block then
      if d.moved ~= block then
        d.moved = block
        self:save()
        self.core.guard:suspect("moved", d.name, "is now at " .. block .. " and has to be approved again", { device = id })
      end
      return
    elseif block and d.moved then d.moved = nil self:save() end
  end
  if m.answer then
    -- Only the worker that was asked can answer.
    if self.replies[m.answer] == id then self.replies[m.answer] = m os.queueEvent("csn_reply") end
  elseif m.t == "hello" then
    if d.kind == "turtle" or d.kind == "machine" then self.core.worker(d, m) self:send(id, { t = "ok" })
    elseif d.kind == "backup" then self.core.backup:reports(id, m) self:send(id, { t = "ok" }) end
  elseif (m.t == "screen" or m.t == "ev") and (d.kind == "pocket" or d.kind == "terminal") then
    self.core.terminals():message(id, d, m, function(frame) return self:send(id, frame) end)
    if m.t == "screen" then self:send(id, { t = "ok" }) end
  elseif m.t == "alive" then self:send(id, { t = "ok" }) end
end

function L:catchUp(id, d)
  local missed, stats = {}, self.core.stats
  d.seen = math.min(d.seen or stats.last, stats.last)
  for _, e in ipairs(stats.events) do
    if e.id > d.seen and e.level ~= "info" and self:mayHear(d, e) then missed[#missed + 1] = e end
    if #missed > 5 then table.remove(missed, 1) end
  end
  for _, e in ipairs(missed) do self:send(id, { t = "note", level = e.level, text = e.text, id = e.id }) end
  self:save()
end

function L:run()
  self:find()
  self:announce()
  local timer, round = os.startTimer(5), 0
  while true do
    local e, a, b, _, msg = os.pullEvent()
    if e == "modem_message" then self:receive(a, b, msg)
    elseif e == "peripheral" and self.nets:side(a) then self.opened = {} self:listen() self:tune() -- a modem that was replaced listens to nothing
    elseif e == "timer" and a == timer then
      timer, round = os.startTimer(5), round + 1
      for ch, till in pairs(self.shut) do if os.clock() >= till then self.shut[ch] = nil end end
      for id, d in pairs(self.devices) do if d.code and now() >= d.expires then self:remove(id) self.core.jobs:event("info", "The code for " .. d.name .. " was not used in time and is worthless now") end end
      if self.twin and os.clock() - self.twin.at > 60 then self.twin = nil end
      if round % 2 == 0 then self:announce() end
      self:find()
      self:listen()
      self:tune()
    end
  end
end

return L
