-- Every chest, vault, drawer and tank on the cable, seen as one storage.
-- The inventories themselves are the only truth: counts here are a cache of the last look.
local U = require("csn.util")

local S = {}
S.__index = S

-- Blocks that are plainly storage are used automatically. Everything else on the cable
-- (furnaces, basins, depots, unknown blocks) is left alone until given a role.
local AUTO = { "chest$", "barrel$", "shulker_box$", "item_vault$", "item_silo$", "drawers?_?%d*$",
  "fluid_tank$", "fluid_vessel$" }
S.ROLES = { "auto", "storage", "deposit", "output", "station", "ignore" }
local GRACE = 8 -- seconds a newly connected block must be present before it is used
local MANY = 64 -- with more blocks than this, those where nothing happens are looked at in turns
local BATCH = 32 -- parallel peripheral calls; CC drops events beyond 256

--- cfg is saved by the caller: { roles = {}, alias = {}, distinct = {}, prio = {}, stopped = bool }
function S.new(modem, cfg, changed)
  cfg.roles, cfg.alias, cfg.distinct, cfg.prio = cfg.roles or {}, cfg.alias or {}, cfg.distinct or {}, cfg.prio or {}
  cfg.caps, cfg.vault = cfg.caps or {}, cfg.vault or {}
  return setmetatable({
    modem = modem, cfg = cfg, changed = changed or function() end,
    invs = {}, live = {}, away = {}, vault = {}, stacks = {}, claimed = {}, warnings = {}, scans = 0, rev = 0, seen = 0, uses = {}, lent = {},
  }, S)
end

local MOVES = { pushItems = true, pullItems = true, pushFluid = true, pullFluid = true }

-- Peripheral calls fail whenever a chunk unloads; that is normal, never fatal.
-- Every move in CSN goes through here, so the emergency stop cannot be bypassed.
function S:call(name, method, ...)
  if self.cfg.stopped and MOVES[method] then return nil, "emergency stop is on" end
  local r = table.pack(pcall(self.modem.callRemote, name, method, ...))
  if not r[1] then return nil, r[2] end
  return table.unpack(r, 2, r.n)
end

--- Run fn while nothing else moves items.
function S:locked(fn, ...)
  while self.busy do os.pullEvent("csn_unlock") end
  self.busy = true
  local r = table.pack(pcall(fn, ...))
  self.busy = false
  os.queueEvent("csn_unlock")
  if not r[1] then error(r[2], 0) end
  return table.unpack(r, 2, r.n)
end

function S.key(item) return item.nbt and item.name .. "#" .. item.nbt or item.name end

function S:roleOf(name, types)
  if self.claimed[name] then return "machine" end
  -- Storage is only what is on the storage cable. A chest on another one is reached by others.
  if self.nets and self.nets:far(name) then return "unused" end
  local role = self.cfg.roles[name]
  if role and role ~= "auto" then return role end
  for _, pattern in ipairs(AUTO) do
    if types[1]:find(pattern) and not types[1]:find("creative") then return "storage" end
  end
  return "unused"
end

-- ------------------------------------------------------------- counting

local function tally(inv, into, sign)
  for _, s in pairs(inv.slots or {}) do
    local n = (into[s.k] or 0) + sign * s.n
    into[s.k] = n > 0 and n or nil
  end
end

function S:place(inv)
  if inv.role ~= "storage" or inv.fresh or inv.unsure or self:aliasOf(inv) then return nil end
  if self.cfg.vault[inv.name] then return self.vault end
  return inv.online and self.live or self.away
end

-- Change an inventory's record while keeping the totals right.
function S:update(inv, fn)
  self.rev = self.rev + 1
  if inv.counted then tally(inv, inv.counted, -1) end
  fn(inv)
  inv.counted = self:place(inv)
  if inv.counted then tally(inv, inv.counted, 1) end
end

function S:aliasOf(inv)
  local other = self.cfg.alias[inv.name]
  return other and self.invs[other] and self.invs[other].online and other or nil
end

function S:count(key) return self.live[key] or 0 end

-- ------------------------------------------------------------- room

-- ComputerCraft does not tell how much a tank can hold. A tank that takes no more is full, and
-- what it holds then is its size. Real tanks hold whole buckets; anything else is a coincidence.
function S:learn(inv)
  local t = inv.slots.t1
  if not t or inv.slots.t2 or t.n < 1000 or t.n % 1000 ~= 0 or self.cfg.caps[inv.name] == t.n then return end
  self.cfg.caps[inv.name] = t.n
  self.changed()
end

local function storing(self)
  local list = {}
  for _, inv in pairs(self.invs) do if inv.counted == self.live and inv.role == "storage" then list[#list + 1] = inv end end
  return list
end

--- How much more of a fluid fits, what the tanks holding it can hold, and whether that is certain.
--- Empty tanks count as room for any fluid, but not as its own size.
function S:fluidRoom(key)
  local room, size, sure = 0, 0, true
  for _, inv in ipairs(storing(self)) do
    if inv.fluids and not inv.items then
      local t, cap = inv.slots.t1, self.cfg.caps[inv.name]
      if not t then if cap then room = room + cap else sure = false end
      elseif t.k == key then
        if cap then room, size = room + math.max(0, cap - t.n), size + cap
        else sure, size = false, size + t.n end
      end
    end
  end
  return room, size, sure
end

--- Slots in all chests together, and how many are empty.
function S:slotsLeft()
  local all, used = 0, 0
  for _, inv in ipairs(storing(self)) do
    if inv.items and inv.size then
      all = all + inv.size
      for i in pairs(inv.slots) do if type(i) == "number" then used = used + 1 end end
    end
  end
  return all, all - used
end

-- ------------------------------------------------------------- looking

-- What changed in a chest although CSN did not touch it. put = what CSN has just put in: { key, n }.
function S:compare(inv, slots, put)
  if not self.lost or inv.role ~= "storage" or not inv.looked or self:aliasOf(inv) or inv.unsure then return end
  local n = {}
  for _, s in pairs(inv.slots) do n[s.k] = (n[s.k] or 0) + s.n end
  for _, s in pairs(slots) do n[s.k] = (n[s.k] or 0) - s.n end
  if put then n[put[1]] = (n[put[1]] or 0) + put[2] end
  for k, x in pairs(n) do if x ~= 0 then self.lost(inv.name, k, x) end end
end

local function same(a, b)
  for i, s in pairs(a) do local x = b[i] if not x or x.k ~= s.k or x.n ~= s.n then return false end end
  for i in pairs(b) do if not a[i] then return false end end
  return true
end

--- Look inside one inventory. Returns false when it cannot be reached.
--- known: nothing was moved by CSN since the last look, except { key, n } put in.
function S:look(inv, known)
  local version = inv.version
  local slots, reached = {}, false
  if inv.items then
    local list = self:call(inv.name, "list")
    if type(list) == "table" then
      reached = true
      -- A vault can be built larger, so its size is asked for again now and then.
      if not inv.size or self.scans % 40 == 0 then inv.size = tonumber((self:call(inv.name, "size"))) or inv.size end
      for i, item in pairs(list) do slots[i] = { k = S.key(item), n = item.count } end
    end
  end
  if inv.fluids and (reached or not inv.items) then
    local tanks = self:call(inv.name, "tanks")
    reached = type(tanks) == "table"
    for i, t in pairs(reached and tanks or {}) do
      if t.name and t.amount and t.amount > 0 then slots["t" .. i] = { k = "~" .. t.name, n = t.amount } end
    end
  end
  -- Something was moved while we were looking: this picture is already old.
  if version ~= inv.version then return reached end
  if reached and inv.online and inv.looked and type(known) ~= "table" and same(inv.slots, slots) then
    inv.full, inv.quiet = nil, (inv.quiet or 0) + 1
    return true
  end
  inv.quiet = 0
  if reached and known then self:compare(inv, slots, type(known) == "table" and known or nil) end
  if reached then inv.looked = true end
  self:update(inv, function()
    inv.online = reached
    if reached then inv.slots, inv.full = slots, nil end
  end)
  -- Holds more than it was thought to: it has been made larger.
  local cap = self.cfg.caps[inv.name]
  if cap and slots.t1 and slots.t1.n > cap then self.cfg.caps[inv.name] = nil self.changed() end
  return reached
end

-- Notice blocks appearing on and disappearing from the cable.
function S:discover()
  local present = {}
  for _, name in ipairs(self.modem.getNamesRemote()) do
    local types = { self.modem.getTypeRemote(name) }
    local has = {}
    for _, t in ipairs(types) do has[t] = true end
    if types[1] and (has.inventory or has.fluid_storage) then
      present[name] = true
      local inv = self.invs[name]
      if not inv or inv.type ~= types[1] then
        if inv then self:update(inv, function() inv.slots = {} end) end
        inv = { name = name, type = types[1], slots = {}, version = 0, fresh = true, since = os.clock(), turn = self.seen }
        self.seen = self.seen + 1
        self.invs[name] = inv
      end
      inv.items, inv.fluids = has.inventory, has.fluid_storage
      local role = self:roleOf(name, types)
      if role ~= inv.role or (inv.fresh and os.clock() - inv.since >= GRACE) then
        self:update(inv, function()
          inv.role = role
          if os.clock() - inv.since >= GRACE then inv.fresh = false end
        end)
      end
    end
  end
  for name, inv in pairs(self.invs) do
    if not present[name] and inv.online then
      self:update(inv, function() inv.online = false end)
    end
  end
end

--- One full pass over everything on the cable.
function S:scan()
  self:discover()
  local jobs, all = {}, 0
  for _, inv in pairs(self.invs) do if inv.role == "storage" then all = all + 1 end end
  for _, inv in pairs(self.invs) do
    local due = inv.role == "storage" and not (all > MANY and inv.online and (inv.quiet or 0) >= 3 and (self.scans + inv.turn) % 4 ~= 0)
      or inv.role == "output" or inv.role == "station"
      -- Deposit chests are looked at every second anyway, see sweepDeposits.
      or inv.role == "deposit" and (not inv.online or self.cfg.stopped or self.cfg.shut)
    if due then
      jobs[#jobs + 1] = function() self:look(inv, true) end
    end
  end
  for i = 1, #jobs, BATCH do
    parallel.waitForAll(table.unpack(jobs, i, math.min(i + BATCH - 1, #jobs)))
  end
  if not self.cfg.stopped then self:findAliases() end
  self.scans = self.scans + 1
end

-- ------------------------------------------------------------- double counting

-- Two modems on one double chest, vault or tank show the same contents twice. When two
-- inventories look identical, move one item to the deposit chest and see if both change.
function S:findAliases()
  local seen = {}
  self.warnings.alias = nil
  local names = {}
  for name in pairs(self.invs) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local inv = self.invs[name]
    -- A role set by hand is a promise that this is its own block.
    if inv.role == "storage" and not self.cfg.roles[name] and inv.online and next(inv.slots)
      and not self:aliasOf(inv) then
      local parts = {}
      for i, s in pairs(inv.slots) do parts[#parts + 1] = i .. s.k .. s.n end
      table.sort(parts)
      local print = inv.type .. table.concat(parts, "|")
      local twin = seen[print]
      if twin and not self.cfg.distinct[twin.name .. "|" .. name] then
        self:probe(twin, inv)
      else
        if inv.unsure then self:update(inv, function() inv.unsure = nil end) end
        if not twin then seen[print] = inv end
      end
    end
  end
end

function S:probe(a, b)
  local verdict = self:locked(function()
    local slot, item
    for i, s in pairs(a.slots) do if type(i) == "number" then slot, item = i, s break end end
    if not slot then return nil end
    for _, d in pairs(self.invs) do
      if d.role == "deposit" and d.online and d.items then
        -- The deposit chest is emptied into storage anyway, so the item finds its way back.
        a.version, b.version, d.version = a.version + 1, b.version + 1, d.version + 1
        local moved = self:call(a.name, "pushItems", d.name, slot, 1)
        if moved == 1 then
          local now = self:call(b.name, "list")
          a.version, b.version, d.version = a.version + 1, b.version + 1, d.version + 1
          self:look(a) self:look(b) self:look(d)
          if type(now) ~= "table" then return nil end
          return (now[slot] and now[slot].count or 0) ~= item.n and "same" or "distinct"
        end
      end
    end
  end)
  if verdict == "same" then
    self:update(b, function() self.cfg.alias[b.name] = a.name end)
    self.changed()
  elseif verdict == "distinct" then
    self.cfg.distinct[a.name .. "|" .. b.name] = true
    self.changed()
  else
    -- Undecided: count it once rather than promise items that may not exist.
    self:update(b, function() b.unsure = true end)
    self.warnings.alias = b.name .. " looks identical to " .. a.name .. "; counted once (set its role to storage if it is separate)"
  end
end

--- Give a block a role. "auto" returns it to the default.
function S:setRole(name, role)
  self.cfg.roles[name] = role ~= "auto" and role or nil
  self.changed()
  self:discover()
end

--- Higher priority storage is filled first and emptied last.
function S:setPriority(name, n)
  self.cfg.prio[name] = n ~= 0 and n or nil
  self.changed()
end

--- Restricted storage is counted apart. Nothing in CSN touches it: no job, no machine, no sorting.
--- Only whoever may use protected things can have something sent from there.
function S:restrict(name, on)
  local inv = self.invs[name]
  local function flip() self.cfg.vault[name] = on or nil end
  if inv then self:locked(function() self:update(inv, flip) end) else flip() end
  self.changed()
end

--- Blocks that belong to a machine; never treated as storage, even before it reports in.
function S:claim(names)
  self.claimed = names
  self:discover()
end

function S:withRole(role, vault)
  local out = {}
  for _, inv in pairs(self.invs) do
    if inv.role == role and inv.online and (role ~= "storage" or (self.cfg.vault[inv.name] or false) == (vault or false)) then out[#out + 1] = inv end
  end
  local prio = self.cfg.prio
  table.sort(out, function(a, b)
    local pa, pb = prio[a.name] or 0, prio[b.name] or 0
    if pa ~= pb then return pa > pb end
    return a.name < b.name
  end)
  return out
end

-- ------------------------------------------------------------- moving
-- These assume the caller holds the lock.

local function has(inv, key)
  for _, s in pairs(inv.slots) do if s.k == key then return true end end
  return false
end

-- Statistics: what goes to a machine is used, what comes from one is made, and what comes back
-- from where it was just put was never used at all.
function S:book(block, key, n, back)
  if n <= 0 or not self.ledger then return end
  local role = self.invs[block] and self.invs[block].role
  if role == "deposit" or role == "output" or role == "station" then return self.ledger(back and "put" or "sent", key, n) end
  local lent = self.lent[block] or {}
  self.lent[block] = lent
  if not back then
    lent[key] = (lent[key] or 0) + n
    return self.ledger("used", key, n)
  end
  local again = math.min(lent[key] or 0, n)
  if again > 0 then lent[key] = lent[key] - again self.ledger("used", key, -again) end
  if n > again then self.ledger("made", key, n - again) end
end

--- Move up to n of key out of storage. Returns how many moved and why it stopped.
--- Reads each chest again first, so a stale count never moves the wrong item.
function S:extract(key, n, to, toSlot, vault)
  local moved, why = self:takeOut(key, n, to, toSlot, vault)
  self:book(to, key, moved)
  return moved, why
end

function S:takeOut(key, n, to, toSlot, vault)
  if self.nets and self.nets:far(to) then return self:takeAcross(key, n, to, toSlot, vault) end
  local fluid = key:sub(1, 1) == "~"
  local left = n
  local from = self:withRole("storage", vault)
  for at = #from, 1, -1 do -- lowest priority first
    local inv = from[at]
    if left <= 0 then break end
    if inv.counted and has(inv, key) and self:look(inv, true) then
      local order = {}
      for i, s in pairs(inv.slots) do
        if s.k == key then order[#order + 1] = i end
      end
      table.sort(order, function(a, b) return tostring(a) > tostring(b) end)
      for _, i in ipairs(order) do
        if left <= 0 then break end
        local want = math.min(left, inv.slots[i].n)
        inv.version = inv.version + 1
        local moved, err
        if fluid then
          moved, err = self:call(inv.name, "pushFluid", to, want, key:sub(2))
        else
          moved, err = self:call(inv.name, "pushItems", to, i, want, toSlot)
        end
        inv.version = inv.version + 1 -- a look that overlapped the move is void
        if not moved then
          self:look(inv)
          return n - left, err or "disconnected"
        end
        left = left - moved
        self:update(inv, function()
          local s = inv.slots[i]
          s.n = s.n - moved
          if s.n <= 0 then inv.slots[i] = nil end
        end)
        if moved < want then
          self:look(inv)
          return n - left, "target full"
        end
      end
    end
  end
  return n - left, left > 0 and "not enough" or nil
end

--- Load several things in one game tick. A basin starts on whatever it holds, so a recipe that
--- needs only some of the ingredients must never see them alone. Looks first, then moves all at once.
--- parts = { { k=, n=, to=, slot= } }. Returns how much of each part moved, and why one fell short.
function S:pour(parts)
  if self.nets and parts[1] and self.nets:far(parts[1].to) then return self:pourAcross(parts) end
  local from, seen, plan, got, why = self:withRole("storage"), {}, {}, {}, nil
  -- Look at every chest that is needed at the same time: one game tick instead of one for each.
  local need, looks, taken = {}, {}, {}
  for _, part in ipairs(parts) do need[part.k] = (need[part.k] or 0) + part.n end
  for at = #from, 1, -1 do
    local inv, use = from[at], false
    for _, s in pairs(inv.counted and inv.slots or {}) do
      if (need[s.k] or 0) > 0 then need[s.k], use = need[s.k] - s.n, true end
    end
    if use then looks[#looks + 1] = function() seen[inv] = self:look(inv, true) end end
  end
  for i = 1, #looks, BATCH do parallel.waitForAll(table.unpack(looks, i, math.min(i + BATCH - 1, #looks))) end
  for p, part in ipairs(parts) do
    got[p] = 0
    local left = part.n
    for at = #from, 1, -1 do
      local inv = from[at]
      if left > 0 and inv.counted and has(inv, part.k) then
        if seen[inv] == nil then seen[inv] = self:look(inv, true) end
        taken[inv] = taken[inv] or {}
        for i, s in pairs(seen[inv] and inv.slots or {}) do
          local n = s.k == part.k and math.min(left, s.n - (taken[inv][i] or 0)) or 0
          if n > 0 then
            left, taken[inv][i] = left - n, (taken[inv][i] or 0) + n
            plan[#plan + 1] = { p = p, inv = inv, i = i, n = n }
          end
        end
      end
    end
    if left > 0 then why = "not enough" end
  end
  if why then return got, why end
  local fns = {}
  for _, m in ipairs(plan) do
    m.inv.version = m.inv.version + 1
    fns[#fns + 1] = function()
      local part, moved, err = parts[m.p], nil, nil
      if part.k:sub(1, 1) == "~" then moved, err = self:call(m.inv.name, "pushFluid", part.to, m.n, part.k:sub(2))
      else moved, err = self:call(m.inv.name, "pushItems", part.to, m.i, m.n, part.slot) end
      m.inv.version = m.inv.version + 1
      if not moved then why = why or err or "disconnected" return end
      if moved < m.n then why = why or "target full" end
      got[m.p] = got[m.p] + moved
      self:update(m.inv, function()
        local s = m.inv.slots[m.i]
        if s then s.n = s.n - moved if s.n <= 0 then m.inv.slots[m.i] = nil end end
      end)
    end
  end
  for i = 1, #fns, BATCH do parallel.waitForAll(table.unpack(fns, i, math.min(i + BATCH - 1, #fns))) end
  for p, part in ipairs(parts) do self:book(part.to, part.k, got[p]) end
  return got, why
end

--- Move n of key from another block's slot into storage. Returns how many moved.
function S:insert(from, slot, key, n)
  local moved = self:putAway(from, slot, key, n)
  self:book(from, key, moved, true)
  return moved
end

function S:putAway(from, slot, key, n)
  if self.nets and self.nets:far(from) then return self:putAcross(from, slot, key, n) end
  local fluid = key:sub(1, 1) == "~"
  local first, second = {}, {}
  for _, inv in ipairs(self:withRole("storage")) do
    if inv.counted and (fluid and inv.fluids or not fluid and inv.items) then
      if (self.cfg.prio[inv.name] or 0) > 0 and not fluid then first[#first + 1] = inv
      elseif has(inv, key) then first[#first + 1] = inv
      elseif not (fluid and next(inv.slots)) then second[#second + 1] = inv end
    end
  end
  local left = n
  for _, group in ipairs({ first, second }) do
    for _, inv in ipairs(group) do
      if left <= 0 then return n end
      -- A chest found full is skipped until it is looked at again.
      if inv.full ~= key then
        inv.version = inv.version + 1
        local moved
        if fluid then
          moved = self:call(inv.name, "pullFluid", from, left, key:sub(2))
        else
          moved = self:call(inv.name, "pullItems", from, slot, left)
        end
        inv.version = inv.version + 1
        if (moved or 0) > 0 then
          local short = moved < left
          left = left - moved
          self:look(inv, { key, moved })
          if short and fluid then self:learn(inv) end
        elseif moved then
          inv.full = key
          if fluid then self:learn(inv) end
        end
      end
    end
  end
  return n - left
end

-- ------------------------------------------------------------- from one cable to another
-- Goods cross in two steps, through a link: a chest or tank that has a modem of both cables. What is
-- in a link belongs to the storage. Whatever interrupts a crossing, it is put away again before the
-- link is used for anything else, so nothing is lost and nothing arrives twice.

--- Put away what is in a link. False when something is left or it cannot be reached.
function S:clearLink(link)
  local fluids = self.nets.modem.hasTypeRemote(link.a, "fluid_storage")
  local list, reached = fluids and self:call(link.a, "tanks") or not fluids and self:call(link.a, "list"), true
  if type(list) ~= "table" then return false end
  for i, s in pairs(list) do
    local k, n = fluids and s.name and "~" .. s.name or not fluids and S.key(s), fluids and s.amount or s.count
    if k and n > 0 and self:putAway(link.a, not fluids and i or nil, k, n) < n then reached = false end
  end
  return reached
end
function S:findLink(name, fluid, used)
  local why = "no link between the cables is set up for " .. (fluid and "fluids" or "items")
  for _, l in ipairs(self.nets:links(self.nets:of(name))) do
    local modem = self.nets.modem
    if not (used and used[l]) and not l.busy then
      if not modem.isPresentRemote(l.a) or not modem.isPresentRemote(l.b) then why = "the link " .. l.a .. " is not there"
      elseif modem.hasTypeRemote(l.a, "fluid_storage") == fluid then
        if self:clearLink(l) then return l end
        why = "the link " .. l.a .. " cannot be emptied"
      end
    end
  end
  return nil, why
end
--- From the far side of a link on to where it belongs.
function S:passOn(link, key, n, to, toSlot)
  if key:sub(1, 1) == "~" then return self:call(link.b, "pushFluid", to, n, key:sub(2)) or 0 end
  local left = n
  for i, s in pairs(self:call(link.b, "list") or {}) do
    if left > 0 and S.key(s) == key then
      local want = math.min(left, s.count)
      local moved = self:call(link.b, "pushItems", to, i, want, toSlot) or 0
      left = left - moved
      if moved < want then break end
    end
  end
  return n - left
end
function S:takeAcross(key, n, to, toSlot, vault)
  local done = 0
  while done < n do
    local link, why = self:findLink(to, key:sub(1, 1) == "~")
    if not link then return done, why end
    local moved, short = self:takeOut(key, n - done, link.a, nil, vault)
    local passed = moved > 0 and self:passOn(link, key, moved, to, toSlot) or 0
    done = done + passed
    if passed < moved then self:clearLink(link) return done, "target full" end
    if short and short ~= "target full" or moved == 0 then return done, short end
  end
  return done
end
--- Everything is brought to the far side first, and then loaded in one tick.
function S:pourAcross(parts)
  local got, used, plan, why, items = {}, {}, {}, nil, nil
  for p, part in ipairs(parts) do
    got[p] = 0
    local fluid = part.k:sub(1, 1) == "~"
    if not why and part.n > 0 then
      local link = not fluid and items
      if not link then
        link, why = self:findLink(part.to, fluid, used)
        if link then used[link] = true if not fluid then items = link end end
      end
      if link then
        local moved, short = self:takeOut(part.k, part.n, link.a)
        if moved < part.n then why = short or "not enough" end
        plan[p] = link
      end
    end
  end
  if not why then
    local fns, taken = {}, {}
    for p, part in ipairs(parts) do
      local link, left = plan[p], part.n
      local function push(i, n)
        fns[#fns + 1] = function()
          local moved, err
          if i then moved, err = self:call(link.b, "pushItems", part.to, i, n, part.slot)
          else moved, err = self:call(link.b, "pushFluid", part.to, n, part.k:sub(2)) end
          got[p] = got[p] + (moved or 0)
          if not moved then why = why or err or "disconnected" elseif moved < n then why = why or "target full" end
        end
      end
      if link and part.k:sub(1, 1) == "~" then push(nil, part.n)
      elseif link then
        for i, s in pairs(self:call(link.b, "list") or {}) do
          local n = S.key(s) == part.k and math.min(left, s.count - (taken[i] or 0)) or 0
          if n > 0 then left, taken[i] = left - n, (taken[i] or 0) + n push(i, n) end
        end
        if left > 0 then why = why or "disconnected" end
      end
    end
    for i = 1, #fns, BATCH do parallel.waitForAll(table.unpack(fns, i, math.min(i + BATCH - 1, #fns))) end
  end
  if why then for l in pairs(used) do self:clearLink(l) end end
  for p, part in ipairs(parts) do self:book(part.to, part.k, got[p]) end
  return got, why
end
function S:putAcross(from, slot, key, n)
  local fluid, done = key:sub(1, 1) == "~", 0
  while done < n do
    local link = self:findLink(from, fluid)
    if not link then return done end
    local moved
    if fluid then moved = self:call(from, "pushFluid", link.b, n - done, key:sub(2))
    else moved = self:call(from, "pushItems", link.b, slot, n - done) end
    if not moved or moved <= 0 then return done end
    done = done + moved -- it is ours from here on, also when the storage has no room for it yet
    if not self:clearLink(link) then return done end
  end
  return done
end
--- What an interruption left in a link.
function S:sweepLinks()
  if not self.nets or self.cfg.stopped then return end
  self.warnings.link = nil
  for _, l in ipairs(self.nets.cfg.links) do
    self:locked(function() if not self:clearLink(l) then self.warnings.link = "The link " .. l.a .. " cannot be emptied or reached" end end)
  end
end

--- Empty a block into storage; only(key, slot, isFluid) can limit what is taken.
--- Returns what moved as { [key] = n }, and whether anything wanted is still inside.
function S:drain(name, only)
  local got, stuck = {}, false
  local list, tanks = self:call(name, "list"), self:call(name, "tanks")
  if type(list) ~= "table" and type(tanks) ~= "table" then return nil, true end
  for i, item in pairs(type(list) == "table" and list or {}) do
    local k = S.key(item)
    if not only or only(k, i, false) then
      local moved = self:insert(name, i, k, item.count)
      if moved > 0 then got[k] = (got[k] or 0) + moved end
      if moved < item.count then stuck = true end
    end
  end
  for i, t in pairs(type(tanks) == "table" and tanks or {}) do
    local k = t.name and "~" .. t.name
    if k and t.amount > 0 and (not only or only(k, i, true)) then
      local moved = self:insert(name, nil, k, t.amount)
      if moved > 0 then got[k] = (got[k] or 0) + moved end
      if moved < t.amount then stuck = true end
    end
  end
  return got, stuck
end

--- Put everything in the deposit chests away.
function S:sweepDeposits()
  if self.cfg.stopped or self.cfg.shut then return end
  self.warnings.full = nil
  for _, inv in ipairs(self:withRole("deposit")) do
    if self:look(inv) and next(inv.slots) then
      self:locked(function()
        local _, stuck = self:drain(inv.name)
        if stuck and inv.online then self.warnings.full = "Storage is full: " .. inv.name .. " cannot be emptied" end
        inv.version = inv.version + 1
        self:look(inv)
      end)
    end
  end
end

--- Send items or fluid to the shared output blocks, or to one collection point. Returns how many
--- arrived and why not all.
function S:deliver(key, n, vault, station)
  local fluid = key:sub(1, 1) == "~"
  local sent, why = 0, station and "The collection point cannot be reached, or does not take that" or "No output " .. (fluid and "tank" or "chest") .. " is set up"
  return self:locked(function()
    for _, inv in ipairs(self:outlets(station)) do
      if sent < n and (fluid and inv.fluids or not fluid and inv.items) then
        local moved
        moved, why = self:extract(key, n - sent, inv.name, nil, vault)
        sent = sent + moved
      end
    end
    return sent, sent < n and why or nil
  end)
end

--- Where things are handed out: a collection point, or the shared output blocks.
function S:outlets(station)
  if not station then return self:withRole("output") end
  local inv = self.invs[station]
  return inv and inv.role == "station" and inv.online and { inv } or {}
end

--- How many of an item fit in one slot (nil until one has been seen in storage).
function S:maxStack(key)
  if self.stacks[key] then return self.stacks[key] end
  local d = self:detail(key)
  if d and d.maxCount then self.stacks[key] = d.maxCount return d.maxCount end
end

--- How often a used tool can still be used. Another wear is another key, so this never changes.
function S:usesLeft(key)
  if self.uses[key] == nil then
    local d = self:detail(key)
    if not d then return 1 end
    self.uses[key] = type(d.damage) == "number" and type(d.maxDamage) == "number" and math.max(1, d.maxDamage - d.damage) or 1
  end
  return self.uses[key]
end

function S:detail(key)
  for _, inv in pairs(self.invs) do
    if inv.counted == self.live then
      for i, s in pairs(inv.slots) do
        if s.k == key and type(i) == "number" then
          local d = self:call(inv.name, "getItemDetail", i)
          if type(d) == "table" and S.key(d) == key then return d end
        end
      end
    end
  end
end

return S
