-- Who may do what. Passwords are never kept: only a slow hash of each (PBKDF2-HMAC-SHA-256) with a
-- salt of its own. There is no default password and no way in without one of these accounts.
local U = require("csn.util")
local C = require("csn.crypt")
local A = {}
A.__index = A
local PATH = "/csn/state/accounts"
-- About a second on a server. Someone who copies this file still has to pay it for every guess.
A.ROUNDS = 10000

A.ROLES = { "viewer", "member", "operator", "admin", "owner", "custom" }
A.RANK = { custom = 1, viewer = 1, member = 1, operator = 2, admin = 3, owner = 4 }
A.PERMS = {
  { "view", "see everything" }, { "deposit", "open and close the deposit chests" }, { "items", "take items out" }, { "fluids", "take fluids out" },
  { "craft", "start jobs, stop their own" }, { "cancel", "stop and reorder jobs of others" }, { "targets", "set what is kept in stock" },
  { "power", "emergency stop, restart" }, { "machines", "set up machines" }, { "storage", "set up storage" }, { "restricted", "use protected items, approve requests" },
  { "pair", "enroll and remove devices" }, { "accounts", "manage people, security settings" }, { "update", "install updates and recipe packs" },
  { "records", "read the security log" }, { "lockdown", "start a lockdown" },
}
local function set(...) local t = {} for _, k in ipairs({ ... }) do t[k] = true end return t end
A.GIVES = {
  viewer = set("view"),
  member = set("view", "deposit", "items", "fluids", "craft"),
  operator = set("view", "deposit", "items", "fluids", "craft", "cancel", "targets", "power", "lockdown"),
  admin = set("view", "deposit", "items", "fluids", "craft", "cancel", "targets", "power", "lockdown", "machines", "storage", "restricted", "pair", "accounts", "update", "records"),
}
-- What one person may take in a day unless told otherwise. nil = no limit.
A.LIMITS = { member = { items = 4096, fluids = 64000, once = 1024, crafts = 2048, spend = 8192, jobs = 3 },
  custom = { items = 1024, fluids = 16000, once = 256, crafts = 512, spend = 2048, jobs = 2 } }

-- Every limit there is: a day; "7" = a week; once = in one go, job = used up by one job, jobs = at once.
A.LIMIT = { items = true, fluids = true, crafts = true, spend = true, items7 = true, fluids7 = true, crafts7 = true, spend7 = true, once = true, job = true, jobs = true }
-- What a department can give its people. Managing people, devices and storage stays with roles.
A.GRANT = { view = true, deposit = true, items = true, fluids = true, craft = true, cancel = true, targets = true, power = true, machines = true, records = true, lockdown = true }

function A.new()
  local self = setmetatable({}, A)
  local state, damaged = U.load(PATH)
  if not state and damaged then state = U.load(PATH .. ".bak") end
  -- A broken file must not turn into "nobody has registered yet".
  self.damaged = damaged and not state or nil
  self.state = state or { users = {} }
  self.users = self.state.users
  self.state.depts = self.state.depts or {}
  self.depts = self.state.depts
  return self
end
function A:save()
  local ok, err = U.save(PATH, self.state, true)
  if ok then U.save(PATH .. ".bak", self.state) end
  return ok, not ok and "Cannot save the accounts: " .. tostring(err) or nil
end

function A:empty() return next(self.users) == nil and not self.damaged end
function A:get(name) return type(name) == "string" and self.users[name:lower()] or nil end

function A:can(u, perm)
  if not u or u.locked then return false end
  if u.role == "owner" then return true end
  local gives = u.role == "custom" and u.perms or A.GIVES[u.role]
  if gives and gives[perm] == true then return true end
  if A.GRANT[perm] then for _, d in pairs(self.depts) do if d.users[u.name:lower()] and d.perms[perm] then return true end end end
  return false
end
--- The departments somebody is in, by name.
function A:deptsOf(u)
  local out = {}
  for _, d in pairs(self.depts) do if d.users[u.name:lower()] then out[#out + 1] = d end end
  table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
  return out
end
function A:limit(u, what)
  if u.limits and u.limits[what] ~= nil then return u.limits[what] or nil end
  return (A.LIMITS[u.role] or {})[what]
end

function A.goodName(name)
  if type(name) ~= "string" or not name:match("^[%w_]+$") or #name < 3 or #name > 16 then return nil, "A name has 3 to 16 letters, digits or _" end
  return true
end
local COMMON = { ["1234"] = true, ["4321"] = true, ["abcd"] = true, ["qwer"] = true, ["asdf"] = true, password = true, password1 = true, ["12345678"] = true, ["123456789"] = true, ["1234567890"] = true, qwertyui = true, qwertyuiop = true,
  minecraft = true, iloveyou = true, ["11111111"] = true, ["00000000"] = true, computer = true, warzone = true, computercraft = true, letmein123 = true }
function A.goodPassword(name, pw)
  if type(pw) ~= "string" or #pw < 4 then return nil, "At least 4 characters" end
  if #pw > 64 then return nil, "At most 64 characters" end
  local low, kinds = pw:lower(), {}
  for c in pw:gmatch(".") do kinds[c] = true end
  local n = 0
  for _ in pairs(kinds) do n = n + 1 end
  if COMMON[low] or low:find(name:lower(), 1, true) or n < 4 then return nil, "Too easy to guess" end
  return true
end

local function yield() os.queueEvent("csn_yield") os.pullEvent("csn_yield") end
local function hash(pw, salt, rounds) return C.hex(C.stretch(pw, C.bytes(salt), rounds, yield)) end

function A:setPassword(u, pw, must)
  local ok, why = A.goodPassword(u.name, pw)
  if not ok then return nil, why end
  local salt = C.hex(C.random(16))
  local h = hash(pw, salt, A.ROUNDS)
  u.salt, u.hash, u.rounds, u.must = salt, h, A.ROUNDS, must or nil
  return self:save()
end
--- Takes as long for a name that does not exist as for one that does.
function A:check(name, pw)
  local u = self:get(name)
  local h = hash(type(pw) == "string" and pw:sub(1, 64) or "", u and u.salt or "00", u and u.rounds or A.ROUNDS)
  if u and C.equal(h, u.hash) then return u end
end

function A:create(name, pw, role, must)
  local ok, why = A.goodName(name)
  if not ok then return nil, why end
  if self.damaged then return nil, "The accounts file is damaged" end
  if self:get(name) then return nil, "That name is taken" end
  local n = 0
  for _ in pairs(self.users) do n = n + 1 end
  if n >= 40 then return nil, "40 accounts is the most" end
  local u = { name = name, role = role, at = os.epoch("utc") }
  ok, why = A.goodPassword(name, pw)
  if not ok then return nil, why end
  self.users[name:lower()] = u
  ok, why = self:setPassword(u, pw, must)
  if not ok then self.users[name:lower()] = nil return nil, why end
  return u
end
function A:remove(u)
  self.users[u.name:lower()] = nil
  for _, d in pairs(self.depts) do d.users[u.name:lower()] = nil end
  return self:save()
end
function A:owners() local n = 0 for _, u in pairs(self.users) do if u.role == "owner" and not u.locked then n = n + 1 end end return n end

--- A password for somebody else to use once: 12 letters from the pairing alphabet.
function A.temporary() return (C.code():sub(1, 12):lower():gsub("(%w%w%w%w)(%w%w%w%w)", "%1-%2-")) end

--- The owner's way back in: 20 letters, shown once, to be kept on paper. Used only on the
--- controller's own screen. Has 100 bits, so one hash is enough.
function A:newRecovery()
  local code, salt = C.code(), C.hex(C.random(16))
  self.state.recovery = { salt = salt, hash = C.hex(C.hmac(C.bytes(salt), "recovery" .. code)) }
  local ok, err = self:save()
  if not ok then return nil, err end
  return code
end
function A:isRecovery(typed)
  local code, r = type(typed) == "string" and C.readCode(typed), self.state.recovery
  return code and r and C.equal(C.hex(C.hmac(C.bytes(r.salt), "recovery" .. code)), r.hash) or false
end

return A
