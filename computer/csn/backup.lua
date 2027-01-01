-- Backups, kept by other computers on the private cable. Everything is encrypted and authenticated
-- here, with a key made from a code of 20 letters that the owner has on paper: a backup computer, or
-- whoever steals it, cannot read or change a backup, only lose it.
-- A backup is old by nature, so restoring one never brings back what was taken away since:
--  * no device secrets are in it; devices have to be enrolled again
--  * accounts that are not here now come back locked
--  * protection that is here now stays, limits that were used up stay used up
--  * jobs come back paused, without the half-finished steps; orders have to be confirmed
local U = require("csn.util")
local C = require("csn.crypt")
local B = {}
B.__index = B
local PATH, JOURNAL = "/csn/state/backup", "/csn/state/restore"
local CHUNK, SEND, MOST = 4096, 3000, 4000000
local HOUR = 3600000

local function now() return os.epoch("utc") end
local function yield() os.queueEvent("csn_yield") os.pullEvent("csn_yield") end
local function text(v) return textutils.serialise(v, { compact = true, allow_repetitions = true }) end
local function hash(s) return C.hex(C.sha256(s)) end

-- ------------------------------------------------------------- the sealed file
-- One line that says what it is, then pieces of 4 KB: HMAC-SHA-256, ChaCha20. Each piece is tied to
-- the first line, its place and the number of pieces, so none can be left out, moved or exchanged.

function B.keyOf(code) return C.hex(C.hmac(code, "csn backup key 1")) end
local function keys(key, salt)
  local s = C.hmac(C.bytes(key), "csn backup file 1" .. C.bytes(salt))
  return C.hmac(s, "enc"), C.hmac(s, "mac")
end
function B.seal(key, plain, at)
  local n = math.max(1, math.ceil(#plain / CHUNK))
  local head = textutils.serialiseJSON({ csn = 1, at = at, v = U.VERSION, salt = C.hex(C.random(32)), n = n, len = #plain })
  local enc, mac = keys(key, textutils.unserialiseJSON(head).salt)
  local tie, out = C.sha256(head), { head .. "\n" }
  for i = 1, n do
    -- The key is new for every file, so the counter alone keeps the pieces apart.
    local body = C.chacha20(enc, ("\0"):rep(12), plain:sub((i - 1) * CHUNK + 1, i * CHUNK), (i - 1) * CHUNK / 64)
    out[#out + 1] = C.hmac(mac, tie .. string.pack(">I4I4", i, n) .. body) .. body
    yield()
  end
  return table.concat(out)
end
local function header(file)
  local head = type(file) == "string" and file:sub(1, 1000):match("^([^\n]*)\n")
  local ok, h = pcall(textutils.unserialiseJSON, head or "")
  if not ok or type(h) ~= "table" or h.csn ~= 1 or type(h.at) ~= "number" or type(h.salt) ~= "string" or not h.salt:match("^%x+$") or #h.salt ~= 64
    or type(h.n) ~= "number" or h.n < 1 or h.n > MOST / CHUNK or h.n % 1 ~= 0 or type(h.len) ~= "number" or h.len % 1 ~= 0 then return nil end
  return h, head
end
--- The text and when it was made, or nil and why not.
function B.open(key, file)
  local h, head = header(file)
  if not h then return nil, "It is damaged" end
  local enc, mac = keys(key, h.salt)
  local tie, out, at = C.sha256(head), {}, #head + 2
  for i = 1, h.n do
    local size = i < h.n and CHUNK or h.len - (h.n - 1) * CHUNK
    if size < 0 or size > CHUNK then return nil, "It is damaged" end
    local m, body = file:sub(at, at + 31), file:sub(at + 32, at + 31 + size)
    if #body ~= size or not C.equal(C.hmac(mac, tie .. string.pack(">I4I4", i, h.n) .. body), m) then return nil, i == 1 and "Wrong backup code, or it is damaged" or "It is damaged" end
    out[i] = C.chacha20(enc, ("\0"):rep(12), body, (i - 1) * CHUNK / 64)
    at = at + 32 + size
    yield()
  end
  if at ~= #file + 1 then return nil, "It is damaged" end
  return table.concat(out), h.at
end

-- ------------------------------------------------------------- on the controller

function B.new(core)
  local self = setmetatable({ core = core, seen = {} }, B)
  self.state = U.load(PATH) or {}
  self.state.done = self.state.done or {}
  return self
end
function B:save()
  local ok, err = U.save(PATH, self.state)
  self.problem = not ok and "Cannot save the backup state: " .. tostring(err) or nil
  return ok
end
--- A new code. Backups made before it can only be opened with the old one.
function B:newCode()
  local code = C.code()
  self.state.key, self.state.since = B.keyOf(code), now()
  if not self:save() then return nil, self.problem end
  self.due = os.clock() + 5
  return code
end

--- The computers that keep backups: { { id =, block =, name =, on = }, ... }
function B:keepers()
  local out, links = {}, self.core.links
  for id, d in pairs(links.devices) do if d.kind == "backup" and not d.code then out[#out + 1] = { id = id, block = d.block, name = d.name, on = links:online(id) } end end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end
function B:reports(id, m)
  self.seen[id] = { free = type(m.free) == "number" and m.free or nil, count = type(m.count) == "number" and m.count or nil }
end

--- What is worth keeping. No secret of any device is in it.
function B:collect()
  local core = self.core
  local guard, devices = core.guard, {}
  for _, d in pairs(core.links.devices) do if not d.code then devices[#devices + 1] = { name = d.name, kind = d.kind, block = d.block, net = d.net, rights = d.rights } end end
  return text({ format = 1, version = U.VERSION, at = now(), id = os.getComputerID(), config = core.store.cfg,
    accounts = { users = guard.accounts.users, depts = guard.accounts.depts, lastDept = guard.accounts.state.lastDept },
    devices = devices, guard = { used = guard.state.used, strict = guard.state.strict, lockdown = guard.state.lockdown },
    jobs = { jobs = core.jobs.state.jobs, orders = core.jobs:orders() }, incidents = core.watch.list })
end

local function put(self, block, name, file)
  local n, sum = math.ceil(#file / SEND), hash(file)
  for i = 1, n do
    local r
    for _ = 1, 3 do
      r = self.core.links:ask(block, { t = "put", name = name, i = i, n = n, sum = i == n and sum or nil, d = C.hex(file:sub((i - 1) * SEND + 1, i * SEND)) }, 6)
      if r then break end
    end
    if not r then return nil, "It does not answer" end
    if not r.ok then return nil, tostring(r.err):sub(1, 100) end
    if i == n and r.sum ~= sum then return nil, "It was not stored correctly" end
  end
  return true
end
function B:fetch(block, name)
  local parts, n, i = {}, nil, 1
  repeat
    local r
    for _ = 1, 3 do r = self.core.links:ask(block, { t = "get", name = name, i = i }, 6) if r then break end end
    if not r then return nil, "It does not answer" end
    if type(r.d) ~= "string" or type(r.n) ~= "number" or not (r.n >= 1 and r.n <= MOST / SEND * 2) or r.n % 1 ~= 0 or #r.d > SEND * 2 or r.d:find("%X") then return nil, tostring(r.err or "It makes no sense"):sub(1, 100) end
    n = n or r.n
    parts[i] = C.bytes(r.d)
    i = i + 1
  until i > n
  return table.concat(parts)
end
--- What a backup computer has, the newest first: { { name =, at =, size = }, ... }
function B:list(block)
  local r = self.core.links:ask(block, { t = "list" }, 6)
  if not r or type(r.list) ~= "table" then return nil, "It does not answer" end
  local out = {}
  for _, x in ipairs(r.list) do
    local at = type(x) == "table" and type(x.name) == "string" and tonumber(x.name:match("^s(%d+)$"))
    if at and #out < 60 then out[#out + 1] = { name = x.name, at = at, size = tonumber(x.size) or 0 } end
  end
  table.sort(out, function(a, b) return a.at > b.at end)
  return out
end

--- Make one now and give it to every backup computer. Returns how many have it, or nil and why.
function B:make()
  if not self.state.key then return nil, "Make a backup code first" end
  if self.busy then return nil, "Busy with a backup already" end
  local keepers = self:keepers()
  if #keepers == 0 then return nil, "Enroll a backup computer first" end
  self.busy = true
  local ok, good, why = pcall(function()
    local at = math.max(now(), (self.state.last or 0) + 1)
    local file = B.seal(self.state.key, self:collect(), at)
    self.state.last = at
    local good, why = 0, nil
    for _, k in ipairs(keepers) do
      local done, err = nil, "It is not connected"
      if k.on then done, err = put(self, k.block, "s" .. ("%d"):format(at), file) end
      -- The security log goes along: finished files once, the current one every time.
      local audit = self.core.audit
      local had = self.state.done[k.id] and self.state.done[k.id].log or 0
      -- Numbers of its own, or a new controller would write over the log of the one before.
      self.state.logs = self.state.logs or math.floor(now() / 60000) * 10000
      if done then
        for n = math.max(audit.first, had), audit.file do
          local f = fs.exists("/csn/audit/" .. n) and fs.open("/csn/audit/" .. n, "r")
          if f then
            local s = f.readAll() f.close()
            if put(self, k.block, ("a%d"):format(self.state.logs + n), B.seal(self.state.key, s, at)) then had = n else break end
          end
        end
      end
      local d = self.state.done[k.id] or {}
      self.state.done[k.id] = { at = done and at or d.at, ok = done and true or false, why = not done and err or nil, log = had }
      if done then good = good + 1 else why = k.name .. ": " .. tostring(err) end
    end
    self:save()
    return good, why
  end)
  self.busy = nil
  if not ok then return nil, tostring(good) end
  if good == 0 then return nil, why end
  return good, why
end
--- Read the newest backup of each computer back and open it.
function B:check()
  if not self.state.key then return nil, "Make a backup code first" end
  local good, bad = 0, nil
  for _, k in ipairs(self:keepers()) do
    local list, err = self:list(k.block)
    local newest = list and list[1]
    if list and not newest then err = "It has none" end
    -- Older than what it was given: it has lost some, or somebody put an old disk in.
    local d = self.state.done[k.id]
    if newest and d and d.at and newest.at < d.at then err = "Its newest backups are missing" newest = nil end
    if newest then
      local file, no = self:fetch(k.block, newest.name)
      local plain, at = nil, no
      if file then plain, at = B.open(self.state.key, file) end
      if plain and at ~= newest.at then plain, at = nil, "It is another backup than it says" end
      if plain then good = good + 1 err = nil else err = at end
    end
    if err then
      bad = k.name .. ": " .. err
      if d then d.ok, d.why = false, err end
    end
  end
  self.state.checked = now()
  self:save()
  if bad then return nil, bad end
  if good == 0 then return nil, "There is no backup computer" end
  return good
end

function B:status()
  local n, newest, all = 0, nil, self:keepers()
  for _, k in ipairs(all) do local d = self.state.done[k.id] if d and d.at then n = n + 1 newest = math.max(newest or 0, d.at) end end
  return #all, newest
end
function B:problems()
  local out = {}
  if self.problem then out[1] = self.problem end
  if self.state.key then
    for _, k in ipairs(self:keepers()) do
      local d = self.state.done[k.id]
      if d and d.ok == false and now() - (d.at or 0) > 2 * self.core.guard:setting("backup") * HOUR then out[#out + 1] = "Backup on " .. k.name .. " failed: " .. tostring(d.why) end
    end
  end
  return out
end
function B:run()
  while true do
    sleep(5)
    local st, every = self.state, self.core.guard:setting("backup") * HOUR
    if st.key and #self:keepers() > 0 and not self.busy and self.core.started and os.clock() - self.core.started > 40 then
      local tried = math.max(st.last or 0, self.tried or 0)
      if self.due and os.clock() > self.due or now() - tried > every then
        self.due, self.tried = nil, now()
        self:make()
      elseif now() - (st.checked or st.since or 0) > 86400000 then self:check() end
    end
  end
end

-- ------------------------------------------------------------- putting one back

local function older(a, b) local o = U.copy(a or {}) for k, v in pairs(b or {}) do o[k] = math.max(o[k] or 0, v) end return o end

--- What this controller would be after restoring. here = its files now, old = the backup.
--- Returns the files to write and what was done, line by line.
function B.merge(here, old, sides)
  local files, said = {}, {}
  local function say(s) said[#said + 1] = s end
  -- Settings: from the backup, but no protection is lost.
  local cfg, cur = U.copy(old.config), here.config
  cfg.rules, cfg.wide, cfg.two, cfg.vault = cfg.rules or {}, cfg.wide or {}, cfg.two or {}, cfg.vault or {}
  local kept = 0
  for k, r in pairs(cur.rules or {}) do
    local o = cfg.rules[k] or {}
    for _, f in ipairs({ "guard", "daily", "weekly", "floor" }) do
      local v = r[f]
      if v ~= nil and v ~= o[f] then
        if f == "guard" and o[f] ~= "no" or f == "floor" and v > (o[f] or 0) or (f == "daily" or f == "weekly") and v < (o[f] or 1 / 0) then o[f] = v kept = kept + 1 end
      end
    end
    if r.guard or r.daily or r.weekly then o.loose = r.loose and o.loose or nil end
    if next(o) then cfg.rules[k] = o end
  end
  for k, r in pairs(cur.wide or {}) do if not (cfg.wide[k] and cfg.wide[k].guard == "no") then cfg.wide[k] = U.copy(r) kept = kept + 1 end end
  for k in pairs(cur.two or {}) do cfg.two[k] = true end
  for k, v in pairs(cur.vault or {}) do cfg.vault[k] = v end
  cfg.stopped = cur.stopped or cfg.stopped
  if kept > 0 then say(kept .. " protections that are newer than the backup were kept") end
  local fits = type(cfg.nets) == "table" and sides[cfg.nets.main] ~= nil
  for side in pairs(fits and cfg.nets.use or {}) do fits = fits and sides[side] ~= nil end
  if not fits then cfg.nets = U.copy(cur.nets) say("The modems are on other sides than then: look at Networks") end
  -- Accounts: who is here now stays as they are.
  local acc, users, locked = U.copy(here.accounts), old.accounts.users or {}, 0
  for k, u in pairs(users) do
    if not acc.users[k] then
      local x = U.copy(u)
      x.locked = true
      acc.users[k] = x
      locked = locked + 1
    end
  end
  if locked > 0 then say(locked .. " accounts came back LOCKED: unlock those you still want") end
  if not next(acc.depts or {}) then 
    acc.depts, acc.lastDept = U.copy(old.accounts.depts or {}), math.max(acc.lastDept or 0, old.accounts.lastDept or 0)
    -- A name may belong to somebody else now.
    for _, d in pairs(acc.depts) do for k in pairs(d.users) do if here.accounts.users[k] then d.users[k] = nil end end end
  end
  for name, st in pairs(cfg.stations or {}) do
    local c = (cur.stations or {})[name] or {}
    st.guests = nil
    for k in pairs(st.users or {}) do if here.accounts.users[k] and not (c.users or {})[k] then st.users[k] = nil end end
  end
  files.accounts, files["accounts.bak"] = acc, acc
  -- Limits that were used up stay used up.
  local g = U.copy(here.guard)
  g.used = g.used or {}
  for k, o in pairs((old.guard or {}).used or {}) do
    local c = g.used[k]
    if not c then g.used[k] = U.copy(o)
    else
      if c.day == o.day then c.n, c.keys = older(c.n, o.n), older(c.keys, o.keys) end
      if c.week == o.week then c.n7, c.keys7 = older(c.n7, o.n7), older(c.keys7, o.keys7) end
    end
  end
  g.strict = g.strict or (old.guard or {}).strict
  local l = (old.guard or {}).lockdown
  if l and not l.till and not g.lockdown then g.lockdown = U.copy(l) say("The lockdown of then is on again") end
  g.proposals = {}
  files.guard = g
  -- Devices: never from the backup, and their file is not touched, so that no message can be used
  -- twice. Only a list of what there was, to find them again.
  local have, was = {}, {}
  for _, d in pairs(here.devices.devices or {}) do have[d.block or d.name] = true end
  for _, d in ipairs(old.devices or {}) do if not have[d.block or d.name] then was[#was + 1] = d end end
  local again = #was
  if again > 0 then say(again .. " devices have to be enrolled again (or were removed on purpose)") end
  -- Jobs: this computer knows better, if it knows any. Otherwise paused and without half-done steps,
  -- which may have been finished long ago. What lies in machines is put away by itself.
  if #(here.jobs.jobs or {}) == 0 and #(here.jobs.orders or {}) == 0 then
    local j, n = U.copy(here.jobs), 0
    j.jobs, j.orders = {}, {}
    for _, x in ipairs((old.jobs or {}).jobs or {}) do
      j.last = math.max(j.last or 0, tonumber(x.id) or 0)
      -- Automatic ones are started again by the targets.
      if not x.auto and x.count > 0 and x.made < x.count then
        n = n + 1
        x = U.copy(x)
        -- What was made already is in the storage, as ordinary stock. What is to be handed out is made
        -- anew, and everything is allowed or refused again when somebody resumes it.
        x.count = x.collect and x.collect - (x.handed or 0) or x.count - x.made
        x.collect = x.collect and x.count
        x.tasks, x.res, x.steps, x.made, x.replan, x.state, x.note = {}, {}, {}, 0, true, "paused", "From a backup. Is it still wanted?"
        x.cancel, x.retryAt, x.handed, x.sending, x.open, x.paid, x.full = nil, nil, nil, nil, nil, nil, nil
        j.jobs[#j.jobs + 1] = x
      end
    end
    for _, o in ipairs((old.jobs or {}).orders or {}) do o = U.copy(o) o.paid, o.unsure = nil, true j.orders[#j.orders + 1] = o j.last = math.max(j.last or 0, tonumber(o.id) or 0) end
    files.jobs = j
    if n > 0 then say(n .. " jobs are back, paused") end
    if #j.orders > 0 then say(#j.orders .. " orders have to be confirmed under Jobs: they may have been collected since") end
  end
  if #(here.incidents.list or {}) == 0 and type(old.incidents) == "table" then
    local last = 0
    for _, e in ipairs(old.incidents) do last = math.max(last, e.id) end
    files.incidents = { list = U.copy(old.incidents), last = last, sealed = here.incidents.sealed }
  end
  files.config = cfg
  return files, said, was
end

--- Use the code of older backups, or of another controller. Kept in memory only until a restore.
function B:use(code)
  local typed = type(code) == "string" and C.readCode(code)
  if not typed then return nil, "That is not a whole code" end
  self.other = B.keyOf(typed)
  return true
end
--- With a code typed in, that one; otherwise the key this controller has. Only prepares: the restart that follows does it, and
--- does it completely, whatever interrupts it. Returns what will be different, line by line.
function B:restore(block, name)
  if self.busy then return nil, "Busy with a backup" end
  if #self.core.jobs.state.jobs > 0 then return nil, "Finish or cancel all jobs first" end
  local key = self.other or self.state.key
  if not key then return nil, "Type the backup code" end
  if type(name) ~= "string" or not name:match("^s%d+$") then return nil, "No such backup" end
  local file, err = self:fetch(block, name)
  if not file then return nil, err end
  local plain, at = B.open(key, file)
  if not plain then return nil, at end
  if ("s%d"):format(at) ~= name then return nil, "It is another backup than it says" end
  local old = textutils.unserialise(plain)
  if type(old) ~= "table" or old.format ~= 1 or type(old.config) ~= "table" or type(old.accounts) ~= "table" then return nil, "This version cannot read it" end
  local core, sides = self.core, {}
  for _, n in ipairs(core.nets.list) do if not n.gone then sides[n.side] = true end end
  local files, said, was = B.merge({ config = core.store.cfg, accounts = core.guard.accounts.state, guard = core.guard.state, devices = core.links.state,
    jobs = core.jobs.state, incidents = core.watch.state }, old, sides)
  local out = {}
  for f, v in pairs(files) do out[f] = text(v) end
  -- A new controller goes on with the code that is on paper already.
  if not self.state.key then local st = U.copy(self.state) st.key, st.since = key, now() out.backup = text(st) end
  local size = 0
  for _, s in pairs(out) do size = size + #s end
  if fs.getFreeSpace("/") < size * 3 + 50000 then return nil, "Not enough disk space" end
  table.insert(said, 1, "Restored: the backup of " .. (os.date and os.date("%d.%m.%Y %H:%M", math.floor(at / 1000)) or at))
  core.links.state.was = was
  core.links:save()
  local ok, why = U.save(JOURNAL, { files = out, said = said })
  if not ok then return nil, "Cannot save: " .. tostring(why) end
  return true, said
end

local ALLOWED = { config = true, accounts = true, ["accounts.bak"] = true, guard = true, jobs = true, incidents = true, backup = true }
--- At every start, before anything is read: finish a restore. Safe to repeat.
function B.finish()
  local j = U.load(JOURNAL)
  if j and type(j.files) == "table" then
    for f, s in pairs(j.files) do
      local v = ALLOWED[f] and textutils.unserialise(s)
      if type(v) == "table" then
        local ok, err = U.save("/csn/state/" .. f, v, f == "config" or f == "accounts" or f == "guard")
        if not ok then error("The restore is not finished: " .. tostring(err) .. ". Make room on the disk and reboot.", 0) end
      end
    end
  end
  if fs.exists(JOURNAL .. ".new") then fs.delete(JOURNAL .. ".new") end
  if fs.exists(JOURNAL) then fs.delete(JOURNAL) end
  return j and j.said
end

--- The old security log, as a text file next to the present one.
function B:oldLog(block)
  local r = self.core.links:ask(block, { t = "list", log = true }, 6)
  if not r or type(r.list) ~= "table" then return nil, "It does not answer" end
  local names, n = {}, 0
  for _, x in ipairs(r.list) do local i = type(x) == "table" and tonumber(tostring(x.name):match("^a(%d+)$")) if i then names[#names + 1] = i end end
  table.sort(names)
  local f = fs.open("/csn-old-log.txt", "w")
  if not f then return nil, "Cannot write" end
  local Audit, bad = require("csn.audit"), 0
  for _, i in ipairs(names) do
    local file = self:fetch(block, "a" .. i)
    local plain = file and (self.state.key and B.open(self.state.key, file) or self.other and B.open(self.other, file))
    if plain then
      for l in plain:gmatch("[^\n]+") do
        local ok, e = pcall(textutils.unserialiseJSON, l:sub(34))
        if ok and type(e) == "table" then f.write(Audit.show(e) .. "\n") n = n + 1 end
      end
    else bad = bad + 1 end
  end
  f.close()
  return n .. " lines are in csn-old-log.txt" .. (bad > 0 and "; " .. bad .. " parts could not be read" or "")
end

return B
