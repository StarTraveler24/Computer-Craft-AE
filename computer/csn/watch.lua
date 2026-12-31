-- What looked wrong, kept until somebody has dealt with it. Three classes:
--   confirmed   somebody who had logged in, or an enrolled device, did what they may not do
--   suspicious  could be an attack or a mistake; anybody may be behind it
--   ordinary    has harmless reasons nearly always, such as an unloaded chunk
-- An administrator can choose what CSN does by itself about each kind. What anybody can cause by
-- sending messages can never lock an account or the whole system: that would be the attack.
local U = require("csn.util")
local W = {}
W.__index = W
local PATH = "/csn/state/incidents"
local MOST, WINDOW, GRACE = 120, 300, 120

W.LEVELS = { "info", "low", "medium", "high" }
W.CLASSES = { confirmed = "confirmed violation", suspicious = "suspicious", ordinary = "ordinary event" }
-- by: what stands behind it, which decides what may be done about it.
W.KINDS = {
  login = { "Wrong passwords", 3, "suspicious", "screen" },
  forged = { "Forged or repeated messages", 3, "suspicious", "traffic" },
  flood = { "Too much traffic", 3, "suspicious", "traffic" },
  register = { "Unknown computers calling", 2, "suspicious", "traffic" },
  denied = { "Trying what is not allowed", 4, "confirmed", "account" },
  requests = { "A trusted device floods CSN", 4, "confirmed", "device" },
  moved = { "A trusted device is elsewhere", 3, "suspicious", "device" },
  changed = { "Machine settings changed at a computer", 3, "suspicious", "device" },
  burst = { "Large withdrawals", 3, "suspicious", "account" },
  goods = { "Goods left the storage without CSN", 2, "suspicious", "own" },
  computer = { "A computer nobody let in", 3, "suspicious", "own" },
  cables = { "Cables are connected", 4, "suspicious", "own" },
  files = { "A settings file was changed outside CSN", 4, "suspicious", "own" },
  gone = { "Blocks went away", 1, "ordinary", "own" },
}
W.DO = { log = "only note it", warn = "warn", pause = "pause the account", lock = "lock the device", strict = "everything needs approval", lockdown = "lockdown" }
W.MAY = { traffic = { "log", "warn" }, screen = { "log", "warn", "lock" }, account = { "log", "warn", "pause", "lockdown" }, device = { "log", "warn", "lock", "lockdown" }, own = { "log", "warn", "strict", "lockdown" } }

local function now() return os.epoch("utc") end

function W.new(core)
  local self = setmetatable({ core = core, lost = {}, known = {}, seen = {}, away = {}, saved = 0 }, W)
  local s = U.load(PATH) or {}
  self.state = { last = tonumber(s.last) or 0, list = type(s.list) == "table" and s.list or {}, sealed = type(s.sealed) == "table" and s.sealed or {} }
  self.list = self.state.list
  return self
end
function W:save(soon)
  if not soon and (not self.dirty or os.clock() - self.saved < 10) then return end
  if fs.getFreeSpace("/") < 100000 then self.problem = "Little disk space left: incidents are not saved" return end
  self.saved = os.clock()
  local ok, err = U.save(PATH, self.state)
  self.problem = not ok and "Incidents cannot be saved: " .. tostring(err) or nil
  if ok then self.dirty = nil end
end

function W:reaction(kind)
  local k, want = W.KINDS[kind], (self.core.store.cfg.security.react or {})[kind]
  for _, a in ipairs(W.MAY[k[4]]) do if a == want then return a end end
  return k[2] == 1 and "log" or "warn"
end
function W:open() local n = {} for _, e in ipairs(self.list) do if not e.done then n[e.level] = (n[e.level] or 0) + 1 end end return n end
function W:get(id) for _, e in ipairs(self.list) do if e.id == id then return e end end end

-- Room for a new one: first what is dealt with, then the least important, the oldest first. An
-- attacker who causes many small ones cannot push out a serious one.
function W:trim()
  while #self.list >= MOST do
    local worst, at
    for i, e in ipairs(self.list) do
      local v = (e.done and 0 or 10) + e.level
      if not worst or v < worst then worst, at = v, i end
    end
    table.remove(self.list, at)
  end
end

--- Something happened. who: the thing or person it is about. o: { user =, device =, level =, n = }
--- Returns the incident, and true when it is new.
function W:report(kind, who, text, o)
  local k = W.KINDS[kind]
  o = o or {}
  local e
  for _, x in ipairs(self.list) do if x.kind == kind and x.who == who and not x.done then e = x end end
  local new = not e
  if new then
    self:trim()
    self.state.last = self.state.last + 1
    e = { id = self.state.last, kind = kind, who = who, at = now(), n = 0, level = o.level or k[2] }
    self.list[#self.list + 1] = e
  end
  e.last, e.text, e.n, e.user, e.device = now(), text:sub(1, 200), e.n + (o.n or 1), o.user or e.user, o.device or e.device
  local worse = (o.level or 0) > e.level
  if worse then e.level = o.level end
  self.dirty = true
  local act = self:reaction(kind)
  if (new or worse) and act ~= "log" then self.core.guard:alert(who .. " " .. text) end
  self:answer(e, act)
  if new and e.level >= 3 then self:save(true) end
  return e, new
end

-- What an administrator chose for this kind.
function W:answer(e, act)
  if act == "log" or act == "warn" or e.did and now() - e.did < 600000 then return end
  local guard, done = self.core.guard, nil
  local why = W.KINDS[e.kind][1] .. ": " .. e.who
  if act == "pause" and e.user then done = guard:pause(e.user, why)
  elseif act == "lock" and e.device and self.core.links then done = self.core.links.devices[e.device] ~= nil and self.core.links:change(e.device, "locked", true)
  elseif act == "strict" and not guard.state.strict then guard.state.strict = true done = guard:save()
  elseif act == "lockdown" and not guard:held() then done = guard:autoLock(why) end
  if done then
    e.did, e.what = now(), W.DO[act]
    guard:log(nil, "automatic: " .. W.DO[act], why, true)
    guard:alert("CSN did by itself: " .. W.DO[act] .. " (" .. why .. ")")
    self.dirty = true
  end
end

function W:close(e, by) e.done, e.by, self.dirty = now(), by, true self:save(true) end
--- It is over without anybody doing anything.
function W:over(kind, who) for _, e in ipairs(self.list) do if e.kind == kind and e.who == who and not e.done then self:close(e, "over") end end end

--- The newest and worst first. only: "open", "high" or nil; q: text to look for.
function W:find(only, q)
  local out = {}
  for _, e in ipairs(self.list) do
    if (only ~= "open" or not e.done) and (only ~= "high" or e.level == 4) and (not q or q == "" or W.show(e):lower():find(q, 1, true)) then out[#out + 1] = e end
  end
  table.sort(out, function(a, b)
    if (a.done == nil) ~= (b.done == nil) then return a.done == nil end
    if not a.done and a.level ~= b.level then return a.level > b.level end
    return a.last > b.last
  end)
  return out
end
function W.show(e) return W.LEVELS[e.level] .. " #" .. e.id .. " " .. W.KINDS[e.kind][1] .. ": " .. e.who .. " " .. e.text .. (e.user and " " .. e.user or "") end

-- ------------------------------------------------------------- looking around

--- store.lua saw a chest change that CSN had not touched. n > 0: so much is gone; n < 0: came in.
function W:goods(block, key, n)
  local l = self.lost[key]
  if not l or os.clock() - l.at > WINDOW then
    local many = 0
    for k, x in pairs(self.lost) do if os.clock() - x.at > WINDOW then self.lost[k] = nil else many = many + 1 end end
    if many > 300 then return end
    l = { at = os.clock(), n = 0 }
    self.lost[key] = l
  end
  l.n, l.block = l.n + n, n > 0 and block or l.block
  l.new = true
end
-- Counted over a few minutes: moving things from one chest to another is no loss.
function W:weigh()
  local rules, wide, guard = self.core.store.cfg.rules, self.core.store.cfg.wide or {}, self.core.guard
  for key, l in pairs(self.lost) do
    if l.new and os.clock() - l.at > 10 then
      l.new = nil
      local r = rules[key] or rules[(key:gsub("#.*$", ""))]
      local dear = r and (r.guard or r.daily or r.weekly) ~= nil
      for k in pairs(wide) do dear = dear or guard:hits(key, k) and true or false end
      local n = key:sub(1, 1) == "~" and l.n / 1000 or l.n
      if n - (l.told or 0) >= (dear and 1 or guard:setting("loss")) then
        self:report("goods", U.pretty(key), "left " .. l.block .. " or others without CSN: " .. U.count(l.n - (l.told or 0)) .. ". By hand, by a hopper, or by another computer", { n = math.ceil(n - (l.told or 0)), level = dear and 3 or nil })
        l.told = n
      end
    end
  end
end

--- Every so often: who is on the private cables, and what is missing.
function W:look()
  local nets, links, store = self.core.nets, self.core.links, self.core.store
  local here, t = {}, os.clock()
  for _, n in ipairs(nets.list) do
    if (n.use == "main" or n.use == "work") and not n.gone then
      for _, b in ipairs(n.modem.getNamesRemote()) do
        here[b] = true
        if self.known[b] == nil then self.known[b] = (n.modem.hasTypeRemote(b, "computer") or n.modem.hasTypeRemote(b, "turtle")) and "computer" or "block" end
        if self.known[b] == "computer" then
          -- A moment is left for whoever is just setting one up.
          if links.byBlock[b] then self.seen[b] = nil self:over("computer", b)
          elseif not self.seen[b] then self.seen[b] = t
          elseif self.seen[b] ~= true and t - self.seen[b] > GRACE then self.seen[b] = true self:report("computer", b, "is on the " .. (n.use == "main" and "storage" or "work") .. " cable and can reach what is on it") end
        end
      end
    end
  end
  for b in pairs(self.known) do
    if not here[b] then
      if self.known[b] == "computer" and self.seen[b] then self:over("computer", b) self.seen[b] = nil end
      self.known[b] = nil
    end
  end
  -- What belongs to CSN and is gone. One entry for all of it: a chunk takes many with it.
  local gone, names = 0, {}
  for name, inv in pairs(store.invs) do
    if inv.online == false and not here[name] and (inv.role == "storage" or inv.role == "machine") then
      self.away[name] = self.away[name] or t
      if t - self.away[name] > 30 then gone = gone + 1 if #names < 3 then names[#names + 1] = name end end
    else self.away[name] = nil end
  end
  if gone > 0 and gone ~= self.gone then
    table.sort(names)
    self:report("gone", "the cable", "misses " .. gone .. " blocks: " .. table.concat(names, ", ") .. (gone > 3 and " and more" or "") .. ". Unloaded, broken, or cut off")
  elseif gone == 0 then self:over("gone", "the cable") end
  self.gone = gone
  local joined = false
  for k in pairs(nets:joined(links.heard) or {}) do
    joined = true
    if not self.joined then self:report("cables", "Two cables", "are connected somewhere, so that whoever is on one reaches the other") end
  end
  if self.joined and not joined then self:over("cables", "Two cables") end
  self.joined = joined
end

--- At the start: files that are not as CSN left them. Not a protection against somebody who knows
--- what they do, since everything needed to fix the seal is on this computer.
function W:files()
  for path, sealed in pairs(U.seals) do
    local name = path:match("[^/]+$")
    if sealed == false or sealed == "none" and self.state.sealed[path] then self:report("files", name, "is not as CSN left it: edited by hand, or used by an older version") end
    if sealed == true and not self.state.sealed[path] then self.state.sealed[path], self.dirty = true, true end
  end
end

function W:run()
  local round = 0
  while true do
    sleep(5)
    round = round + 1
    self:weigh()
    if round % 3 == 0 and self.core.store.scans > 1 then self:look() end
    for p in pairs(U.sealed) do if not self.state.sealed[p] then self.state.sealed[p], self.dirty = true, true end end
    self:save()
  end
end

return W
