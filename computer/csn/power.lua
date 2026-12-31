-- Engines and boilers that run only while something needs them.
--
-- Who needs power: a machine that names a gauge (Options, "Power shown by"). Who gives it: an engine
-- that names the same gauge. When such a machine has work, engines are started one after another
-- until the gauge is content; a minute after the last work they are stopped again.
-- How they are stopped, as read from the mods of Warzone 1.5.4:
--  * Petrochem engines run at (15 - redstone signal) / 15 of their speed: a full signal stops them.
--    A clutch stops with a signal as well. A Redstone Relay on the cable gives that signal.
--  * A steam engine stops when its boiler gets no water. A boiler keeps no water: it looks at what
--    came in during each of the last ten quarter seconds and counts the best of them, so one push
--    of 50 mB per level every two seconds or so is a full supply.
--  * Without a relay an engine is only no longer refilled, and runs until its tank is empty.
local U = require("csn.util")
local P = {}
P.__index = P
local REST, STEP = 60, 8 -- seconds without work before stopping; seconds before one more engine is tried
local SIDES = { "top", "bottom", "left", "right", "front", "back" }

function P.new(store, jobs, workers)
  return setmetatable({ store = store, jobs = jobs, workers = workers, groups = {} }, P)
end

--- Is the power on this gauge something CSN can switch on? Then missing power is no reason to give up.
function P:switched()
  local out = {}
  for name, w in pairs(self.workers) do
    local c = w.cfg
    if c and c.supply and c.demand and not w.conflict then
      for _, g in ipairs(c.gauges or {}) do
        out[g] = out[g] or {}
        table.insert(out[g], name)
      end
    end
  end
  for _, list in pairs(out) do table.sort(list) end
  return out
end

-- Seconds since anything needed the power this gauge shows. math.huge = not since the start.
function P:idle(g)
  local now, last = os.clock(), self.jobs.asked[g]
  for _, j in ipairs(self.jobs.state.jobs) do
    if j.state == "run" or j.cancel then
      for _, t in ipairs(j.tasks) do
        for _, x in ipairs((self.workers[t.w] or {}).cfg and self.workers[t.w].cfg.gauges or {}) do if x == g then last = now end end
      end
    end
  end
  self.jobs.asked[g] = last
  return last and now - last or math.huge
end

--- Decide which engines should run.
function P:decide()
  local now, run = os.clock(), {}
  local groups = self:switched()
  self.jobs.rest = {}
  for g, names in pairs(groups) do
    local s = self.groups[g] or { level = 0, since = now }
    self.groups[g] = s
    local read = self.jobs.gauges[g] or {}
    local need
    if read.store then
      -- A battery: fill it up when it runs low, whoever empties it.
      if (read.load or 0) < 0.25 then s.filling = true elseif (read.load or 0) > 0.9 then s.filling = nil end
      need = s.filling or self:idle(g) < REST and not read.on or false
    else need = self:idle(g) < REST end
    if self.store.cfg.stopped then need = false end
    if not need then s.level, s.since = 0, now
    elseif s.level == 0 then s.level, s.since = 1, now
    elseif s.level < #names and now - s.since > STEP and (not read.on or not read.store and (read.load or 0) > 0.95) then
      s.level, s.since = s.level + 1, now
    end
    for i = 1, s.level do run[names[i]] = true end
    -- Off on purpose, or only just started: not a fault.
    self.jobs.rest[g] = not need and "off" or now - s.since < 30 and "starting" or nil
  end
  for name, w in pairs(self.workers) do
    local c = w.cfg
    if c and c.supply then
      local on = not self.store.cfg.stopped and (not c.demand or run[name] or false)
      if on and not w.running then w.fedAt = nil end -- fuel at once, not at the next round
      w.running = on
    end
  end
end

--- A relay that CSN no longer uses must not go on holding an engine.
function P:release(relay)
  for _, side in ipairs(SIDES) do self.store:call(relay, "setOutput", side, false) end
end

--- Give every relay its signal, again now and then in case one was unloaded or replaced.
function P:switch()
  local now, fns = os.clock(), {}
  for _, w in pairs(self.workers) do
    local c = w.cfg
    if c and c.supply and c.relay and (w.signal ~= w.running or not w.signalAt or now - w.signalAt > 10 or w.signalAt > now) then
      local running = w.running
      local on = running == (c.starts or false)
      fns[#fns + 1] = function()
        local ok = true
        for _, side in ipairs(SIDES) do
          local _, err = self.store:call(c.relay, "setOutput", side, on)
          if err then ok = false break end
        end
        w.relayLost = not ok and c.relay .. " does not answer" or nil
        w.signal, w.signalAt = nil, now
        if ok then w.signal = running end
      end
    end
  end
  for i = 1, #fns, 32 do parallel.waitForAll(table.unpack(fns, i, math.min(i + 31, #fns))) end
end

--- Water for boilers. A gap of more than about two seconds stops the engine.
function P:water()
  local now = os.clock()
  for _, w in pairs(self.workers) do
    local c = w.cfg
    if c and c.boiler and c.input and not w.conflict then
      local list, lack = type(c.input) == "table" and c.input or { c.input }, nil
      if not w.lookedAt or now - w.lookedAt > 10 or w.lookedAt > now then
        w.lookedAt, w.dry = now, nil
        for _, n in ipairs(list) do
          local tanks, held = self.store:call(n, "tanks"), false
          -- With an engine on it a boiler never shows any contents. If it does, water would only fill it up.
          for _, t in pairs(type(tanks) == "table" and tanks or {}) do if (t.amount or 0) > 0 then held = true end end
          if type(tanks) ~= "table" then w.dry = n .. " does not answer"
          elseif held then w.dry = n .. " holds fluid like an ordinary tank. Is a steam engine attached to it?" end
        end
      end
      local n = 50 * math.max(1, math.min(18, c.level or 4))
      if w.dry then lack = w.dry
      elseif w.running then
        for _, to in ipairs(list) do
          local got = 0
          self.store:locked(function()
            if self.jobs:free(c.feed) >= n then got = self.store:pour({ { to = to, k = c.feed, n = n } })[1] end
          end)
          if got < n then lack = "Out of " .. U.pretty(c.feed) .. " for " .. (c.label or to) end
        end
      end
      w.waterLack = lack
    end
  end
end

function P:run()
  while true do
    self:decide()
    self:switch()
    self:water()
    sleep(1.5)
  end
end

return P
