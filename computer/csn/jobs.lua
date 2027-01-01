-- Crafting jobs. Every change of state is saved before the action it describes, and after a
-- restart nothing is assumed: workers are asked what they did and leftovers are put back.
--
-- Turtle task:   load -> craft -> unload        Machine task:  load -> run -> (settle)
-- (a machine task that was running during a restart also settles once the machine goes quiet)
-- "settle" = unsure what the machine used: wait until it is still, collect, plan again.
local U = require("csn.util")
local plan = require("csn.plan")
local bench = require("csn.bench")
local kinds = require("csn.kinds")

local J = {}
J.__index = J
local PATH = "/csn/state/jobs"
local SETTLE, QUIET, STALL, RETRY = 15, 60, 180, 20

--- workers: { [name] = { role=, cfg=, seen=, ready=, used= } } kept by the controller.
function J.new(store, net, recipes, workers)
  local self = setmetatable({ store = store, net = net, recipes = recipes, workers = workers, held = {}, wants = {}, gauges = {}, filling = {}, was = {}, waiting = {}, rest = {}, asked = {}, mark = setmetatable({}, { __mode = "k" }), polled = setmetatable({}, { __mode = "k" }) }, J)
  local state, damaged = U.load(PATH)
  if damaged then
    self.warning = "The job list was damaged and has been set aside. Unfinished items will be returned to storage."
    pcall(fs.delete, PATH .. ".bad")
    pcall(fs.move, PATH, PATH .. ".bad")
  end
  -- The epoch keeps task numbers unique even if this file is lost.
  self.state = state or { epoch = os.epoch("utc"), last = 0, jobs = {}, stacks = {}, batch = {} }
  store.stacks = self.state.stacks
  self:recover()
  return self
end

function J:save()
  local held = {}
  for _, j in ipairs(self.state.jobs) do
    for k, n in pairs(j.res) do if n > 0 then held[k] = (held[k] or 0) + n end end
    for _, t in ipairs(j.tasks) do for k, n in pairs(t.hold or {}) do held[k] = (held[k] or 0) + n end end
  end
  for _, o in ipairs(self:orders()) do held[o.key] = (held[o.key] or 0) + o.n end
  self.held = held
  local ok, err = U.save(PATH, self.state)
  self.halted = not ok and ("Cannot save jobs: " .. tostring(err)) or nil
  return ok
end

-- ------------------------------------------------------------- orders waiting to be collected
-- What was made for somebody with a collection point stays in the storage, set aside, until they say
-- that they are there. Order and job are in one file, so it is always exactly one of the two.

function J:orders() self.state.orders = self.state.orders or {} return self.state.orders end
function J:order(id) for i, o in ipairs(self:orders()) do if o.id == id then return o, i end end end
function J:keep(job)
  table.insert(self:orders(), { id = job.id, key = job.key, n = job.collect, by = job.by, station = job.station, at = os.epoch("utc"), paid = job.paid })
end
--- Bring it to this collection point now. Goes on after a restart like any job.
function J:bring(o, station)
  local _, i = self:order(o.id)
  if not i then return nil, "That order is gone" end
  if o.unsure then return nil, "It is from a backup. Somebody who may stop jobs has to confirm it first" end
  local job = { id = o.id, key = o.key, count = 0, made = 0, steps = {}, res = { [o.key] = o.n }, tasks = {}, state = "run", prio = 15, collect = o.n, by = o.by, station = station }
  table.remove(self:orders(), i)
  table.insert(self.state.jobs, job)
  if not self:save() then
    self:remove(job)
    table.insert(self:orders(), i, o)
    return nil, self.halted
  end
  return job
end
--- Not wanted any more: it is ordinary stock again. It never left the storage.
function J:giveBack(o)
  local _, i = self:order(o.id)
  if not i then return nil, "That order is gone" end
  table.remove(self:orders(), i)
  if not self:save() then table.insert(self:orders(), i, o) return nil, self.halted end
  return true
end
function J:expire(days)
  for _, o in ipairs(U.copy(self:orders())) do
    if os.epoch("utc") - o.at > days * 86400000 and self:giveBack(o) then self:event("info", "Not collected in " .. days .. " days, back in stock: " .. U.count(o.n) .. " " .. U.pretty(o.key) .. " of " .. tostring(o.by)) end
  end
end

function J:recover()
  for _, j in ipairs(self.state.jobs) do
    for _, t in ipairs(j.tasks) do
      -- A bench is looked at to see where it was. Only "load" is unclear: clear it and start over.
      if t.bench then
        if t.state == "load" then t.state, t.phase = "bench", "clear" end
        t.stuckAt, t.fedAt, t.lost, t.again = nil, 0, nil, nil
      elseif t.state == "load" then t.state = t.turtle and "unload" or "settle" end
      -- A product may have been stored just before the crash without being counted.
      if t.state == "run" then t.unsure = true end
      t.still, t.lastMove, t.coldAt = nil, nil, nil
    end
  end
  self:save()
end

--- Amount nobody has reserved.
function J:free(key) return math.max(0, self.store:count(key) - (self.held[key] or 0) - self:floor(key)) end
--- What must always stay in the storage, whoever asks.
function J:floor(key) return ((self.store.cfg.rules or {})[key] or {}).floor or 0 end

-- ------------------------------------------------------------- planning

local RANK = { heated = 1, superheated = 2 }

-- Can this machine carry out x, a recipe summary or a planned step?
local function machineFor(w, x, stack)
  local c = w.cfg
  if w.role ~= "machine" or not c or w.conflict then return false end
  if x.heat and (RANK[c.heat] or 0) < (RANK[x.heat] or 9) then return false end
  if c.stations then
    return bench.fits(c, x.work) and (not c.only or c.only == x.main)
  end
  if x.mode and c.mode ~= x.mode then return false end
  if c.only and c.only ~= x.main then return false end
  if x.m == "create:sequenced_assembly" and not c.only then return false end
  local d = kinds.direct(c)
  if d and (not x.ins or kinds.room(d, x.ins, stack) < 1) then return false end
  -- What goes in may also come out: only sound when those are different blocks or slots.
  if x.overlap and not (d and d.outs) then
    local ins = {}
    for _, n in ipairs({ c.input or false, c.fluidIn or false }) do if n then ins[n] = true end end
    for _, n in ipairs(U.blocks(c, false)) do if ins[n] then return false end end
  end
  if x.m == "create:mechanical_crafting"
    and not (c.grid and x.wide and #c.grid >= x.high and #c.grid[1] >= x.wide) then return false end
  for _, have in ipairs(c.m) do if have == x.m then return true end end
  return false
end

-- A department may be limited to certain machines.
function J:mayUse(job, name) return not self.guard or not job or not job.dept or self.guard:mayWork(job, name) end

--- Can something here carry out this recipe? Otherwise false and the reason.
function J:can(r, job)
  if r.jei then return false, "only known from JEI, not run automatically" end
  if r.m == "crafting" then
    if not r.turtle then return false, r.note and "special crafting, make it by hand (the result takes data from its ingredients)" or "special crafting, make it by hand" end
    for n, w in pairs(self.workers) do if w.role == "turtle" and self:mayUse(job, n) then return true end end
    return false, "needs a crafting turtle"
  end
  if r.note then return false, r.note == "needs a tool" and "done by hand on a cutting board" or r.note end
  local ins, main = {}, r.o[1]
  for _, i in ipairs(r["in"]) do
    if i.n <= 0 then return false, "amounts are unknown" end
    for _, k in ipairs(i.f and { "~" .. i.f } or i.i and { i.i } or r.groups[i.g].items) do ins[k] = true end
  end
  main = main.f and "~" .. main.f or main.i
  if ins[main] then return false, "makes what it uses" end
  r.overlap = nil
  for _, o in ipairs(r.o) do if ins[o.f and "~" .. o.f or o.i] then r.overlap = true end end
  local list = {}
  for n, i in ipairs(r["in"]) do list[n] = { k = i.f and "~" .. i.f or i.i or r.groups[i.g].items[1], n = i.n } end
  local x = { ins = list, work = bench.ops(r), m = r.m, heat = r.heat, mode = r.mode, main = main, overlap = r.overlap,
    wide = r.grid and #r.grid[1], high = r.grid and #r.grid }
  local stack, small = function(k) return self.store.stacks[k] end, nil
  for n, w in pairs(self.workers) do
    if machineFor(w, x, stack) and self:mayUse(job, n) then return true end
    if w.cfg and w.cfg.direct and w.cfg.m[1] == r.m then small = true end
  end
  if small then return false, "the machine set up for it cannot do this one (too much at once, heat or mode)" end
  return false, "no machine set up for it: " .. (r.heat and r.heat .. " " or "") .. kinds.short(r.m)
end

-- What automatic work must leave alone: the minimum of anything at least as important.
function J:spared(key, job)
  local cfg = self.store.cfg
  local least = cfg.stock and cfg.stock[key]
  if not least or key == job.key then return 0 end
  return (((cfg.rules or {})[key] or {}).prio or 0) >= (job.prio or 0) and least or 0
end

--- job: { key=, auto=, prio= } when it matters whom the plan is for.
function J:plan(key, count, own, job)
  return plan.plan({
    make = function(name, isFluid) return self.recipes:make(name, isFluid and "fluid" or "item") end,
    free = function(k)
      local mine = own and own[k] or 0
      -- Counted, not remembered: somebody may have taken reserved items out by hand.
      local n = math.max(0, self.store:count(k) - (self.held[k] or 0) + mine)
      if self:floor(k) > 0 then n = math.max(math.min(n, mine), n - self:floor(k)) end
      if job and job.auto then n = math.max(math.min(n, mine), n - self:spared(k, job)) end
      -- What this person may not use does not exist for their job, also when it is planned again.
      if self.guard and self.guard:hidden(k, job) then n = math.min(n, mine) end
      return math.max(0, n)
    end,
    can = function(r) return self:can(r, job) end,
    worn = function(name) return self:worn(name, job) end,
  }, key, count)
end

-- Tools that a deployer keeps in its hand. A used one has data of its own, so it is another item to
-- ComputerCraft: every one of those is good for at least one more use.
function J:started(name)
  local out = {}
  for k in pairs(self.store.live) do if k:sub(1, #name + 1) == name .. "#" then out[#out + 1] = k end end
  return out
end
function J:worn(name, job)
  local uses, some, best = 0, false, nil
  for _, k in ipairs(self:started(name)) do
    if self:free(k) > 0 and not (self.guard and self.guard:hidden(k, job)) then
      uses, some, best = uses + self:free(k) * self.store:usesLeft(k), true, best and best < k and best or k
    end
  end
  return uses, some or self:free(name) > 0 and not (self.guard and self.guard:hidden(name, job)), best
end
--- The tool to use for this operation: what the job set aside, or what nobody needs. Started ones first
--- when it wears out, whole ones first when it does not (the other may be somebody's enchanted axe).
function J:toolFor(job, op)
  local function whole()
    for _, k in ipairs(op.tool) do
      if self.store:count(k) > 0 and ((job.res[k] or 0) > 0 or self:free(k) > 0 and not (self.guard and self.guard:hidden(k, job))) then return k end
    end
  end
  local function started()
    for _, k in ipairs(op.tool) do local _, _, best = self:worn(k, job) if best then return best end end
  end
  if op.uses then return started() or whole() end
  return whole() or started()
end

-- What a plan leaves over in the end: { [key] = n }.
local function surplus(p)
  local net = {}
  for _, s in ipairs(p.steps) do
    for _, o in ipairs(s.outs) do net[o.k] = (net[o.k] or 0) + o.n * (s.luck and o == s.outs[1] and s.chance or 1) * s.runs end
    for _, i in ipairs(s.ins) do net[i.k] = (net[i.k] or 0) - i.n * s.runs end
  end
  for k, n in pairs(p.use) do net[k] = (net[k] or 0) + n end
  return net
end

--- By-products above their limit and products there is no room for. Returns a list of reasons.
function J:overflow(p)
  local out, slots, rules = {}, 0, self.store.cfg.rules or {}
  local net = surplus(p)
  for k, n in pairs(net) do
    if n > 0.5 then
      local most = (rules[k] or {}).max
      if k ~= p.key and most and self.store:count(k) + n > most then
        out[#out + 1] = "Would exceed the limit of " .. U.pretty(k)
      end
      if k:sub(1, 1) == "~" then
        local room, _, sure = self.store:fluidRoom(k)
        if sure and room < n then out[#out + 1] = "No tank room for " .. U.count(n) .. " mB " .. U.pretty(k) end
      else slots = slots + math.ceil(n / (self.store.stacks[k] or 64)) end
    end
  end
  local all, left = self.store:slotsLeft()
  if all > 0 and slots > left then out[#out + 1] = "The storage is almost full" end
  table.sort(out)
  return out
end

--- Is there a machine with power for every step? Otherwise false and why.
function J:powered(p)
  for _, s in ipairs(p.steps) do
    local why
    for _, w in pairs(self.workers) do
      if s.m ~= "crafting" and machineFor(w, s) then
        if not w.off then why = nil break end
        why = "No power, " .. w.off
      end
    end
    if why then return false, why end
  end
  return true
end

--- Start crafting. Returns the job, or nil, reason, plan.
--- opts.auto = started by CSN itself, opts.prio = higher goes first (people 10, automatic 0-9),
--- opts.collect = put this many in the output chest at the end, taking what is there already.
--- opts.by = whose job it is, opts.open = it may use protected things,
--- opts.station = the collection point it is for, opts.hold = keep it in the storage until asked for.
function J:start(key, count, opts)
  opts = opts or {}
  if self.closing then return nil, "CSN is restarting" end
  if self.guard and self.guard:held() then return nil, "Lockdown: no new jobs" end
  local closed = opts.auto and ((self.store.cfg.rules or {})[key] or {}).closed or nil
  local have = opts.collect and math.max(0, opts.collect - count) or 0
  local p, err
  if opts.collect and count <= 0 then p = { key = key, steps = {}, use = {}, missing = {} }
  else
    p, err = self:plan(key, count, have > 0 and { [key] = -have } or nil, { key = key, auto = opts.auto, prio = opts.prio, by = opts.by, open = opts.open, closed = closed, dept = opts.dept })
    if not p then return nil, err end
    if p.tooBig then return nil, "This is too complicated to plan in one go", p end
    if next(p.missing) or #p.steps == 0 then return nil, "Missing ingredients", p end
  end
  if opts.auto then
    local ok, why = self:powered(p)
    if not ok then return nil, why end
    why = self:overflow(p)[1]
    if why then return nil, why end
  end
  if have > 0 then p.use[key] = (p.use[key] or 0) + have end
  if self.guard and opts.by then
    local uses = U.copy(p.use)
    if have > 0 then uses[key] = uses[key] - have end -- weighed already by whoever asked
    if (uses[key] or 1) <= 0 then uses[key] = nil end
    local ok, why, ask = self.guard:judge(opts, uses)
    if not ok then return nil, why, p, ask end
  end
  -- Planning can take a while; make sure nobody took the ingredients meanwhile.
  for k, n in pairs(p.use) do
    if self:free(k) < n then return nil, "Stock changed, please try again", p end
  end
  self.state.last = self.state.last + 1
  local job = { id = self.state.last, key = key, count = count, made = 0,
    steps = p.steps, res = p.use, tasks = {}, state = "run", auto = opts.auto, prio = opts.prio or (opts.auto and 0 or 10), collect = opts.collect,
    by = opts.by, open = opts.open, closed = closed, station = opts.station, hold = opts.hold, dept = opts.dept, spent = opts.spent }
  table.insert(self.state.jobs, job)
  if not self:save() then
    table.remove(self.state.jobs)
    self.held = {}
    return nil, self.halted
  end
  if not opts.auto then self:event("info", (opts.by and opts.by .. " started: " or "Started: ") .. U.count(opts.collect or count) .. " " .. U.pretty(key)) end
  return job
end

--- Bring something to the output chest, crafting what is missing first. Returns like start.
function J:fetch(key, n, opts)
  opts = opts or {}
  opts.collect = n
  return self:start(key, math.max(0, n - self:free(key)), opts)
end

function J:event(level, text, private) if self.stats then self.stats:event(level, text, private) end end

-- How much of something lies where it is handed out. nil = that cannot be reached.
function J:inOutput(key, station)
  local fluid, n = key:sub(1, 1) == "~", nil
  for _, inv in ipairs(self.store:outlets(station)) do
    if fluid and inv.fluids or not fluid and inv.items then
      local list = self.store:call(inv.name, fluid and "tanks" or "list")
      if type(list) ~= "table" then return nil end
      n = n or 0
      for _, s in pairs(list) do
        if fluid then n = n + ("~" .. tostring(s.name) == key and s.amount or 0)
        elseif self.store.key(s) == key then n = n + s.count end
      end
    end
  end
  return n
end

-- The last part of a job that is to be collected. Returns true when everything has been handed
-- over. After a restart in the middle the output chest shows how far it got.
function J:handOver(job)
  local key, left = job.key, job.collect - (job.handed or 0)
  if left <= 0 then return true end
  if job.retryAt and os.clock() < job.retryAt and job.retryAt - os.clock() < RETRY then return false end
  local there = self:inOutput(key, job.station)
  local function got(n)
    job.handed, job.sending = (job.handed or 0) + n, nil
    job.res[key] = (job.res[key] or 0) > n and job.res[key] - n or nil
    self:save()
  end
  job.retryAt = os.clock() + 5
  if not there then job.note = job.station and "The collection point cannot be reached" or "No output " .. (key:sub(1, 1) == "~" and "tank" or "chest") .. " can be reached" return false end
  if job.sending then got(math.max(0, math.min(left, there - job.sending))) job.retryAt = nil return false end
  job.sending = there
  if not self:save() then return false end
  local sent, why = self.store:deliver(key, left, nil, job.station)
  got(sent)
  if sent >= left then return true end
  job.note = why == "target full" and "Ready, but the " .. (job.station and "collection point" or "output chest") .. " is full" or "Ready, but " .. tostring(why)
  if not job.full then job.full = true self:event("bad", U.pretty(key) .. ": " .. job.note:lower()) end
  return false
end

--- First call: finish what is in the machines, then stop. Second call: stop now; anything
--- still inside a worker is collected when that worker is next seen.
function J:cancel(job)
  if job.cancel or #job.tasks == 0 then
    for _, t in ipairs(job.tasks) do
      if not t.turtle then self:sweepLater(t.w) end
    end
    self:remove(job)
  else
    job.cancel = true
  end
  self:save()
end

function J:resume(job)
  job.state, job.note, job.fails, job.retryAt = "run", nil, 0, nil
  for _, t in ipairs(job.tasks) do t.lastMove, t.stuckAt = nil, nil end
  self:save()
end

function J:remove(job)
  job.gone = true
  for i, j in ipairs(self.state.jobs) do if j == job then table.remove(self.state.jobs, i) end end
end

-- ------------------------------------------------------------- finishing a task

local function add(t, k, n) local v = (t[k] or 0) + n t[k] = v > 0 and v or nil end

-- What the rest of this job will still need of an item.
local demand
function J.demand(job, key) return demand(job, key) end
function demand(job, key)
  local n = key == job.key and job.collect or 0
  for _, s in ipairs(job.steps) do
    for _, i in ipairs(s.ins) do if i.k == key then n = n + i.n * (s.runs - s.done) end end
    if s.tools and s.tools.k == key and s.done < s.runs then n = n + math.ceil(s.tools.n * (s.runs - s.done) / s.runs) end
  end
  for _, t in ipairs(job.tasks) do
    for _, i in ipairs(t.taken and job.steps[t.step].ins or {}) do
      if i.k == key then n = n - i.n * t.runs end
    end
  end
  return n
end

function J:finish(job, task, made)
  local step = job.steps[task.step]
  for i, t in ipairs(job.tasks) do if t == task then table.remove(job.tasks, i) break end end
  if made then
    step.done = step.done + task.runs
    for _, o in ipairs(step.outs) do
      local n = o.n * task.runs
      if o.k == job.key then job.made = job.made + n end
      local keep = math.min(n, demand(job, o.k) - (job.res[o.k] or 0))
      if keep > 0 then add(job.res, o.k, keep) end
    end
    job.fails = 0
  elseif task.taken then
    for _, i in ipairs(step.ins) do add(job.res, i.k, i.n * task.runs) end
  end
  self:settled(task.w)
  self:save()
end

-- Nothing that was put into this worker will come back any more (only matters for statistics).
function J:settled(name)
  local w = self.workers[name]
  self.store.lent[name] = nil
  for _, b in ipairs(w and w.cfg and U.blocks(w.cfg) or {}) do self.store.lent[b] = nil end
end

function J:failed(job, why, replan)
  job.fails = (job.fails or 0) + 1
  job.note = why
  job.retryAt = os.clock() + 5
  if replan then job.replan = true end
  if job.fails >= 4 then job.state = "paused" end
end

-- All ingredients in one go. Returns what went wrong, or nil.
function J:fill(parts)
  local got, why = self.store:pour(parts)
  for n, p in ipairs(parts) do
    if got[n] < p.n then return "Could not load " .. U.pretty(p.k) .. ": " .. tostring(why) end
  end
end

-- ------------------------------------------------------------- turtles

function J:turtleTask(job, t)
  local step, store = job.steps[t.step], self.store
  if t.state == "load" then
    local short
    local parts = {}
    for _, i in ipairs(step.ins) do for _, cell in ipairs(i.cells) do parts[#parts + 1] = { k = i.k, n = t.runs, to = t.w, slot = cell } end end
    self.workers[t.w].clean = nil
    store:locked(function() short = self:fill(parts) end)
    if short then
      t.state = "unload"
      self:failed(job, short, true)
    else
      for _, i in ipairs(step.ins) do add(job.res, i.k, -i.n * t.runs) end
      t.taken, t.state = true, "craft"
    end
    if not self:save() then return end
  end
  if t.state == "craft" then
    local slots = {}
    for _, i in ipairs(step.ins) do for _, c in ipairs(i.cells) do slots[#slots + 1] = { c, i.k, t.runs } end end
    -- Repeating this is safe: the turtle remembers the last task it finished.
    local r = self.net:ask(t.w, { t = "craft", task = t.id, runs = t.runs, slots = slots,
      out = step.outs[1].k, count = step.outs[1].n * t.runs }, 6)
    if not r then job.note = "Waiting for " .. t.w return end
    t.made, t.state = r.ok == true or nil, "unload"
    if r.ok and type(r.max) == "number" and r.max >= 1 and r.max <= 1024 then store.stacks[step.outs[1].k] = r.max end
    if not r.ok then
      self:failed(job, t.w .. ": " .. tostring(r.err), true)
      if r.other then job.state = "paused" end -- trying again would only use up more
    end
    if not self:save() then return end
  end
  if t.state == "unload" then
    local empty, why = self:emptyTurtle(t.w)
    if not empty then job.note = why return end
    if job.note == why or t.made then job.note = nil end
    self:finish(job, t, t.made)
  end
end

--- Put everything a turtle carries into storage.
function J:emptyTurtle(name)
  for _ = 1, 3 do
    local r = self.net:ask(name, { t = "inv" }, 3)
    if not r then return false, "Waiting for " .. name end
    local slots = {}
    if type(r.slots) ~= "table" or #r.slots > 16 then return false, name .. " answers nonsense" end
    for _, s in ipairs(r.slots) do
      if type(s) ~= "table" or type(s[1]) ~= "number" or s[1] < 1 or s[1] > 16 or type(s[2]) ~= "string" or type(s[3]) ~= "number" or s[3] < 1 then return false, name .. " answers nonsense" end
      slots[s[1]] = { k = s[2], n = s[3] }
    end
    if not next(slots) then self.workers[name].clean = true return true end
    local moved = 0
    self.store:locked(function()
      for slot, item in pairs(slots) do
        -- Whatever a turtle says, only what is really in the slot can move, and only that counts.
        moved = moved + self.store:insert(name, slot, item.k, item.n)
      end
    end)
    if moved == 0 then return false, "Storage is full: " .. name .. " cannot be emptied" end
  end
  return false, "Emptying " .. name
end

-- ------------------------------------------------------------- machines

local function outputsOf(step)
  local want = {}
  for _, o in ipairs(step.outs) do want[o.k] = true end
  for _, k in ipairs(step.maybe or {}) do want[k] = true end
  return want
end

-- Take finished products out. all = also take back unused ingredients.
function J:collect(w, t, step, all)
  local want, stuck, reached = step and outputsOf(step) or {}, false, true
  local d = kinds.direct(w.cfg)
  self.store:locked(function()
    for _, name in ipairs(U.blocks(w.cfg, all and not (d and d.locked) or false)) do
      local got, s = self.store:drain(name, (d or not all) and function(k, i, fluid)
        return (all or want[k]) and kinds.mayTake(name == w.cfg.input and d or nil, i, fluid, all)
      end or nil)
      if not got then reached = false end
      stuck = stuck or s
      for k, n in pairs(got or {}) do
        if t then
          t.got = t.got or {}
          t.got[k] = (t.got[k] or 0) + n
          t.lastMove = os.clock()
        end
      end
    end
  end)
  return reached, stuck
end

-- Everything in a machine's blocks as text, whether crafters hold something, and what is in a
-- machine that never gives back what went in ({ [key] = n }). nil = out of reach.
function J:contents(w)
  local parts, crafters, held = {}, {}, {}
  local d = kinds.direct(w.cfg)
  local function locked(name, i, fluid, k, n)
    if d and d.locked and name == w.cfg.input and not kinds.mayTake(d, i, fluid, true) then held[k] = (held[k] or 0) + n end
  end
  local names = U.blocks(w.cfg)
  for _, n in ipairs(U.crafters(w.cfg)) do names[#names + 1] = n crafters[n] = true end
  local inside = false
  for _, name in ipairs(names) do
    local list, tanks = self.store:call(name, "list"), self.store:call(name, "tanks")
    if type(list) ~= "table" and type(tanks) ~= "table" then return nil end
    local own = d and name == w.cfg.input
    for i, s in pairs(type(list) == "table" and list or {}) do
      if not (own and i == d.fuel) then
        parts[#parts + 1] = name .. i .. s.name .. s.count
        inside = inside or crafters[name] or false
        locked(name, i, false, self.store.key(s), s.count)
      end
    end
    for i, s in pairs(type(tanks) == "table" and tanks or {}) do
      local aux = own and d.aux and d.aux[w.cfg.mode or ""]
      if (s.amount or 0) > 0 and not (own and d.skip and i >= d.skip[1] and i <= d.skip[2]) and not (aux and aux[1] == "~" .. tostring(s.name)) then
        parts[#parts + 1] = name .. "t" .. i .. tostring(s.name) .. s.amount
        locked(name, i, true, "~" .. tostring(s.name), s.amount)
      end
    end
  end
  table.sort(parts)
  return table.concat(parts, "|"), inside, held
end

-- Keep fuel, steam and the like topped up; takes only what no job has reserved.
-- Idle machines are given nothing, and what is left in a burner's deployer is taken back.
--- Fuel, steam and the like that machines are short of right now: { [key] = amount to have }.
function J:wanted(stock)
  local out = {}
  for k, n in pairs(stock) do out[k] = n end
  for k, x in pairs(self.wants) do
    if os.clock() - x.at > 60 or x.at > os.clock() then self.wants[k] = nil else out[k] = math.max(out[k] or 0, x.n) end
  end
  return out
end

-- Look at every gauge a machine is tied to, at most every two seconds.
function J:readGauges()
  local now, fns = os.clock(), {}
  if self.gaugedAt and now - self.gaugedAt < 2 and self.gaugedAt <= now then return end
  self.gaugedAt = now
  local names = {}
  for _, w in pairs(self.workers) do for _, g in ipairs(w.cfg and w.cfg.gauges or {}) do names[g] = true end end
  for g in pairs(names) do
    fns[#fns + 1] = function()
      local on, text, why, load, battery = kinds.gauge(function(...) return self.store:call(...) end, g)
      self.gauges[g] = { on = on or false, text = text or "no answer", why = text and why or "does not answer", load = load, store = battery }
    end
  end
  for g in pairs(self.gauges) do if not names[g] then self.gauges[g] = nil end end
  for i = 1, #fns, 32 do parallel.waitForAll(table.unpack(fns, i, math.min(i + 31, #fns))) end
  for _, w in pairs(self.workers) do
    w.off, w.resting = nil, nil
    -- Engines name a gauge to know when they are needed; for them no power is no fault.
    for _, g in ipairs(w.cfg and not w.cfg.supply and w.cfg.gauges or {}) do
      if (self.gauges[g] or {}).on then -- fine
      elseif self.rest[g] and (self.gauges[g] or {}).why ~= "does not answer" then w.resting = self.rest[g] == "off" and "Engines are off" or "Engines are starting"
      else w.off = tostring((self.gauges[g] or {}).why):gsub("^is ", "") .. ": " .. g end
    end
  end
end

function J:burning(w, f, have)
  if not f.burner then return end
  w.hand, w.hot = w.hand or {}, w.hot or {}
  local last, now = w.hand[f.to], os.clock()
  if last and last.k == f.key and have < last.n then
    local cake = f.key == kinds.CAKE
    w.hot[f.to] = { heated = now + (cake and kinds.HOT.afterCake or kinds.HOT.heated), superheated = cake and now + kinds.HOT.superheated or nil }
  end
  w.hand[f.to] = f.key and { k = f.key, n = have } or nil
end

-- Are all burners surely hot enough, long enough for a batch? Without heat the same ingredients
-- may be a different recipe, so nothing is loaded before that is certain.
function J:heated(w, step)
  local now = os.clock()
  for _, f in ipairs(kinds.feeds(w.cfg, step)) do
    if f.burner and f.key then
      local hot = (w.hot or {})[f.to]
      if not hot or (hot[step.heat == "superheated" and "superheated" or "heated"] or 0) < now + 15 then return false end
    end
  end
  return true
end

function J:supply(name, w, step)
  local now = os.clock()
  if self.store.cfg.stopped or w.fedAt and now - w.fedAt < (step and 2 or 10) and w.fedAt <= now then return end
  w.fedAt = now
  local feeds = kinds.feeds(w.cfg, step)
  -- An engine that should stand still and has no switch gets no fuel.
  if w.cfg.supply and w.running == false and not w.cfg.relay then feeds = {} end
  if #feeds == 0 then w.lack = w.waterLack or w.relayLost return end
  local lack
  self.store:locked(function()
    for _, f in ipairs(feeds) do
      local fluid = (f.key or ""):sub(1, 1) == "~"
      local list = self.store:call(f.to, fluid and "tanks" or "list")
      local have, reached = 0, type(list) == "table"
      for i, s in pairs(reached and list or {}) do
        if fluid then have = have + ("~" .. tostring(s.name) == f.key and s.amount or 0)
        elseif i == f.slot then
          -- Fewer than we left there: the burner has taken one, which is the only sign of heat.
          if self.store.key(s) == f.key then have = s.count self:burning(w, f, have)
          else self.store:insert(f.to, i, self.store.key(s), s.count) end -- other fuel, an empty bucket
        end
      end
      if reached and have == 0 and f.burner then self:burning(w, f, 0) end
      if not reached then lack = f.to .. " does not answer"
      elseif f.key and (have < f.low or fluid and have < f.keep) then
        local n = math.min(f.keep - have, self:free(f.key))
        -- Nearly out of it: ask for more to be made, if anything here can.
        if not w.cfg.nomake and self:free(f.key) < f.keep then
          self.wants[f.key] = { n = (fluid and 2 * f.keep or 16) + (self.held[f.key] or 0), at = now }
        end
        local got = n > 0 and self.store:extract(f.key, n, f.to, f.slot) or 0
        if f.burner and got > 0 then w.hand[f.to] = { k = f.key, n = have + got } end
        if n > 0 and got == 0 and have < f.low / 2 then lack = f.to .. " does not take " .. U.pretty(f.key)
        elseif have + got < math.min(f.low, 1) or fluid and have + got < f.low / 2 then lack = "Out of " .. U.pretty(f.key) .. " for " .. (w.cfg.label or name) end
      end
    end
  end)
  w.lack = lack or w.relayLost
end

-- Machines without their own computer are run by the controller and need no messages.
function J:ask(name, msg)
  if self.workers[name].here then return { ready = true } end
  return self.net:ask(name, msg, 3)
end

-- Mechanical crafters give up what they hold only when started: with no matching recipe
-- they throw the items out at the end, where the output chest catches them.
function J:flush(name)
  self:ask(name, { t = "run", task = "flush" .. os.epoch("utc") })
end

function J:machineTask(job, t)
  if t.bench then return bench.run(self, job, t) end
  local step, store, w = job.steps[t.step], self.store, self.workers[t.w]
  if not w or not w.cfg then job.note = "Waiting for " .. t.w return end
  local d = kinds.direct(w.cfg)
  self:supply(t.w, w, step)
  if t.state == "load" then
    local short
    if not self:heated(w, step) then
      t.coldAt = t.coldAt or os.clock()
      job.note = w.lack or "Heating " .. t.w
      if not w.lack and os.clock() - t.coldAt > 600 then
        job.state, t.coldAt = "paused", nil
        job.note = t.w .. ": the burner takes no fuel. Does the deployer turn, point at it and use (not punch)?"
        self:save()
      end
      return
    end
    if not self:ask(t.w, { t = "stop" }) then job.note = "Waiting for " .. t.w return end
    if d then store:locked(function() short = self:loadDirect(w, d, t, step) end) end
    if not d then store:locked(function()
      if w.cfg.grid then
        local parts = {}
        for _, i in ipairs(step.ins) do
          for _, cell in ipairs(i.cells or {}) do
            parts[#parts + 1] = { k = i.k, n = 1, to = w.cfg.grid[math.floor((cell - 1) / 16) + 1][(cell - 1) % 16 + 1] }
          end
        end
        short = self:fill(parts)
        return
      end
      for _, i in ipairs(step.ins) do
        local fluid = i.k:sub(1, 1) == "~"
        local to = fluid and (w.cfg.fluidIn or w.cfg.input) or w.cfg.input
        if not to then short = t.w .. " has no " .. (fluid and "fluid " or "") .. "input" return end
        local got, why = store:extract(i.k, i.n * t.runs, to)
        if got < i.n * t.runs then
          short = "Could not load " .. U.pretty(i.k) .. ": " .. tostring(why)
          if why == "target full" then self.state.batch[t.w] = math.max(1, math.floor(t.runs / 2)) end
          return
        end
      end
    end) end
    if short then
      t.state = "settle"
      self:failed(job, short, true)
    else
      for _, i in ipairs(step.ins) do add(job.res, i.k, -i.n * t.runs) end
      t.taken, t.state, t.lastMove = true, "run", os.clock()
    end
    if not self:save() then return end
  end
  if t.state == "run" then
    t.lastMove = t.lastMove or os.clock()
    local r = self:ask(t.w, { t = "run", task = t.id })
    if not r then job.note, t.lastMove = "Waiting for " .. t.w, os.clock() return end
    local before = t.lastMove
    local reached, stuck = self:collect(w, t, step)
    if t.lastMove ~= before and not self:save() then return end
    -- With chance results there is no fixed total: it is done once nothing more comes out.
    local done, quiet = not step.luck, w.cfg.quiet or d and 20 or QUIET
    for _, o in ipairs(step.outs) do
      if ((t.got or {})[o.k] or 0) < o.n * t.runs then done = false end
    end
    if done then
      self:ask(t.w, { t = "stop" })
      job.note = nil
      if step.maybe then self:sweepLater(t.w) end -- by-products may still be on their way
      self:finish(job, t, true)
    elseif not reached then job.note, t.lastMove = "Waiting for " .. t.w, os.clock()
    elseif stuck then job.note, t.lastMove = "Storage is full", os.clock()
    elseif not r.ready then job.note = t.w .. " is not turning"
    elseif w.off then job.note, t.lastMove = "No power, " .. w.off, os.clock()
    elseif w.resting then job.note, t.lastMove = w.resting, os.clock()
    elseif w.lack then job.note, t.lastMove = w.lack, os.clock()
    elseif d and os.clock() - t.lastMove > quiet and self:contents(w) == "" then
      -- Everything is used up yet less came out than expected, for example gas leaking from an
      -- open basin: count what there is and plan the rest again.
      t.state = "settle"
      self:save()
    elseif (t.unsure or step.luck or w.cfg.grid) and os.clock() - t.lastMove > quiet then
      t.state = "settle"
      self:save()
    elseif os.clock() - t.lastMove > STALL then
      job.state = "paused"
      job.note = t.w .. " has stopped producing. " .. (d and d.hint and d.hint .. (step.heat and " Is it " .. step.heat .. "?" or "") or "Check it,") .. " Then resume or cancel."
      self:save()
    else job.note = nil end
  elseif t.state == "settle" then
    local now, inside, held = self:contents(w)
    if not now then job.note, t.still = "Waiting for " .. t.w, nil return end
    if t.still ~= now then t.still, t.stillAt = now, os.clock() return end
    if os.clock() - t.stillAt < SETTLE then return end
    if inside then
      job.note, t.still = t.w .. ": emptying the crafters (are they turning?)", nil
      return self:flush(t.w)
    end
    for k, n in pairs(held) do
      local per = 0
      for _, i in ipairs(d.topup and step.ins or {}) do if i.k == k then per = i.n end end
      if n >= per then
        job.note, t.still = w.lack or t.w .. " still holds " .. n .. " " .. U.pretty(k) .. ". " .. (d.hint or ""), nil
        self:collect(w, t, step)
        return
      end
    end
    local reached, stuck = self:collect(w, t, step, true)
    if not reached or stuck then t.still = nil job.note = stuck and "Storage is full" or job.note return end
    if t.got and t.got[job.key] then job.made = job.made + t.got[job.key] end
    if t.taken and not (t.got and t.got[step.outs[1].k]) then
      self:failed(job, t.w .. " made no " .. U.pretty(step.outs[1].k))
    elseif t.taken then job.fails = 0 end
    for i, x in ipairs(job.tasks) do if x == t then table.remove(job.tasks, i) break end end
    job.replan = true
    self:settled(t.w)
    self:save()
  end
end

-- Put the ingredients straight into the machine. Returns what went wrong, or nil.
function J:loadDirect(w, d, t, step)
  local parts, at, inside = {}, {}, {}
  if d.topup then
    local now, _, held = self:contents(w)
    if not now then return "Waiting for " .. t.w end
    inside = held
  end
  for _, i in ipairs(step.ins) do
    if at[i.k] then at[i.k].n = at[i.k].n + i.n * t.runs
    else
      at[i.k] = { k = i.k, n = i.n * t.runs, to = w.cfg.input, slot = i.k:sub(1, 1) ~= "~" and d.slot or nil }
      parts[#parts + 1] = at[i.k]
    end
  end
  for _, p in ipairs(parts) do p.n = math.max(0, p.n - (inside[p.k] or 0)) end
  local got, why = self.store:pour(parts)
  -- One push is all such a machine takes, so what one chest slot held is the batch.
  if d.once and got[1] > 0 then t.runs = math.floor(got[1] / step.ins[1].n) return end
  for n, p in ipairs(parts) do
    if got[n] < p.n then
      return "Could not load " .. U.pretty(p.k) .. ": " .. tostring(why)
    end
  end
end

function J:sweepLater(name)
  self.state.sweep = self.state.sweep or {}
  self.state.sweep[name] = true
end

-- ------------------------------------------------------------- scheduling

-- How many runs fit in one go without a turtle ever having to drop anything.
function J:turtleBatch(job, step)
  local runs, used = step.runs - step.done, 0
  for _, t in ipairs(job.tasks) do if job.steps[t.step] == step then runs = runs - t.runs end end
  for _, i in ipairs(step.ins) do
    used = used + #i.cells
    runs = math.min(runs, self.store:maxStack(i.k) or 1, self:ready(job, i))
  end
  local room, per = 16 - used, 0
  for _, o in ipairs(step.outs) do
    local max = self.store.stacks[o.k]
    -- Until an item's stack size is known, assume every craft fills a slot.
    per = per + (max and o.n / max or 1)
  end
  return math.min(runs, 64, math.floor(room / per))
end

-- Runs of an ingredient that are reserved for this job, physically present and not already
-- promised to another worker that is about to load them.
function J:ready(job, i)
  local promised = 0
  for _, t in ipairs(job.tasks) do
    if t.state == "load" then
      for _, x in ipairs(job.steps[t.step].ins) do
        if x.k == i.k then promised = promised + x.n * t.runs end
      end
    end
  end
  return math.floor((math.min(job.res[i.k] or 0, self.store:count(i.k)) - promised) / i.n)
end

function J:machineBatch(job, step, name)
  local runs = step.runs - step.done
  for _, t in ipairs(job.tasks) do if job.steps[t.step] == step then runs = runs - t.runs end end
  for _, i in ipairs(step.ins) do runs = math.min(runs, self:ready(job, i)) end
  local op = step.work and step.work.ops[1]
  if runs > 0 and op and op.tool and not self:toolFor(job, op) then return 0 end
  local c = self.workers[name].cfg
  if c.grid or c.stations then return math.min(runs, 1) end
  local d = kinds.direct(c)
  -- A basin also uses up what lies in its output, so such a recipe goes one at a time.
  if d and step.overlap then return math.min(runs, 1) end
  if d then runs = math.min(runs, kinds.room(d, step.ins, function(k) return self.store:maxStack(k) end)) end
  return math.min(runs, self.state.batch[name] or c.batch or d and d.batch or 8)
end

function J:assign(job)
  local busy = {}
  for _, j in ipairs(self.state.jobs) do for _, t in ipairs(j.tasks) do busy[t.w] = true end end
  local names = {}
  for name in pairs(self.workers) do names[#names + 1] = name end
  table.sort(names)
  if job.made >= job.count then return end -- enough already; only the last workers still finish
  for n, step in ipairs(job.steps) do
    local taken
    if step.done < step.runs then
      for _, name in ipairs(names) do
        local w = self.workers[name]
        local turtle = step.m == "crafting"
        local fits = (turtle and w.role == "turtle" or not turtle and machineFor(w, step)) and self:mayUse(job, name)
        taken = taken or fits and busy[name]
        if fits and not busy[name] and (w.off or w.resting) and self:online(name) then
          -- There is work but no power: this is what makes CSN start an engine.
          if not turtle and self:machineBatch(job, step, name) >= 1 then
            for _, g in ipairs(w.cfg.gauges) do self.asked[g] = os.clock() end
            if w.resting then job.note = w.resting end
          end
        elseif fits and not busy[name] and self:online(name) and not (self.state.sweep or {})[name] then
          local runs = turtle and self:turtleBatch(job, step) or not turtle and self:machineBatch(job, step, name)
          if runs >= 1 and (turtle and (w.clean or self:emptyTurtle(name)) or not turtle and self:machineClear(w, name, step)) then
            if job.gone or job.cancel then return end -- cancelled while we were checking the worker
            self.state.last = self.state.last + 1
            table.insert(job.tasks, { id = self.state.epoch .. "-" .. self.state.last, w = name, step = n,
              runs = runs, turtle = turtle or nil, bench = not turtle and w.cfg.stations and true or nil, state = "load" })
            busy[name] = true
            if not self:save() then table.remove(job.tasks) return end
            return true
          end
        end
      end
      -- Everything is there except a free machine: another one would speed things up.
      if taken then
        local runs = step.runs - step.done
        for _, t in ipairs(job.tasks) do if t.step == n then runs = runs - t.runs end end
        for _, i in ipairs(step.ins) do runs = math.min(runs, self:ready(job, i)) end
        if runs >= 1 then self.waiting[step.m] = true end
      end
    end
  end
end

function J:machineClear(w, name, step)
  self:collect(w, nil, nil, true)
  local now, inside, held = self:contents(w)
  if inside then self:flush(name) end
  local d = kinds.direct(w.cfg)
  w.stuck = nil
  if now and d and d.locked and next(held) then
    local ours = {}
    for _, i in ipairs(step and step.ins or {}) do ours[i.k] = true end
    for k, n in pairs(held) do
      if not d.topup or step and not ours[k] then
        w.stuck = (w.cfg.label or name) .. " still holds " .. n .. " " .. U.pretty(k)
        return false
      end
    end
    return true -- the rest is used up by the next batch
  end
  return now == ""
end

function J:online(name)
  local w = self.workers[name]
  if w and w.here then return true end -- run by the controller itself
  return w and w.seen and os.clock() - w.seen < 15 or false
end

function J:doReplan(job)
  if #job.tasks > 0 then return end
  local left = job.count - job.made
  if left <= 0 or job.cancel then job.replan = nil return end
  local own, product = {}, nil
  for k, n in pairs(job.res) do own[k] = n end
  if job.collect then product, own[job.key] = own[job.key], nil end
  local p, err = self:plan(job.key, left, own, job)
  if not p then
    job.note, job.retryAt = err, os.clock() + RETRY
  elseif next(p.missing) then
    local k = U.sorted(p.missing)[1]
    job.note = "Waiting for " .. U.count(p.missing[k]) .. " " .. U.pretty(k) .. (p.why[k] and ": " .. p.why[k][1] or "")
    job.retryAt = os.clock() + RETRY
  else
    -- Only what it takes in addition has to be allowed.
    local extra = {}
    for k, n in pairs(p.use) do if n > (own[k] or 0) then extra[k] = n - (own[k] or 0) end end
    if self.guard and next(extra) then
      local ok, why = self.guard:judge(job, extra)
      if not ok then job.state, job.note = "paused", why self:save() return end
    end
    job.steps, job.res, job.replan = p.steps, p.use, nil
    if product then add(job.res, job.key, product) end
    self:save()
  end
end

--- One round of work. Workers run side by side; storage moves take turns.
function J:tick()
  if self.closing or self.halted and not self:save() then return end
  if self.store.cfg.stopped then return end
  self:readGauges()
  self:watch()
  -- In a lockdown what is in the machines is finished and put away. Nothing new is started or handed over.
  local held = self.guard and self.guard:held()
  table.sort(self.state.jobs, function(a, b)
    local pa, pb = a.prio or 10, b.prio or 10
    if pa ~= pb then return pa > pb end
    return a.id < b.id
  end)
  for i = #self.state.jobs, 1, -1 do
    local job = self.state.jobs[i]
    if job and #job.tasks == 0 and (job.cancel or job.made >= job.count and (not job.collect or job.hold or job.state == "run" and not held and self:handOver(job))) then
      if not job.cancel then
        self.lastDone = U.count(job.collect or job.made) .. " " .. U.pretty(job.key) .. " ready" ..
          (job.hold and " for " .. tostring(job.by) .. " to collect" or job.station and " for " .. tostring(job.by) or job.collect and " in the output chest" or "")
        if not job.auto then self:event("good", self.lastDone) end
      end
      if job.hold and not job.cancel then self:keep(job) end
      self:remove(job) -- not by its place: the list may have changed while things were handed over
      self:save()
    end
  end
  local work, quick, now = {}, false, os.clock()
  for _, job in ipairs(self.state.jobs) do
    if job.state == "run" and (job.retryAt or 0) - os.clock() > RETRY then job.retryAt = nil end -- clock restarted
    local waiting = job.retryAt and os.clock() < job.retryAt
    if held then job.note = "Held by the lockdown"
    elseif job.note == "Held by the lockdown" then job.note = nil end
    if job.state == "run" and not job.cancel and not waiting and not held then
      if job.replan then self:doReplan(job) end
      if not job.replan then
        local started = false
        while self:assign(job) do started, quick = true, true end
        if not started and #job.tasks == 0 and job.made < job.count then self:explain(job) end
      end
    end
    for _, t in ipairs(job.tasks) do
      -- A machine at work is asked twice a second; turtles and benches go on without a pause.
      local early = not t.turtle and not t.bench and t.state ~= "load" and self.polled[t] and now >= self.polled[t] and now - self.polled[t] < 0.45
      if (job.state == "run" or job.cancel) and not early then
        if t.turtle or t.bench then quick = true else self.polled[t] = now end
        work[#work + 1] = function()
          local since = self.mark[t] or os.clock()
          if t.turtle then self:turtleTask(job, t) else self:machineTask(job, t) end
          self.mark[t] = os.clock()
          if self.stats then self.stats:add("busy", t.w, math.max(0, math.min(60, self.mark[t] - since))) end
        end
      end
    end
  end
  self.crowd = #work > 1
  if #work > 0 then parallel.waitForAll(table.unpack(work)) end
  self:tidy()
  return quick
end

-- Note what changed since the last look, and count working and waiting time.
function J:watch()
  local now = os.clock()
  local dt = self.watched and math.max(0, math.min(5, now - self.watched)) or 0
  self.watched = now
  local waiting = self.waiting
  self.waiting = {}
  if not self.stats then return end
  for m in pairs(waiting) do self.stats:add("wait", m, dt) end
  for _, j in ipairs(self.state.jobs) do
    if j.state == "paused" and not j.told then
      j.told = true
      self:event("bad", U.pretty(j.key) .. " is paused: " .. tostring(j.note))
    elseif j.state == "run" then j.told = nil end
  end
  for name, w in pairs(self.workers) do
    local state = not self:online(name) and "off" or w.off and "power" or "on"
    local before = self.was[name]
    if before and before ~= state then
      local label = w.cfg and w.cfg.label or name
      if state == "off" then self:event("bad", label .. " went offline")
      elseif state == "power" then self:event("bad", label .. " has no power: " .. w.off)
      else self:event("info", label .. (before == "off" and " is back" or " has power again")) end
    end
    if now > 30 or state ~= "off" then self.was[name] = state end
  end
end

-- Nothing could start: say why, and plan again if the reserved items are gone.
function J:explain(job)
  local offline
  for _, step in ipairs(job.steps) do
    if step.done < step.runs then
      local short
      for _, i in ipairs(step.ins) do if self:ready(job, i) < 1 then short = i.k end end
      local op = step.work and step.work.ops[1]
      if op and op.tool and not self:toolFor(job, op) then short = op.tool[1] end
      if not short then
        offline = "Waiting for a free " .. (step.m == "crafting" and "crafting turtle" or kinds.short(step.m))
        for _, w in pairs(self.workers) do if (w.off or w.stuck or w.resting) and machineFor(w, step) then offline = w.off and "No power, " .. w.off or w.stuck or w.resting end end
      end
    end
  end
  if offline then job.note = offline return end
  job.replan = true
end

--- What should be in stock: { [key] = { min =, max =, prio = } }. Settings come first; fuel and
--- steam that machines are short of right now are added, because other work depends on them.
function J:targets()
  local out, cfg = {}, self.store.cfg
  for k, n in pairs(cfg.stock or {}) do
    local r = (cfg.rules or {})[k] or {}
    out[k] = { min = n, max = math.max(n, r.max or n), prio = r.prio or 0 }
  end
  for k, n in pairs(self:wanted({})) do
    local t = out[k] or { min = 0, max = 0, prio = 0 }
    out[k] = { min = math.max(t.min, n), max = math.max(t.max, n), prio = math.max(t.prio, 9) }
  end
  return out
end

--- Make what has fallen below its minimum, up to its maximum, the most important first.
--- notes[key] says what is going on.
function J:restock(targets, notes)
  local busy, order = {}, {}
  for _, j in ipairs(self.state.jobs) do busy[j.key] = j end
  for key in pairs(targets) do order[#order + 1] = key end
  table.sort(order, function(a, b)
    if targets[a].prio ~= targets[b].prio then return targets[a].prio > targets[b].prio end
    return a < b
  end)
  for key in pairs(notes) do if not targets[key] then notes[key] = nil end end
  for _, key in ipairs(order) do
    local t = targets[key]
    -- Items in unloaded chests still exist; do not make them again.
    local have = self.store:count(key) + (self.store.away[key] or 0)
    -- Once below the minimum it is filled all the way, in as many jobs as that takes.
    if have < t.min then self.filling[key] = true elseif have >= t.max then self.filling[key] = nil end
    if not self.filling[key] then notes[key] = nil
    elseif busy[key] then notes[key] = "being made in job #" .. busy[key].id
    elseif not self.store.cfg.stopped then
      local job, why, p = self:start(key, math.min(t.max - have, key:sub(1, 1) == "~" and 4000 or 512), { auto = true, prio = t.prio })
      if not job and p and next(p.missing) then local k = U.sorted(p.missing)[1] why = "missing " .. U.pretty(k) .. (p.why[k] and " (" .. p.why[k][1] .. ")" or "") end
      notes[key] = job and "started job #" .. job.id or why
    end
  end
end

-- Collect things left in workers that have no task (cancelled jobs, interrupted work).
function J:tidy()
  local busy = {}
  for _, j in ipairs(self.state.jobs) do for _, t in ipairs(j.tasks) do busy[t.w] = true end end
  for name, w in pairs(self.workers) do
    if not busy[name] and self:online(name) then
      if w.role == "turtle" and (w.used or 0) > 0 then
        if self:emptyTurtle(name) then w.used = 0 end
      elseif self.state.sweep and self.state.sweep[name] and w.cfg and self:machineClear(w, name) then
        self.state.sweep[name] = nil
        self:save()
      end
      if w.role == "machine" and w.cfg then self:supply(name, w) end
    end
  end
end

return J
