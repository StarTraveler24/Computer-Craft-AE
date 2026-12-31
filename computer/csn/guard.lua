-- The one gate. Every change anybody makes, on any screen, is an action in the list below, and
-- happens only here: who is it, may they, from there, now, that much? Screens cannot act by themselves,
-- so a button that is shown by mistake, or a message made up by somebody, changes nothing.
local U = require("csn.util")
local C = require("csn.crypt")
local Accounts = require("csn.accounts")
local G = {}
G.__index = G
local PATH = "/csn/state/guard"
local DAY = 86400000

G.SETTINGS = { idle = { 300, 30, 3600 }, longest = { 43200, 600, 604800 }, rotate = { 7, 1, 90 }, burst = { 2048, 64, 1000000 }, keep = { 8, 1, 50 }, hold = { 3, 1, 30 } }
-- What a device may be used for at most, whoever logs in on it.
G.CAPS = {
  look = { view = true },
  use = { view = true, deposit = true, items = true, fluids = true, craft = true, cancel = true },
}

local function now() return os.epoch("utc") end
local function today() return math.floor(now() / DAY) end
-- Screens where others can stand: by radio, and on a public cable.
local function outside(place) return place.kind == "air" or place.kind == "public" end
local function whole(v, a, b) return type(v) == "number" and v >= a and v <= b and v % 1 == 0 end

function G.new(core)
  local self = setmetatable({ core = core, sessions = {}, marks = {}, last = 0 }, G)
  self.cfg = core.store.cfg
  self.cfg.security, self.cfg.stations = self.cfg.security or {}, self.cfg.stations or {}
  self.accounts, self.audit = Accounts.new(), core.audit
  local state, damaged = U.load(PATH)
  self.state = state or {}
  local s = self.state
  s.throttle, s.used, s.requests, s.nextRequest = s.throttle or {}, s.used or {}, s.requests or {}, s.nextRequest or 1
  if damaged then s.lockdown = { by = "CSN", at = now(), why = "its security file was damaged" } end
  return self
end
function G:save()
  local ok, err = U.save(PATH, self.state)
  self.problem = not ok and "Cannot save the security state: " .. tostring(err) or nil
  return ok
end
function G:setting(name)
  local s, v = G.SETTINGS[name], self.cfg.security[name]
  return whole(v, s[2], s[3]) and v or s[1]
end

-- ------------------------------------------------------------- noticing

function G:log(s, action, what, ok, why, n)
  self.audit:add({ u = s and s.user or nil, d = s and s.place.name or nil, a = action, w = what, ok = ok, y = why, n = n })
end
function G:alert(text) self.core.jobs:event("bad", "SECURITY: " .. text) end

-- kind = { how many, in how many seconds } before somebody is told
local NOTICE = { login = { 5, 600 }, forged = { 20, 60 }, denied = { 8, 60 }, requests = { 1, 60 }, register = { 1, 600 }, moved = { 1, 600 }, changed = { 1, 600 }, burst = { 1, 600 } }
--- Something looks wrong. Every time goes into the log; people are told when it adds up.
function G:suspect(kind, who, what)
  self.audit:add({ d = who, a = "suspicious", w = nil, ok = false, y = what })
  local t, key, rule = os.clock(), kind .. "|" .. who, NOTICE[kind]
  local m = self.marks[key]
  if not m or t - m.at > rule[2] then
    local n = 0
    for k, v in pairs(self.marks) do if t - v.at > 600 then self.marks[k] = nil else n = n + 1 end end
    if n > 60 then return false end
    m = { at = t, n = 0 }
    self.marks[key] = m
  end
  m.n = m.n + 1
  if m.n < rule[1] then return false end
  if not m.told or t - m.told > 600 then
    m.told = t
    self:alert(who .. " " .. what .. (m.n > 1 and " (" .. m.n .. " times)" or ""))
  end
  return true
end

-- ------------------------------------------------------------- logging in

-- After five wrong tries a device has to wait, longer each time; so does an account, except on the
-- controller's own screen, so that nobody can lock the owner out from elsewhere. Kept over restarts.
function G:wait(key)
  local w = self.state.throttle[key]
  if not w then return 0 end
  w.n = math.max(0, w.n - (now() - w.at) / 300000) -- one is forgiven every five minutes
  w.at = now()
  if w.n <= 0 and w.till <= now() then self.state.throttle[key] = nil end
  return math.max(0, math.ceil((math.min(w.till, now() + 900000) - now()) / 1000))
end
function G:wrong(key)
  local w = self.state.throttle[key] or { n = 0, at = now(), till = 0 }
  local many = 0
  for k, x in pairs(self.state.throttle) do if now() - x.at > 3600000 then self.state.throttle[k] = nil else many = many + 1 end end
  if many > 80 then return end
  self.state.throttle[key] = w
  w.n, w.at = w.n + 1, now()
  if w.n >= 4.5 then w.till = now() + math.min(900, 15 * 2 ^ math.min(10, w.n - 5)) * 1000 end
  self:save()
end

--- place = { kind = "own" | "cable" | "public" | "air", name =, id =, cap = } says where the screen is.
function G:login(place, name, pw)
  name = type(name) == "string" and name:sub(1, 16) or ""
  local device, account = "d:" .. (place.id or place.name), "a:" .. name:lower()
  local wait = math.max(self:wait(device), place.kind ~= "own" and self:wait(account) or 0)
  local s = { user = name, place = place }
  if wait > 0 then self:log(s, "log in", nil, false, "too many tries") return nil, "Too many tries. Wait " .. wait .. " s." end
  if self.checking then return nil, "Busy, try again" end
  self.checking = true
  local ok, u = pcall(self.accounts.check, self.accounts, name, pw)
  self.checking = nil
  if not ok then return nil, tostring(u) end
  if not u or u.locked then
    self:wrong(device)
    if self.accounts:get(name) then self:wrong(account) end
    self:log(s, "log in", nil, false, u and "account is locked" or "wrong name or password")
    self:suspect("login", place.name, "tried wrong passwords")
    return nil, "Wrong name or password"
  end
  self.state.throttle[account] = nil
  self:save()
  return self:enter(u, place)
end
function G:enter(u, place)
  self.last = self.last + 1
  local t = os.clock()
  local s = { id = self.last, user = u.name, place = place, since = t, used = t, confirmed = t, times = {} }
  self.sessions[s.id] = s
  u.last = now()
  self.accounts:save()
  self:log(s, "log in", nil, true)
  return s
end
function G:leave(s, why)
  if s and self.sessions[s.id] == s then self.sessions[s.id] = nil self:log(s, "log out", why, true) end
end
function G:endAll(user, except) for _, s in pairs(self.sessions) do if (not user or s.user:lower() == user:lower()) and s ~= except then self:leave(s, "ended") end end end

--- The account behind a session, or nil when it is over.
function G:who(s)
  if not s or self.sessions[s.id] ~= s then return nil end
  local u, t = self.accounts:get(s.user), os.clock()
  if not u or u.locked then self:leave(s, "account closed") return nil end
  if t - s.used > self:setting("idle") or t - s.since > self:setting("longest") then self:leave(s, "timed out") return nil end
  return u
end
function G:touch(s) if self:who(s) then s.used = os.clock() end end
function G:confirm(s, pw)
  local u = self:who(s)
  if not u then return nil, "Log in first" end
  local wait = self:wait("d:" .. (s.place.id or s.place.name))
  if wait > 0 then return nil, "Too many tries. Wait " .. wait .. " s." end
  if self.accounts:check(u.name, pw) ~= u then
    self:wrong("d:" .. (s.place.id or s.place.name))
    self:log(s, "confirm password", nil, false, "wrong password")
    self:suspect("login", s.place.name, "tried wrong passwords")
    return nil, "Wrong password"
  end
  s.confirmed = os.clock()
  return true
end

--- May this session do that at all?
function G:may(s, perm)
  local u = self:who(s)
  if not u or not self.accounts:can(u, perm) then return false end
  local cap = G.CAPS[s.place.cap]
  return s.place.cap == nil or s.place.cap == "full" or cap and cap[perm] == true or false
end

-- ------------------------------------------------------------- how much

-- How much of `want` is in one of `item`, going by the recipes? Making protected iron into hoppers, or
-- asking for iron blocks instead, must not be a way around. When in doubt this finds too much, not too little.
function G:content(item, want, depth, seen, budget)
  if item == want then return 1 end
  if depth <= 0 or seen[item] then return 0 end
  local memo = self.memo[want .. "|" .. depth] or {}
  self.memo[want .. "|" .. depth] = memo
  if memo[item] then return memo[item] end
  budget.n = budget.n - 1
  if budget.n <= 0 then budget.out = true return 0 end
  if budget.n % 25 == 0 then os.queueEvent("csn_yield") os.pullEvent("csn_yield") end
  local fluid = item:sub(1, 1) == "~"
  local list = self.core.recipes:make((item:gsub("^~", ""):gsub("#.*$", "")), fluid and "fluid" or "item")
  if not list then budget.out = true return 0 end
  seen[item] = true
  local best = 0
  for at, r in ipairs(list) do
    if at > 12 then break end
    local gives = 0
    for _, o in ipairs(r.o) do if (o.f and "~" .. o.f or o.i) == item and not o.c then gives = gives + o.n end end
    if gives > 0 then
      local n = 0
      for _, i in ipairs(r["in"]) do
        if not i.keep and i.n > 0 then
          local opts = i.f and { "~" .. i.f } or i.i and { i.i } or r.groups[i.g].items
          local most = 0
          for _, k in ipairs(opts) do if k == want then most = 1 end end
          if most == 0 then for x = 1, math.min(3, #opts) do most = math.max(most, self:content(opts[x], want, depth - 1, seen, budget)) end end
          n = n + i.n * most
        end
      end
      best = math.max(best, n / gives)
    end
  end
  seen[item] = nil
  if not budget.out then memo[item] = best end
  return best
end

function G:counter(user)
  local c = self.state.used[user:lower()]
  if not c or c.day ~= today() then
    for k, x in pairs(self.state.used) do if x.day ~= today() then self.state.used[k] = nil end end
    c = { day = today(), n = {}, keys = {} }
    self.state.used[user:lower()] = c
  end
  return c
end

--- May this person have these goods ({ [key] = n })? Returns what to count against each protected
--- thing, or nil, why, and "ask" when an administrator could allow it.
function G:weigh(u, goods, free)
  local guarded, counts = {}, {}
  if free or self.accounts:can(u, "restricted") then return counts end
  for k, r in pairs(self.cfg.rules) do if r.guard or r.daily then guarded[k] = r end end
  if next(guarded) then
    local rev = tostring((self.core.recipes.manifest or {}).rev)
    if self.memoOf ~= rev then self.memo, self.memoOf = {}, rev end
    local used, budget = self:counter(u.name).keys, { n = 1500 }
    for x, r in pairs(guarded) do
      local n = 0
      for k, amount in pairs(goods) do
        if k == x or k:gsub("#.*$", "") == x then n = n + amount
        elseif not r.loose then n = n + amount * self:content(k, x, 3, {}, budget) end
      end
      n = math.ceil(n - 1e-6)
      if n > 0 then
        if r.guard == "no" then return nil, U.pretty(x) .. " is protected" end
        if r.guard == "ask" then return nil, U.pretty(x) .. " needs approval", "ask" end
        if (used[x] or 0) + n > r.daily then return nil, "At most " .. U.count(r.daily) .. " " .. U.pretty(x) .. " a day (or made of it); " .. U.count(used[x] or 0) .. " had", "ask" end
        counts[x] = n
      end
    end
    -- Not being able to look it up must not be a way around either.
    if budget.out then return nil, "Cannot check what this is made of right now", "ask" end
  end
  if self.state.strict then return nil, "Extra restrictions are on: this needs approval", "ask" end
  return counts
end

local function sum(goods, fluid) local n = 0 for k, v in pairs(goods) do if (k:sub(1, 1) == "~") == fluid then n = n + v end end return n end
-- Count before anything moves; give back afterwards what did not. A crash can only count too much.
function G:charge(u, counts, more)
  local c = self:counter(u.name)
  for k, n in pairs(counts) do c.keys[k] = (c.keys[k] or 0) + n end
  for k, n in pairs(more) do c.n[k] = math.max(0, (c.n[k] or 0) + n) end
  return self:save()
end
function G:within(u, what, n)
  local most = self.accounts:limit(u, what)
  local had = self:counter(u.name).n[what] or 0
  if most and had + n > most then return nil, "Your daily limit is " .. U.count(most) .. "; " .. U.count(math.max(0, most - had)) .. " left" end
  return true
end

function G:request(s, act, key, n, why, to)
  local list = self.state.requests
  local mine = 0
  for i = #list, 1, -1 do if now() - list[i].at > 3 * DAY then table.remove(list, i) elseif list[i].user == s.user then mine = mine + 1 end end
  if mine >= 3 or #list >= 20 then return nil, why .. ". Too many requests are waiting already." end
  local r = { id = self.state.nextRequest, user = s.user, act = act, key = key, n = n, at = now(), why = why, to = to }
  self.state.nextRequest = r.id + 1
  list[#list + 1] = r
  if not self:save() then return nil, self.problem end
  self:alert(s.user .. " asks for " .. U.count(n) .. " " .. U.pretty(key))
  return nil, why .. ". Asked for it (#" .. r.id .. ")."
end

-- ------------------------------------------------------------- collection points

--- Was this collection point given to this person? all: also count the right to set up storage.
function G:mayCollect(u, name, all)
  local st, inv = self.cfg.stations[name], self.core.store.invs[name]
  if type(name) ~= "string" or not inv or inv.role ~= "station" then return false end
  if all and self.accounts:can(u, "storage") then return true end
  local who = u.name:lower()
  local till = st and st.guests and st.guests[who]
  return st ~= nil and (st.users and st.users[who] == true or till ~= nil and till > now()) or false
end
--- The collection points somebody may use for this: { name, ... }
function G:stations(u, key, all)
  local out, fluid = {}, key and key:sub(1, 1) == "~"
  for _, n in ipairs(U.sorted(self.core.store.invs)) do
    local inv = self.core.store.invs[n]
    if self:mayCollect(u, n, all) and (not key or fluid and inv.fluids or not fluid and inv.items) then out[#out + 1] = n end
  end
  return out
end
--- Where to bring it. wanted: a name, "" for the shared output, or nil for the usual place.
--- Returns nil for the shared output, or false and why not.
function G:place(u, key, wanted)
  if wanted == "" then return nil end
  if wanted == nil then return self:stations(u, key)[1] end
  if not self:mayCollect(u, wanted, true) then return false, "That is not your collection point" end
  return wanted
end
function G:nameOf(station) local st = self.cfg.stations[station] return st and st.label or station end

--- Take something out. s = nil for a request that was approved.
function G:send(s, u, key, n, approved, to)
  local jobs, store, fluid = self.core.jobs, self.core.store, key:sub(1, 1) == "~"
  if self:held() then return nil, "Lockdown: nothing is handed out" end
  local station, no = self:place(u, key, to)
  if station == false then return nil, no end
  n = math.min(n, jobs:free(key))
  if n <= 0 then return nil, "Nothing free to send" end
  local kind = fluid and "fluids" or "items"
  local once = not fluid and self.accounts:limit(u, "once")
  if not approved and once and n > once then return nil, "At most " .. U.count(once) .. " at once" end
  local ok, why, ask = true, nil, nil
  if not approved then ok, why = self:within(u, kind, n) end
  if not ok then return nil, why end
  local counts
  counts, why, ask = self:weigh(u, { [key] = n }, approved)
  if not counts then if ask and s then return self:request(s, "send", key, n, why, to) end return nil, why end
  if not self:charge(u, counts, { [kind] = n }) then return nil, self.problem end
  local sent, stopped = store:deliver(key, n, nil, station)
  if sent < n then
    local back = {}
    for k, v in pairs(counts) do back[k] = -math.floor(v * (n - sent) / n) end
    self:charge(u, back, { [kind] = sent - n })
  end
  if s and not self.accounts:can(u, "restricted") then
    -- Much in a short time is worth a word, even when it is allowed.
    local b = s.burst
    if not b or os.clock() - b.at > 300 then b = { at = os.clock(), n = 0 } s.burst = b end
    b.n = b.n + (fluid and sent / 1000 or sent)
    if b.n > self:setting("burst") then self:suspect("burst", s.user, "took out a lot within minutes") end
  end
  return true, "Sent " .. sent .. (station and " to " .. self:nameOf(station) or "") .. (stopped and ": " .. stopped or ""), sent
end

--- Called by the job engine before it reserves anything for a person: may this job have this?
function G:judge(job, extra)
  if not job.by or job.open then return true end
  local u = self.accounts:get(job.by)
  if not u or u.locked then return nil, job.by .. " has no account any more" end
  local total = sum(extra, false) + sum(extra, true) / 1000
  local ok, why = self:within(u, "spend", total)
  if not ok then return nil, "Using up: " .. why end
  local counts, reason, ask = self:weigh(u, extra)
  if not counts then return nil, reason, ask end
  if not self:charge(u, counts, { spend = total }) then return nil, self.problem end
  return true
end
--- Things a job may not even be planned with. Automatic jobs set up by somebody without the right to
--- protected things count as theirs.
function G:hidden(key, job)
  if not job or job.open or not job.by and not job.closed then return false end
  local r = self.cfg.rules[key] or self.cfg.rules[(key:gsub("#.*$", ""))]
  return r ~= nil and (r.guard == "no" or job.closed and r.guard == "ask")
end

function G:craft(s, u, key, n, collect, approved, to)
  local jobs = self.core.jobs
  local station, no
  if collect then station, no = self:place(u, key, to) if station == false then return nil, no end end
  if self:held() then return nil, "Lockdown: no new jobs" end
  local mine, all = 0, 0
  for _, j in ipairs(jobs.state.jobs) do if j.by then all = all + 1 if j.by == u.name then mine = mine + 1 end end end
  local most = self.accounts:limit(u, "jobs")
  if most and mine >= most then return nil, "You have " .. mine .. " jobs running already" end
  if all >= 40 then return nil, "Too many jobs are running" end
  local hold = station and not (self.cfg.stations[station] or {}).now or nil
  if hold then
    local waiting = 0
    for _, o in ipairs(jobs:orders()) do if o.by == u.name then waiting = waiting + 1 end end
    if waiting >= 12 then return nil, "Collect some of your " .. waiting .. " orders first" end
  end
  local ok, why, ask = true, nil, nil
  if not approved then ok, why = self:within(u, "crafts", n) end
  if not ok then return nil, "Crafting: " .. why end
  local more, counts = { crafts = n }, {}
  if collect then
    local kind = key:sub(1, 1) == "~" and "fluids" or "items"
    more[kind] = n
    if not approved then
      ok, why = self:within(u, kind, n)
      if not ok then return nil, why end
      -- What is taken straight out of the storage; what is made is weighed by its ingredients.
      counts, why, ask = self:weigh(u, { [key] = n })
      if not counts then if ask and s then return self:request(s, "fetch", key, n, why, to) end return nil, why end
      if jobs:free(key) <= 0 then counts = {} end
    end
  end
  local opts = { by = u.name, open = approved or self.accounts:can(u, "restricted") or nil, station = station, hold = hold }
  local job, err, p, mayAsk
  if collect then job, err, p, mayAsk = jobs:fetch(key, n, opts) else job, err, p, mayAsk = jobs:start(key, n, opts) end
  if not job then
    if mayAsk == "ask" and s then return self:request(s, collect and "fetch" or "craft", key, n, err, to) end
    return nil, err, p
  end
  self:charge(u, counts, more)
  if hold then job.paid = { day = today(), counts = counts } end -- given back when it is not wanted after all
  return true, job
end

-- ------------------------------------------------------------- lockdown

function G:held() return self.state.lockdown ~= nil end

-- ------------------------------------------------------------- the actions

local function person(g, u, name, need)
  local t = g.accounts:get(name)
  if not t then return nil, "No such account" end
  if t ~= u and Accounts.RANK[t.role] >= Accounts.RANK[u.role] and u.role ~= "owner" then return nil, "Only the owner can change that account" end
  if t == u and need then return nil, "Not to your own account" end
  return t
end
local function lastOwner(g, t) return t.role == "owner" and not t.locked and g.accounts:owners() <= 1 end
local function amount(n) return whole(n, 1, 1000000) end
local function thing(k) return type(k) == "string" and #k <= 200 and k:find("^~?[%w_.-]+:[%w_./-]+") ~= nil end
local function jobOf(g, id) for _, j in ipairs(g.core.jobs.state.jobs) do if j.id == id then return j end end end
local function ofJob(g, s, u, id)
  local j = jobOf(g, id)
  if not j then return nil, "That job is finished" end
  if j.by ~= u.name and not g:may(s, "cancel") then return nil, "That is not your job" end
  return j
end

-- perm: what is needed. air: also by radio. fresh: asks for the password again. calm: also during a
-- lockdown. what(...): what to write in the log (nil = do not log). fn returns ok, or nil and why not.
local A = {}
G.ACTIONS = A
local function pretty(k, n) return (n and n .. " " or "") .. tostring(k) end

A.send = { perm = "items", air = true, what = function(k, n) return pretty(k, n) end, moved = 3, fn = function(g, s, u, k, n, to)
  if not thing(k) or not amount(n) or to ~= nil and type(to) ~= "string" then return nil, "Bad request" end
  if k:sub(1, 1) == "~" and not g:may(s, "fluids") then return nil, "You may not take out fluids" end
  return g:send(s, u, k, n, nil, to)
end }
A.vault = { perm = "restricted", what = function(k, n) return pretty(k, n) .. " from restricted storage" end, moved = 3, fn = function(g, _, _, k, n)
  if not thing(k) or not amount(n) then return nil, "Bad request" end
  if g:held() then return nil, "Lockdown: nothing is handed out" end
  local sent, why = g.core.store:deliver(k, n, true)
  return true, "Sent " .. sent .. (why and ": " .. why or ""), sent
end }
A.craft = { perm = "craft", air = true, what = function(k, n) return pretty(k, n) end, fn = function(g, s, u, k, n)
  if not thing(k) or not amount(n) then return nil, "Bad request" end
  return g:craft(s, u, k, n)
end }
A.fetch = { perm = "craft", air = true, what = function(k, n) return pretty(k, n) end, fn = function(g, s, u, k, n, to)
  if not thing(k) or not amount(n) or to ~= nil and type(to) ~= "string" then return nil, "Bad request" end
  if not g:may(s, k:sub(1, 1) == "~" and "fluids" or "items") then return nil, "You may not take things out" end
  return g:craft(s, u, k, n, true, nil, to)
end }
A.collect = { perm = "view", air = true, what = function(id, to) return "#" .. tostring(id) .. " at " .. tostring(to) end, fn = function(g, s, u, id, to)
  local o = g.core.jobs:order(id)
  if not o then return nil, "That order is gone" end
  if o.by ~= u.name then return nil, "That is not your order" end
  if not g:may(s, o.key:sub(1, 1) == "~" and "fluids" or "items") then return nil, "You may not take things out" end
  if g:held() then return nil, "Lockdown: nothing is handed out" end
  if to == nil then to = g:mayCollect(u, o.station) and o.station or g:stations(u, o.key)[1] end
  if not to then return nil, "You have no collection point any more" end
  local at, why = g:place(u, o.key, to)
  if at == false then return nil, why end
  local job, err = g.core.jobs:bring(o, at)
  if not job then return nil, err end
  return true, g:nameOf(at or "the output chest")
end }
A["give back"] = { perm = "view", air = true, calm = true, what = function(id) return "#" .. tostring(id) end, fn = function(g, s, u, id)
  local o = g.core.jobs:order(id)
  if not o then return nil, "That order is gone" end
  if o.by ~= u.name and not g:may(s, "cancel") then return nil, "That is not your order" end
  local ok, why = g.core.jobs:giveBack(o)
  if not ok then return nil, why end
  local owner = g.accounts:get(o.by)
  if owner and o.paid and o.paid.day == today() then
    local back = {}
    for k, n in pairs(o.paid.counts) do back[k] = -n end
    g:charge(owner, back, { [o.key:sub(1, 1) == "~" and "fluids" or "items"] = -o.n })
  end
  return true
end }
A["empty collection point"] = { perm = "view", air = true, calm = true, what = tostring, fn = function(g, s, u, name)
  if not g:mayCollect(u, name, true) then return nil, "That is not your collection point" end
  local got, stuck = g.core.store:locked(function() return g.core.store:drain(name) end)
  if not got then return nil, "It cannot be reached" end
  local n = 0
  for _, x in pairs(got) do n = n + x end
  return true, n .. " put back in the storage" .. (stuck and "; the rest does not fit" or ""), n
end }
A["cancel job"] = { perm = "craft", air = true, calm = true, what = function(id) return "#" .. tostring(id) end, fn = function(g, s, u, id)
  local j, why = ofJob(g, s, u, id)
  if not j then return nil, why end
  g.core.jobs:cancel(j)
  return true
end }
A["resume job"] = { perm = "craft", air = true, what = function(id) return "#" .. tostring(id) end, fn = function(g, s, u, id)
  local j, why = ofJob(g, s, u, id)
  if not j then return nil, why end
  g.core.jobs:resume(j)
  return true
end }
A["reorder job"] = { perm = "craft", air = true, what = function(id, d) return "#" .. tostring(id) .. (d > 0 and " sooner" or " later") end, fn = function(g, s, u, id, d)
  local j, why = ofJob(g, s, u, id)
  if not j then return nil, why end
  -- Without the right to other people's jobs nobody gets in front of them.
  j.prio = math.max(0, math.min(g:may(s, "cancel") and 20 or 10, (j.prio or 10) + (d > 0 and 1 or -1)))
  g.core.jobs:save()
  return true
end }
A["keep in stock"] = { perm = "targets", air = true, what = function(k, f, v) return ("%s %s %s"):format(tostring(k), tostring(f), tostring(v)) end, fn = function(g, s, u, k, field, v)
  if not thing(k) or v ~= nil and not whole(v, 0, 1000000000) then return nil, "Bad request" end
  local cfg = g.cfg
  local r = cfg.rules[k] or {}
  if field == "min" then
    cfg.stock[k] = v
    -- Made for ever with protected things? Only if whoever sets it up may use those.
    r.closed = v and not g:may(s, "restricted") or nil
  elseif field == "max" or field == "prio" then r[field] = v
  else return nil, "Bad request" end
  cfg.rules[k] = next(r) and r or nil
  g.core.notes[k] = nil
  g.core.save()
  return true
end }
A["deposit chests"] = { perm = "deposit", air = true, what = function(on) return on and "open" or "closed" end, fn = function(g, _, _, on) g.cfg.shut = not on or nil g.core.save() return true end }
A.stop = { perm = "power", air = true, calm = true, what = function(on) return on and "emergency stop" or "resume all" end, fn = function(g, _, _, on)
  g.core.stop(on == true)
  return true
end }
A.restart = { perm = "power", what = function() return "the controller" end, fn = function(g) g.core.restart() return true end }

A.protect = { perm = "storage", fresh = true, what = function(k, f, v) return ("%s %s %s"):format(tostring(k), tostring(f), tostring(v)) end, fn = function(g, s, u, k, field, v)
  if not thing(k) then return nil, "Bad request" end
  if not g:may(s, "restricted") then return nil, "You may not change protected things" end
  if field == "guard" then if v ~= nil and v ~= "ask" and v ~= "no" then return nil, "Bad request" end
  elseif field == "loose" then if v ~= nil and v ~= true then return nil, "Bad request" end
  elseif field == "daily" or field == "floor" then if v ~= nil and not whole(v, 1, 1000000000) then return nil, "Bad request" end
  else return nil, "Bad request" end
  local r = g.cfg.rules[k] or {}
  r[field] = v
  g.cfg.rules[k] = next(r) and r or nil
  g.core.save()
  return true
end }
A["storage block"] = { perm = "storage", what = function(n, f, v) return ("%s %s %s"):format(tostring(n), tostring(f), tostring(v)) end, fn = function(g, s, u, name, field, v)
  local store = g.core.store
  if type(name) ~= "string" or not store.invs[name] then return nil, "No such block" end
  if field == "role" then
    local ok = false
    for _, r in ipairs(store.ROLES) do ok = ok or r == v end
    if not ok or store.claimed[name] then return nil, "Bad request" end
    if v ~= "auto" and v ~= "ignore" and g.core.nets:far(name) then return nil, "Only blocks on the storage cable can be that" end
    store:setRole(name, v)
    if v ~= "station" then g.cfg.stations[name] = nil g.core.save() end
  elseif field == "prio" and whole(v, -1000, 1000) then store:setPriority(name, v)
  elseif field == "size" and (v == nil or whole(v, 1, 1000000000)) then g.cfg.caps[name] = v g.core.save()
  elseif field == "restricted" and (v == nil or v == true) then
    if not g:may(s, "restricted") then return nil, "You may not change restricted storage" end
    store:restrict(name, v)
  else return nil, "Bad request" end
  return true
end }
A["collection point"] = { perm = "storage", fresh = true, what = function(n, f, a, b) return ("%s %s %s %s"):format(tostring(n), tostring(f), tostring(a), tostring(b or "")) end, fn = function(g, s, u, name, field, a, b)
  local inv = type(name) == "string" and g.core.store.invs[name]
  if not inv or inv.role ~= "station" then return nil, "That is not a collection point" end
  local st = g.cfg.stations[name] or {}
  if field == "label" then
    if a ~= nil and (type(a) ~= "string" or not a:match("^[%w _.-]+$") or #a > 24) then return nil, "A name has up to 24 letters and digits" end
    st.label = a
  elseif field == "now" then st.now = a == true or nil
  elseif field == "user" or field == "guest" then
    local t = g.accounts:get(a)
    if not t then return nil, "No such account" end
    local who = t.name:lower()
    st.users, st.guests = st.users or {}, st.guests or {}
    if field == "user" then st.users[who] = b == true or nil
    elseif b == nil then st.guests[who] = nil
    elseif whole(b, 1, 720) then st.guests[who] = now() + b * 3600000
    else return nil, "1 to 720 hours" end
  else return nil, "Bad request" end
  g.cfg.stations[name] = st
  g.core.save()
  return true
end }
A["cable use"] = { perm = "pair", fresh = true, what = function(side, use) return tostring(side) .. " " .. tostring(use) end, fn = function(g, s, _, side, use)
  if not g:may(s, "storage") then return nil, "You may not set up storage" end
  return g.core.setNet(side, use)
end }
A["link cables"] = { perm = "storage", fresh = true, what = function(a, b) return tostring(a) .. " and " .. tostring(b) end, fn = function(g, _, _, a, b) return g.core.link(a, b) end }
A["remove link"] = { perm = "storage", fresh = true, what = tostring, fn = function(g, _, _, a) return g.core.unlink(a) end }
A["scan interval"] = { perm = "storage", what = tostring, fn = function(g, _, _, v) if not whole(v, 1, 600) then return nil, "Bad request" end g.cfg.scan = v g.core.save() return true end }
A["monitor size"] = { perm = "storage", what = tostring, fn = function(g, _, _, v) if type(v) ~= "number" or v % 0.5 ~= 0 or v < 0.5 or v > 5 then return nil, "Bad request" end g.cfg.scale = v g.core.save() return true end }
A["recipe pack"] = { perm = "update", fresh = true, what = tostring, fn = function(g, _, _, name)
  if type(name) ~= "string" or not name:match("^[%w_-]+$") then return nil, "Bad request" end
  if #g.core.jobs.state.jobs > 0 then return nil, "Finish or cancel all jobs first" end
  settings.set("csn.pack", name) settings.save()
  g.core.restart()
  return true
end }

A["set up machine"] = { perm = "machines", what = function(old, new, by) return (old or "new") .. (by and " run by " .. by or "") end, fn = function(g, _, _, old, new, by)
  local c = U.tidyCfg(new)
  if not c then return nil, "These settings make no sense" end
  return g.core.saveMachine(old, c, by)
end }
A["accept machine settings"] = { perm = "machines", what = tostring, fn = function(g, _, _, name) return g.core.accept(name) end }
A["remove machine"] = { perm = "machines", what = tostring, fn = function(g, _, _, name) return g.core.forget(name) end }

A["enroll device"] = { perm = "pair", fresh = true, what = function(kind, block, rights, net) return kind .. " " .. (block or "") .. " " .. (rights or "") .. (net and " on cable " .. net or "") end, fn = function(g, s, u, kind, block, rights, net)
  if kind == "pocket" or kind == "terminal" then if rights ~= "look" and rights ~= "use" and rights ~= "full" then return nil, "Bad request" end else rights = nil end
  local id, why = g.core.links:enroll(kind, block, rights, net)
  return id and true, id or why
end }
A["change device"] = { perm = "pair", fresh = true, what = function(id, f, v) return ("%s %s %s"):format(tostring(id), tostring(f), tostring(v)) end, fn = function(g, s, u, id, field, v)
  local links = g.core.links
  local d = links.devices[id]
  if not d then return nil, "No such device" end
  if field == "rights" and (v == "look" or v == "use" or v == "full") and d.rights then return links:change(id, "rights", v)
  elseif field == "unlock" then return links:change(id, "locked", nil)
  elseif field == "moved" and d.moved then
    if not links:present(d.moved, d.net) or links.byBlock[d.moved] then return nil, "That block is not free" end
    return g.core.moveDevice(id, d.moved)
  elseif field == "key" then return links:renew(id)
  elseif field == "shell" then
    if u.role ~= "owner" then return nil, "Only the owner can do that" end
    if links:send(id, { t = "shell" }) then return true end return nil, "It does not answer"
  elseif field == "update" then if links:send(id, { t = "update", version = U.VERSION }) then return true end return nil, "It does not answer" end
  return nil, "Bad request"
end }
-- Taking rights away is always possible, also by radio: that is what a lost device calls for.
A["lock device"] = { perm = "pair", air = true, calm = true, what = tostring, fn = function(g, _, _, id) return g.core.links:change(id, "locked", true) end }
A["remove device"] = { perm = "pair", air = true, calm = true, what = tostring, fn = function(g, _, u, id)
  local d = g.core.links.devices[id]
  if d and d.block and g.core.busy(d.block) then return nil, "It is busy with job #" .. g.core.busy(d.block) .. ". Lock it instead." end
  return g.core.links:remove(id, u.name)
end }

A["add account"] = { perm = "accounts", fresh = true, what = function(name, _, role) return tostring(name) .. " as " .. tostring(role) end, fn = function(g, s, u, name, pw, role)
  if not Accounts.RANK[role] or Accounts.RANK[role] >= Accounts.RANK[u.role] and u.role ~= "owner" then return nil, "Only the owner can do that" end
  local t, why = g.accounts:create(name, pw, role, true)
  if t and role == "custom" then t.perms = { view = true } g.accounts:save() end
  return t and true, why
end }
A["change account"] = { perm = "accounts", fresh = true, what = function(name, f, k, v) return ("%s %s %s %s"):format(tostring(name), tostring(f), tostring(k), tostring(v)) end, fn = function(g, s, u, name, field, k, v)
  local t, why = person(g, u, name, true)
  if not t then return nil, why end
  if field == "role" then
    if not Accounts.RANK[k] or Accounts.RANK[k] >= Accounts.RANK[u.role] and u.role ~= "owner" then return nil, "Only the owner can do that" end
    if lastOwner(g, t) then return nil, "There must be an owner" end
    t.role, t.perms = k, k == "custom" and (t.role == "custom" and t.perms or U.copy(Accounts.GIVES[t.role]) or { view = true }) or nil
  elseif field == "perm" then
    if t.role ~= "custom" then return nil, "Give them the role 'custom' first" end
    local known = false
    for _, p in ipairs(Accounts.PERMS) do known = known or p[1] == k end
    -- Nobody hands out what they do not have.
    if not known or v and not g:may(s, k) then return nil, "You cannot give that" end
    t.perms[k] = v and true or nil
  elseif field == "limit" then
    if not Accounts.LIMITS.member[k] or not (v == nil or v == false or whole(v, 0, 1000000000)) then return nil, "Bad request" end
    t.limits = t.limits or {}
    t.limits[k] = v
  elseif field == "unlock" then t.locked = nil g.state.throttle["a:" .. t.name:lower()] = nil g:save()
  else return nil, "Bad request" end
  return g.accounts:save()
end }
A["reset password"] = { perm = "accounts", fresh = true, what = function(name) return tostring(name) end, fn = function(g, s, u, name)
  local t, why = person(g, u, name, true)
  if not t then return nil, why end
  local pw = Accounts.temporary()
  local ok, err = g.accounts:setPassword(t, pw, true)
  if not ok then return nil, err end
  g:endAll(t.name)
  return true, pw
end }
A["lock account"] = { perm = "accounts", air = true, calm = true, what = tostring, fn = function(g, s, u, name)
  local t, why = person(g, u, name, true)
  if not t then return nil, why end
  if lastOwner(g, t) then return nil, "There must be an owner" end
  t.locked = true
  g:endAll(t.name)
  return g.accounts:save()
end }
A["delete account"] = { perm = "accounts", fresh = true, what = tostring, fn = function(g, s, u, name)
  local t, why = person(g, u, name, true)
  if not t then return nil, why end
  if lastOwner(g, t) then return nil, "There must be an owner" end
  g:endAll(t.name)
  -- Somebody else could get the same name later.
  for _, o in ipairs(U.copy(g.core.jobs:orders())) do if o.by == t.name then g.core.jobs:giveBack(o) end end
  for _, st in pairs(g.cfg.stations) do for _, l in ipairs({ st.users or {}, st.guests or {} }) do l[t.name:lower()] = nil end end
  g.core.save()
  return g.accounts:remove(t)
end }
A["end sessions"] = { perm = "accounts", air = true, calm = true, what = function(id) return id and "#" .. tostring(id) or "all others" end, fn = function(g, s, u, id)
  -- Nobody can keep somebody above them out by logging them out again and again.
  local function above(x) local t = g.accounts:get(x.user) return t and t ~= u and u.role ~= "owner" and Accounts.RANK[t.role] >= Accounts.RANK[u.role] end
  if not id then for _, x in pairs(U.copy(g.sessions)) do local real = g.sessions[x.id] if real ~= s and not above(real) then g:leave(real, "ended by " .. u.name) end end return true end
  local x = g.sessions[id]
  if not x then return nil, "It is over already" end
  if above(x) then return nil, "Only the owner can do that" end
  g:leave(x, "ended by " .. u.name)
  return true
end }
A["change own password"] = { any = true, air = true, calm = true, must = true, what = function() return "" end, fn = function(g, s, u, old, new)
  local ok, why = g:confirm(s, old)
  if not ok then return nil, why end
  if old == new then return nil, "That is the old one" end
  ok, why = g.accounts:setPassword(u, new)
  if ok then g:endAll(u.name, s) end
  return ok, why
end }
A["new recovery code"] = { own = true, perm = "accounts", fresh = true, what = function() return "" end, fn = function(g, s, u)
  if u.role ~= "owner" then return nil, "Only the owner can do that" end
  local code, why = g.accounts:newRecovery()
  return code and true, code or why
end }

A["security setting"] = { perm = "accounts", fresh = true, what = function(k, v) return tostring(k) .. " " .. tostring(v) end, fn = function(g, s, u, k, v)
  local rule = G.SETTINGS[k]
  if not rule or not whole(v, rule[2], rule[3]) then return nil, "Bad request" end
  g.cfg.security[k] = v
  g.core.save()
  return true
end }
A["extra restrictions"] = { perm = "accounts", calm = true, what = function(on) return on and "on" or "off" end, fresh = true, fn = function(g, _, _, on) g.state.strict = on and true or nil return g:save(), g.problem end }
A["start lockdown"] = { perm = "lockdown", air = true, calm = true, what = function() return "" end, fn = function(g, _, u)
  g.state.lockdown = g.state.lockdown or { by = u.name, at = now() }
  g.core.links:stopEnrolling()
  g:alert("LOCKDOWN by " .. u.name)
  return g:save(), g.problem
end }
A["lift lockdown"] = { perm = "accounts", fresh = true, calm = true, what = function() return "" end, fn = function(g, _, u)
  g.state.lockdown = nil
  if not g:save() then return nil, g.problem end
  g.core.jobs:event("info", "The lockdown was lifted by " .. u.name)
  return true
end }
A.approve = { perm = "restricted", air = true, what = function(id) return "#" .. tostring(id) end, moved = 3, fn = function(g, s, u, id)
  for i, r in ipairs(g.state.requests) do
    if r.id == id then
      if r.user == u.name then return nil, "Somebody else has to approve that" end
      local t = g.accounts:get(r.user)
      if not t or t.locked then return nil, r.user .. " has no account any more" end
      if g:held() then return nil, "Lockdown: nothing is handed out" end
      -- Off the list first: a crash must not make it happen twice.
      table.remove(g.state.requests, i)
      if not g:save() then return nil, g.problem end
      local ok, res, n
      if r.act == "send" then ok, res, n = g:send(nil, t, r.key, r.n, true, r.to)
      else ok, res = g:craft(nil, t, r.key, r.n, r.act == "fetch", true, r.to) end
      if not ok then return nil, tostring(res) end
      g.core.jobs:event("info", u.name .. " approved " .. U.count(r.n) .. " " .. U.pretty(r.key) .. " for " .. r.user)
      return true, "Done", n
    end
  end
  return nil, "That request is gone"
end }
A.reject = { perm = "restricted", air = true, calm = true, what = function(id) return "#" .. tostring(id) end, fn = function(g, _, _, id)
  for i, r in ipairs(g.state.requests) do if r.id == id then table.remove(g.state.requests, i) return g:save(), g.problem end end
  return nil, "That request is gone"
end }
A["export log"] = { perm = "records", calm = true, what = function() return "" end, fn = function(g) local n, err = g.audit:export("/csn-security-log.txt") return n and true, n and n .. " lines are in csn-security-log.txt" or err end }
A["check log"] = { perm = "records", calm = true, what = function() return "" end, fn = function(g) local ok, x = g.audit:check() return true, ok and "Whole. Last hash: " .. x or "NOT WHOLE: " .. x end }
A["install update"] = { perm = "update", fresh = true, what = function(v) return tostring(v) end, fn = function(g, _, _, version)
  local ok, err = require("csn.update").install("controller", version)
  if not ok then return nil, err end
  g.core.restart()
  return true
end }
A["update devices"] = { perm = "update", fresh = true, what = function() return U.VERSION end, fn = function(g)
  local n = 0
  for id, d in pairs(g.core.links.devices) do if g.core.links:send(id, { t = "update", version = U.VERSION }) then n = n + 1 end end
  return true, n .. " devices were told. Each checks the signature itself."
end }
A["open shell"] = { own = true, perm = "update", fresh = true, calm = true, what = function() return "" end, fn = function(g, s, u)
  -- In the shell every file can be changed, also the accounts.
  if u.role ~= "owner" then return nil, "Only the owner can do that" end
  _G.csnExit = true os.queueEvent("csn_exit")
  return true
end }

--- Do something. Returns true and what it gives, or nil and why not. "confirm" = ask for the password
--- again (G:confirm) and repeat.
function G:act(s, name, ...)
  local a = A[name]
  local u = self:who(s)
  if not a then return nil, "Unknown action" end
  if not u then return nil, "Log in first" end
  local args = table.pack(...)
  local function refuse(why, serious)
    local ok, what = pcall(a.what, table.unpack(args, 1, args.n))
    self:log(s, name, ok and what or nil, false, why)
    if serious and self:suspect("denied", s.user .. " on " .. s.place.name, "tries what they may not do") then self:leave(s, "too many refused requests") end
    return nil, why
  end
  local t = os.clock()
  while s.times[1] and t - s.times[1] > 5 do table.remove(s.times, 1) end
  if #s.times >= 40 then return refuse("Too fast") end
  s.times[#s.times + 1] = t
  if u.must and not a.must then return nil, "Set a password of your own first" end
  if not a.any and not self:may(s, a.perm) then return refuse("Not allowed", true) end
  if outside(s.place) and not a.air then return refuse("Only at a screen on the private cable", true) end
  if a.own and s.place.kind ~= "own" then return refuse("Only at the controller itself", true) end
  if self:held() and not a.calm and not (not outside(s.place) and self:may(s, "accounts") and a.perm ~= "pair") then return refuse("Lockdown") end
  if a.fresh and t - s.confirmed > 300 then return nil, "confirm" end
  s.used = t
  local r = table.pack(pcall(a.fn, self, s, u, table.unpack(args, 1, args.n)))
  if not r[1] then
    if tostring(r[2]) == "Terminated" then error(r[2], 0) end
    return refuse("error: " .. tostring(r[2]))
  end
  if not r[2] then
    if r[3] == nil then r[3] = "That did not work" end
    refuse(type(r[3]) == "string" and r[3] or "refused")
    return nil, table.unpack(r, 3, math.max(3, r.n))
  end
  local ok, what = pcall(a.what, table.unpack(args, 1, args.n))
  self:log(s, name, ok and what or nil, true, nil, a.moved and r[a.moved + 1] or nil)
  return table.unpack(r, 2, r.n)
end

--- The very first account. Only on the controller's own screen, and only while there is none.
function G:register(place, name, pw)
  if place.kind ~= "own" then return nil, "Only at the controller itself" end
  if not self.accounts:empty() then return nil, "There is an owner already" end
  local u, why = self.accounts:create(name, pw, "owner")
  if not u then return nil, why end
  local code, err = self.accounts:newRecovery()
  if not code then self.accounts:remove(u) return nil, err end
  self:log({ user = name, place = place }, "register owner", nil, true)
  return self:enter(u, place), code
end
--- The owner forgot the password. Everybody else is logged out, and the code works only once.
function G:recover(place, typed, name, pw)
  if place.kind ~= "own" then return nil, "Only at the controller itself" end
  local key, who = "d:recovery", { user = name, place = place }
  local wait = self:wait(key)
  if wait > 0 then return nil, "Too many tries. Wait " .. wait .. " s." end
  local u = self.accounts:get(name)
  if not self.accounts:isRecovery(typed) or not u or u.role ~= "owner" then
    self:wrong(key)
    self:log(who, "recover owner", nil, false, "wrong code or name")
    self:suspect("login", place.name, "tried wrong recovery codes")
    return nil, "Wrong code, or not the owner's name"
  end
  local locked = u.locked
  u.locked = nil
  local ok, why = self.accounts:setPassword(u, pw)
  if not ok then u.locked = locked return nil, why end
  local code, err = self.accounts:newRecovery()
  if not code then return nil, err end
  self:endAll()
  self:log(who, "recover owner", nil, true)
  self:alert("The owner's password was reset with the recovery code")
  return self:enter(u, place), code
end

function G:problems()
  local out = {}
  local l = self.state.lockdown
  if l then out[#out + 1] = "LOCKDOWN by " .. l.by .. (l.why and ": " .. l.why or "") .. ". Nothing is handed out or started." end
  if self.accounts:empty() then out[#out + 1] = "Nobody owns this controller yet: register at its own screen" end
  if self.accounts.damaged then out[#out + 1] = "The accounts file is damaged: nobody can log in" end
  if self.core.links and self.core.links.damaged then out[#out + 1] = "The device list was damaged: devices must be enrolled again" end
  for _, p in ipairs({ self.problem or false, self.audit.problem or false, self.core.links and self.core.links.problem or false }) do if p then out[#out + 1] = p end end
  if self.state.strict then out[#out + 1] = "Extra restrictions are on" end
  return out
end

return G
