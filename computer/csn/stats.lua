-- What was made and used, and what happened, in a file of fixed size. Losing it costs history only,
-- so it is never allowed to take the disk space jobs need.
local U = require("csn.util")
local S = {}
S.__index = S
local PATH = "/csn/state/stats"
local KEYS = 48 -- different things remembered per hour or day; the rest is counted together as "*"
-- made, used: by crafting. put, sent: through the deposit and output chests.
-- busy: seconds each worker worked. wait: seconds work was ready but every fitting machine was taken.
S.KINDS = { "made", "used", "put", "sent", "busy", "wait" }
local SPANS = { { "minutes", 60, 60 }, { "hours", 3600, 48 }, { "days", 86400, 30 } }

local function now() return os.epoch("utc") / 1000 end

function S.new()
  local self = setmetatable({ minutes = {}, levels = {}, since = now() }, S)
  local old = U.load(PATH) or {}
  self.hours, self.days = type(old.hours) == "table" and old.hours or {}, type(old.days) == "table" and old.days or {}
  self.events = type(old.events) == "table" and old.events or {}
  self.last = self.events[#self.events] and self.events[#self.events].id or 0
  self.saved = now()
  return self
end

function S:add(kind, key, n)
  if n == 0 or not key then return end
  local t = now()
  for i, span in ipairs(SPANS) do
    local list, at = self[span[1]], math.floor(t / span[2])
    local b = list[#list]
    if not b or b.at ~= at then
      b = { at = at }
      list[#list + 1] = b
      while #list > span[3] do table.remove(list, 1) end
    end
    b[kind] = b[kind] or {}
    local k = key
    if i > 1 and not b[kind][k] then
      local c = 0
      for _ in pairs(b[kind]) do c = c + 1 end
      if c >= KEYS then k = "*" end
    end
    b[kind][k] = math.floor(((b[kind][k] or 0) + n) * 100 + 0.5) / 100
  end
  self.dirty = true
end

--- Everything of one kind in the last so many minutes, hours or days: { [key] = n }.
function S:sums(kind, span, many)
  local out = {}
  for _, s in ipairs(SPANS) do
    if s[1] == span then
      local first = math.floor(now() / s[2]) - many + 1
      for _, b in ipairs(self[span]) do
        if b.at >= first and b.at < first + many then for k, n in pairs(b[kind] or {}) do out[k] = (out[k] or 0) + n end end
      end
    end
  end
  return out
end

--- Amount per minute over the last ten minutes (or since the start, if that is shorter).
function S:rate(kind, key)
  local many = math.max(1, math.min(10, math.ceil((now() - self.since) / 60)))
  local t = now()
  local n = self:sums(kind, "minutes", many)[key] or 0
  return n / math.max(1, math.min(many, (t - math.max(self.since, (math.floor(t / 60) - many + 1) * 60)) / 60))
end

--- Remember how much of each fluid there is, once a minute, to see what nothing here accounts for.
function S:sample(live)
  local at = math.floor(now() / 60)
  if self.sampled == at then return end
  self.sampled = at
  local s = { at = at, n = {} }
  for k, n in pairs(live) do if k:sub(1, 1) == "~" then s.n[k] = n end end
  self.levels[#self.levels + 1] = s
  while #self.levels > 11 do table.remove(self.levels, 1) end
end

--- Real change of a fluid per minute, whatever caused it. nil = not known yet.
function S:change(key, have)
  local first = self.levels[1]
  local minutes = first and now() / 60 - first.at or 0
  if minutes < 1 then return nil end
  return (have - (first.n[key] or 0)) / minutes
end

--- Write something down. level: "info", "good" or "bad"; private: only for who may see the security log. note(event) is told as well.
function S:event(level, text, private)
  self.last = self.last + 1
  local e = { id = self.last, at = math.floor(now()), level = level, text = text, private = private or nil }
  self.events[#self.events + 1] = e
  while #self.events > 60 do table.remove(self.events, 1) end
  self.dirty, self.soon = true, true
  if self.note then self.note(e) end
end

function S:save()
  local t = now()
  -- Often enough to lose little, seldom enough not to wear on the server.
  if not self.dirty or t - self.saved < (self.soon and 30 or 300) and t >= self.saved then return end
  self.saved = t
  if fs.getFreeSpace("/") < 150000 then self.problem = "Little disk space left: statistics are not saved" return end
  local ok, err = U.save(PATH, { hours = self.hours, days = self.days, events = self.events })
  self.problem = not ok and "Statistics cannot be saved: " .. tostring(err) or nil
  if ok then self.dirty, self.soon = nil, nil end
end

--- "3 min ago"
function S.ago(at)
  local s = math.max(0, now() - at)
  if s < 90 then return math.floor(s) .. " s ago" elseif s < 5400 then return math.floor(s / 60 + 0.5) .. " min ago"
  elseif s < 129600 then return math.floor(s / 3600 + 0.5) .. " h ago" end
  return math.floor(s / 86400 + 0.5) .. " d ago"
end

return S
