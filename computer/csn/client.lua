-- The other end of links.lua: what a turtle, machine computer, terminal or pocket computer needs to
-- talk to its one controller. This computer keeps one secret that belongs to it alone, in
-- /csn/state/link. It is worthless for any other computer's name, and can be removed at the controller.
local U = require("csn.util")
local C = require("csn.crypt")
local K = {}
K.__index = K
local PATH, OPEN = "/csn/state/link", 4717
-- A busy server takes its time: an answer to any of the last calls counts, not only to the newest.
local ASKS, LATE, CHECKS = 10, 8, 40 -- calls remembered; seconds without an answer before saying so; answers looked at per call

-- Dark steel and brass.
K.THEME = { [colours.black] = 0x15181c, [colours.grey] = 0x3a4048, [colours.lightGrey] = 0x8d949c,
  [colours.white] = 0xe8e4da, [colours.blue] = 0x9a6a2c, [colours.yellow] = 0xe0b354, [colours.orange] = 0xe8853a,
  [colours.green] = 0x4a7d3c, [colours.lime] = 0x9ccf6a, [colours.red] = 0xb8392e, [colours.lightBlue] = 0x7cc4d8 }
function K.paint(t) for c, rgb in pairs(K.THEME) do t.setPaletteColour(c, rgb) end end

--- Wait for a wired modem that is switched on. Returns it and this computer's name on the cable.
function K.cable(what)
  local modem = U.wiredModem()
  if not modem then error("Place a wired modem next to this " .. what, 0) end
  while not modem.getNameLocal() do
    print("Right-click the wired modem so it turns red...")
    sleep(3)
  end
  return modem, modem.getNameLocal()
end

--- block = name on the cable; nil for a pocket computer.
function K.new(kind, modem, block)
  local self = setmetatable({ kind = kind, modem = modem, block = block, state = "Authenticating", asks = {}, heard = 0, called = 0, began = 0 }, K)
  self.mine = U.load(PATH)
  if not self.mine and kind == "pocket" then
    self.mine = U.load("/csn/state/pocket") -- before v0.6.0
    if self.mine and self:save() then pcall(fs.delete, "/csn/state/pocket") end
  end
  C.gather("/csn/state/seed")
  if block then modem.open(OPEN) end
  return self
end
function K:save() local ok, err = U.save(PATH, self.mine) if not ok then self:say("Cannot save the secret", tostring(err)) end return ok end
function K:forget() pcall(fs.delete, PATH) pcall(fs.delete, PATH .. ".new") self:close() self.mine, self.link, self.was = nil, nil, nil end
function K:close() if self.mine and self.mine.channel then pcall(self.modem.close, self.mine.channel) end self.asks, self.hint, self.silent = {}, nil, nil end

--- Say on the cable that this computer would like to join. Proves nothing and asks for nothing.
--- try: it has a code already and gets no answer. The controller then says what it knows (see hint).
function K:announce(try) if self.block then self.modem.transmit(OPEN, OPEN, { csn = 1, t = "hello", from = self.block, kind = self.kind, v = U.VERSION, try = try }) end end

--- What is going on, in words. why = what to do about it, or nil. Shown by whoever owns the screen.
function K:say(state, why)
  if state == self.state and why == self.why then return end
  self.state, self.why = state, why
  os.queueEvent("csn_link")
end
-- No answer yet. Everything said here is a guess for people: it rests on what anybody on the cable
-- could have sent, so nothing is decided by it, and this computer goes on trying.
function K:explain()
  if self.link or not self.mine or os.clock() - (self.silent or self.began) < LATE then return end
  local me, h = self.block or "this device", self.hint
  if h and os.clock() - h.at > 15 then h = nil end
  local failed, lost = "Authentication failed", self.mine.trying and "Authenticating" or self.was and "Connection lost" or "Authenticating"
  if h and h.s == "code" then
    if h.heard then return self:say("Authenticating", "The controller knows the code. The server is slow; wait.") end
    return self:say(failed, "The controller waits for another code for " .. me .. ". Press N and type the one it shows now.")
  elseif h and h.s == "none" then
    return self:say(failed, (self.mine.trying and "That code has expired or was replaced." or "The controller does not know " .. me .. " any more.") .. " Make a new code there, then press N here.")
  elseif h and h.s == "known" then
    return self:say(failed, me .. " is enrolled with another secret. Remove it at the controller (Security, Devices), make a new code, then press N here.")
  elseif h and h.s == "locked" then return self:say(failed, me .. " is locked at the controller (Security, Devices).")
  elseif h and h.s == "busy" then return self:say("Authenticating", "The controller is refusing messages for half a minute because of a flood. Wait.")
  elseif not self.block then return self:say(lost, "No answer. Is the base loaded? Wrong code: press N.")
  elseif self.there and os.clock() - self.there < 25 then
    return self:say(self.mine.trying and failed or lost, "A controller is on the cable but does not answer. Wrong code, or it needs csn-update. N: type a new code.")
  end
  self:say(lost, "No controller heard on this cable. Is it loaded and running? Are both modems on one cable? N: type a new code.")
end

--- Ask for the code until a whole one has been typed. stop() may end it early.
function K:pair(stop)
  local t = term.current()
  local w = t.getSize()
  local typed, bad, odd = "", nil, nil
  local where = self.block and { "At the controller: Security,", "Devices, " .. self.block .. "." } or { "At the controller: Security,", "Devices, + Pair a pocket", "computer." }
  local function draw()
    if t.isColour() then K.paint(t) end
    t.setBackgroundColour(colours.black)
    t.clear()
    local page = { "Join CSN as a " .. self.kind, "Waiting for enrollment code" }
    for _, s in ipairs(where) do page[#page + 1] = s end
    for _, s in ipairs({ "Type the 20 letters here", "and press Enter:", "", (typed:gsub("%w%w%w%w%w", "%0 ")) .. "_", "", bad or "" }) do page[#page + 1] = s end
    local i = 0
    for n, s in ipairs(page) do
      repeat
        i = i + 1
        t.setCursorPos(1, i)
        t.setTextColour(i == 1 and colours.yellow or n == #page and colours.orange or colours.white)
        t.write(s:sub(1, w))
        s = s:sub(w + 1)
      until s == ""
    end
  end
  draw()
  self:announce()
  local timer = os.startTimer(4)
  while true do
    local e, a = os.pullEvent()
    if e == "timer" and a == timer then timer = os.startTimer(4) self:announce()
    elseif e == "char" or e == "key" or e == "paste" then
      C.stir(e, a)
      if e == "char" and a:match("%w") and #typed < 20 then typed, bad = typed .. a:upper(), nil
      elseif e == "paste" then typed = (typed .. a:upper():gsub("[^%w]", "")):sub(1, 20)
      elseif e == "key" and a == keys.backspace then typed = typed:sub(1, -2)
      elseif e == "key" and a == keys.enter then
        local code = C.readCode(typed)
        if code and not C.codeFits(code) and odd ~= code then
          odd, bad = code, "A letter is wrong. Compare, or Enter again to try it anyway"
        elseif code then
          self:close()
          -- "trying" until the controller has confirmed it. Nothing counts as joined before that.
          self.mine = { key = C.hex(C.keyOf(code)), channel = C.channelOf(code), trying = true }
          if self:save() then self:say("Authenticating") return true end
          bad, self.mine = self.why or self.state, nil
        else bad = "That is not a whole code (20 letters)" end
      elseif e == "key" and stop and stop(a) then return false end
      draw()
    end
  end
end

function K:send(msg)
  if not self.link then return false end
  msg.block = self.block
  self.modem.transmit(self.mine.channel, self.mine.channel, C.seal(self.link.up, textutils.serialiseJSON(msg)))
  return true
end
function K:reply(msg, answer) answer.answer = msg.ask return self:send(answer) end

function K:call()
  C.stir("call")
  -- Later than anything sent before, also after a restart within the same moment.
  self.mine.last = math.max(os.epoch("utc"), (self.mine.last or 0) + 1)
  local ask = { n = C.random(16), e = self.mine.last }
  table.insert(self.asks, 1, ask)
  self.asks[ASKS + 1] = nil
  self.called, self.checks = os.clock(), 0
  -- A modem that was replaced, or whose chunk was away, listens to nothing. Opening twice does no harm.
  self.modem.open(self.mine.channel)
  if self.block then self.modem.open(OPEN) end
  self.modem.transmit(self.mine.channel, self.mine.channel, { t = "h1", n = ask.n, e = ask.e,
    m = C.hmac(C.bytes(self.mine.key), "h1" .. ask.n .. ("%d"):format(ask.e)) })
  if os.clock() - (self.silent or self.began) > 5 then self:announce(1) end
end
function K:start()
  self.began, self.silent, self.asks = os.clock(), nil, {}
  self:say("Authenticating")
  self:call()
  self.timer = os.startTimer(3)
end

--- Look at one event. Returns "up" when connected, "down" when contact was lost, "gone" when this
--- device was removed, "beat" every 3 s, or "msg" and a message from the controller.
function K:feed(e, a, b, _, d)
  if e == "timer" and a == self.timer then
    self.timer = os.startTimer(3)
    local down = self.link and os.clock() - self.heard > 12
    if down then self.link, self.silent = nil, os.clock() self:say(self.mine.trying and "Authenticating" or "Connection lost", "No contact. Trying again") end
    if not self.link then self:call() self:explain()
    elseif not self.sure and os.clock() - self.linked > LATE then self:say("Waiting for confirmation", "The controller answers but has not finished. Look at Security, Devices there.") end
    return down and "down" or "beat"
  end
  -- Removed at the controller while it was away, or the code was wrong: start over. Gives nothing away.
  if e == "char" and (a == "n" or a == "N") and not self.link and not self.busy and (self.mine.trying or os.clock() - self.began > 5) then self:forget() return "gone" end
  if e ~= "modem_message" or type(d) ~= "table" then return end
  if b == OPEN and self.block then
    -- The controller restarted, says somebody. Believing it costs one message.
    if d.csn == 1 and d.t == "controller" then self.there = os.clock() end
    if d.csn == 1 and d.t == "hint" and d.to == self.block and type(d.s) == "string" then
      self.hint = { s = d.s, heard = d.heard == true, at = os.clock() }
      self:explain()
    elseif d.csn == 1 and d.t == "controller" and type(d.boot) == "string" and d.boot ~= self.boot and os.clock() - self.called > 2 then
      local known = self.boot
      self.boot = d.boot
      if known or not self.link then self:call() end
    end
    return
  end
  if b ~= self.mine.channel then return end
  if d.t == "h2" and type(d.n) == "string" and #d.n == 16 then
    for _, ask in ipairs(self.asks) do
      self.checks = self.checks + 1
      if self.checks > CHECKS then return end
      if C.equal(C.hmac(C.bytes(self.mine.key), "h2" .. ask.n .. d.n), d.m) then
        self.link, self.asks, self.heard, self.sure = C.session(C.bytes(self.mine.key), ask.n, d.n), {}, os.clock(), nil
        self.linked = os.clock()
        self:say("Waiting for confirmation")
        return "up"
      end
    end
  elseif d.t == "d" and self.link then
    local plain = C.open(self.link.down, d)
    local ok, m = pcall(textutils.unserialiseJSON, plain or "")
    if not plain or not ok or type(m) ~= "table" then return end
    self.heard = os.clock()
    if m.t == "key" and type(m.key) == "string" and #m.key == 64 then
      -- Saved before it is used: if this fails, the old one still works and we are sent it again.
      local old = self.mine.key
      self.mine.key = m.key
      if self:save() then self.link, self.asks, self.silent = nil, {}, os.clock() self:call() else self.mine.key = old end
    elseif m.t == "gone" then
      if m.locked then self.link, self.silent = nil, os.clock() self:say("Authentication failed", "Locked at the controller") return "down" end
      self:forget()
      return "gone"
    elseif m.t == "ok" then
      -- Only said to a computer whose enrollment is complete.
      if not self.sure then
        self.sure, self.was, self.silent, self.hint = true, true, nil, nil
        if self.mine.trying then self.mine.trying = nil self:save() end
        self:say("Connected")
      end
      return "msg", m
    elseif m.t == "shell" then
      -- An administrator lets somebody work on this computer.
      _G.csnExit = true
      os.queueEvent("csn_exit")
    elseif m.t == "update" and type(m.version) == "string" then
      -- Only a release signed with the key this computer already knows is ever installed.
      local ok2, err = pcall(function() return require("csn.update").install(nil, m.version) end)
      if ok2 and err == true then os.reboot() end
      self:send({ t = "alive", failed = tostring(err) })
    else return "msg", m end
  end
end

--- For workers: stay connected and hand every message to fn(msg). hello() gives what to report.
function K:serve(fn, hello)
  -- Work takes its time (crafting, a redstone pulse) and must not make this computer deaf meanwhile.
  local work = {}
  parallel.waitForAny(function()
    while true do
      if not self.mine then
        self:pair()
        term.setBackgroundColour(colours.black) term.setTextColour(colours.white)
        term.clear() term.setCursorPos(1, 1)
        print("CSN " .. self.kind .. " " .. self.block)
      end
      self:start()
      while self.mine do
        local what, m = self:feed(os.pullEvent())
        if what == "msg" and #work < 20 then work[#work + 1] = m os.queueEvent("csn_task") end
        if what == "up" or what == "beat" and self.link then self:send(hello()) end
      end
    end
  end, function()
    while true do
      while #work > 0 do fn(table.remove(work, 1)) end
      os.pullEvent("csn_task")
    end
  end, function()
    -- One line for every change, so that what happened can still be read afterwards.
    local told
    while true do
      local now = self.mine and not self.busy and self.state .. (self.why and ": " .. self.why or "")
      if now and now ~= told then
        told = now
        term.setTextColour(self.state == "Connected" and colours.lime or self.why and colours.orange or colours.white)
        print(now)
        term.setTextColour(colours.white)
      end
      os.pullEvent("csn_link")
    end
  end)
end

return K
