-- The other end of links.lua: what a turtle, machine computer, terminal or pocket computer needs to
-- talk to its one controller. This computer keeps one secret that belongs to it alone, in
-- /csn/state/link. It is worthless for any other computer's name, and can be removed at the controller.
local U = require("csn.util")
local C = require("csn.crypt")
local K = {}
K.__index = K
local PATH, OPEN = "/csn/state/link", 4717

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
  local self = setmetatable({ kind = kind, modem = modem, block = block, state = "Calling... (N: new code)" }, K)
  self.mine = U.load(PATH)
  if not self.mine and kind == "pocket" then
    self.mine = U.load("/csn/state/pocket") -- before v0.6.0
    if self.mine and self:save() then pcall(fs.delete, "/csn/state/pocket") end
  end
  C.gather("/csn/state/seed")
  if block then modem.open(OPEN) end
  return self
end
function K:save() local ok, err = U.save(PATH, self.mine) if not ok then self.state = "Cannot save: " .. tostring(err) end return ok end
function K:forget() pcall(fs.delete, PATH) pcall(fs.delete, PATH .. ".new") self.mine, self.link = nil, nil end

--- Say on the cable that this computer would like to join. Proves nothing and asks for nothing.
function K:announce() if self.block then self.modem.transmit(OPEN, OPEN, { csn = 1, t = "hello", from = self.block, kind = self.kind, v = U.VERSION }) end end

--- Ask for the code until a whole one has been typed. stop() may end it early.
function K:pair(stop)
  local t = term.current()
  local w = t.getSize()
  local typed, bad = "", nil
  local where = self.block and { "At the controller: Security,", "Devices, " .. self.block .. "." } or { "At the controller: Security,", "Devices, + Pair a pocket", "computer." }
  local function draw()
    if t.isColour() then K.paint(t) end
    t.setBackgroundColour(colours.black)
    t.clear()
    local page = { "Join CSN as a " .. self.kind, "" }
    for _, s in ipairs(where) do page[#page + 1] = s end
    for _, s in ipairs({ "Type the 20 letters here", "and press Enter:", "", (typed:gsub("%w%w%w%w%w", "%0 ")) .. "_", "", bad or "" }) do page[#page + 1] = s end
    for i, s in ipairs(page) do
      t.setCursorPos(1, i)
      t.setTextColour(i == 1 and colours.yellow or colours.white)
      t.write(s:sub(1, w))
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
        if code then
          self.mine = { key = C.hex(C.keyOf(code)), channel = C.channelOf(code) }
          if self:save() then return true end
          bad = self.state
        else bad = "That is not a whole code" end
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
  self.asked = { n = C.random(16), e = self.mine.last }
  self.called = os.clock()
  self.modem.transmit(self.mine.channel, self.mine.channel, { t = "h1", n = self.asked.n, e = self.asked.e,
    m = C.hmac(C.bytes(self.mine.key), "h1" .. self.asked.n .. ("%d"):format(self.asked.e)) })
end
function K:start()
  self.modem.open(self.mine.channel)
  self:call()
  self.began, self.timer = os.clock(), os.startTimer(3)
end

--- Look at one event. Returns "up" when connected, "down" when contact was lost, "gone" when this
--- device was removed, "beat" every 3 s, or "msg" and a message from the controller.
function K:feed(e, a, b, _, d)
  if e == "timer" and a == self.timer then
    self.timer = os.startTimer(3)
    local down = self.link and os.clock() - self.heard > 12
    if down then self.link, self.state = nil, "No contact. Trying again (N: new code)" end
    if not self.link then self:call() end
    return down and "down" or "beat"
  end
  -- Removed at the controller while it was away, or the code was wrong: start over. Gives nothing away.
  if e == "char" and (a == "n" or a == "N") and not self.link and not self.busy and os.clock() - self.began > 5 then self:forget() return "gone" end
  if e ~= "modem_message" or type(d) ~= "table" then return end
  if b == OPEN and self.block then
    -- The controller restarted, says somebody. Believing it costs one message.
    if d.csn == 1 and d.t == "controller" and type(d.boot) == "string" and d.boot ~= self.boot and os.clock() - self.called > 2 then
      local known = self.boot
      self.boot = d.boot
      if known or not self.link then self:call() end
    end
    return
  end
  if b ~= self.mine.channel then return end
  if d.t == "h2" and self.asked and type(d.n) == "string" and #d.n == 16 then
    if C.equal(C.hmac(C.bytes(self.mine.key), "h2" .. self.asked.n .. d.n), d.m) then
      self.link, self.asked, self.heard, self.state = C.session(C.bytes(self.mine.key), self.asked.n, d.n), nil, os.clock(), "Connected"
      return "up"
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
      if self:save() then self.link = nil self:call() else self.mine.key = old end
    elseif m.t == "gone" then
      if m.locked then self.link, self.state = nil, "Locked at the controller" return "down" end
      self:forget()
      return "gone"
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
      if not self.mine then self:pair() term.clear() term.setCursorPos(1, 1) print("Joined. CSN " .. self.kind .. " " .. self.block) end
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
  end)
end

return K
