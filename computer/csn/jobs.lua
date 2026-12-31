-- Crafting jobs. Every change of state is saved before the action it describes, and after a
-- restart nothing is assumed: workers are asked what they did and leftovers are put back.
--
-- Turtle task:   load -> craft -> unload        Machine task:  load -> run -> (settle)
-- (a machine task that was running during a restart also settles once the machine goes quiet)
-- "settle" = unsure what the machine used: wait until it is still, collect, plan again.
local U = require("csn.util")
local plan = require("csn.plan")

local J = {}
J.__index = J
local PATH = "/csn/state/jobs"
local SETTLE, QUIET, STALL, RETRY = 15, 60, 180, 20

--- workers: { [name] = { role=, cfg=, seen=, ready=, used= } } kept by the controller.
function J.new(store, net, recipes, workers)
  local self = setmetatable({ store = store, net = net, recipes = recipes, workers = workers, held = {} }, J)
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
  end
  self.held = held
  local ok, err = U.save(PATH, self.state)
  self.halted = not ok and ("Cannot save jobs: " .. tostring(err)) or nil
  return ok
end

function J:recover()
  for _, j in ipairs(self.state.jobs) do
    for _, t in ipairs(j.tasks) do
      if t.state == "load" then t.state = t.turtle and "unload" or "settle" end
      -- A product may have been stored just before the crash without being counted.
      if t.state == "run" then t.unsure = true end
      t.still, t.lastMove = nil, nil
    end
  end
  self:save()
end

--- Amount nobody has reserved.
function J:free(key) return math.max(0, self.store:count(key) - (self.held[key] or 0)) end

-- ------------------------------------------------------------- planning

local function machineFor(w, m, heat)
  if w.role ~= "machine" or not w.cfg then return false end
  local rank = { heated = 1, superheated = 2 }
  if heat and (rank[w.cfg.heat] or 0) < (rank[heat] or 9) then return false end
  for _, have in ipairs(w.cfg.m) do if have == m then return true end end
  return false
end

function J:can(r)
  if r.m == "crafting" then
    if not r.turtle then return false end
    for _, w in pairs(self.workers) do if w.role == "turtle" then return true end end
    return false
  end
  if r.steps then return false end -- assembly lines are not supported yet
  -- An ingredient that also comes back out cannot be told apart from a finished product.
  local ins = {}
  for _, i in ipairs(r["in"]) do
    for _, k in ipairs(i.f and { "~" .. i.f } or i.i and { i.i } or r.groups[i.g].items) do ins[k] = true end
  end
  for _, o in ipairs(r.o) do if ins[o.f and "~" .. o.f or o.i] then return false end end
  for _, w in pairs(self.workers) do if machineFor(w, r.m, r.heat) then return true end end
  return false
end

function J:plan(key, count, own)
  return plan.plan({
    make = function(name, isFluid) return self.recipes:make(name, isFluid and "fluid" or "item") end,
    free = function(k) return self:free(k) + (own and own[k] or 0) end,
    can = function(r) return self:can(r) end,
  }, key, count)
end

--- Start crafting. Returns the job, or nil, reason, plan.
function J:start(key, count)
  local p, err = self:plan(key, count)
  if not p then return nil, err end
  if p.tooBig then return nil, "This is too complicated to plan in one go", p end
  if next(p.missing) or #p.steps == 0 then return nil, "Missing ingredients", p end
  -- Planning can take a while; make sure nobody took the ingredients meanwhile.
  for k, n in pairs(p.use) do
    if self:free(k) < n then return nil, "Stock changed, please try again", p end
  end
  self.state.last = self.state.last + 1
  local job = { id = self.state.last, key = key, count = count, made = 0,
    steps = p.steps, res = p.use, tasks = {}, state = "run" }
  table.insert(self.state.jobs, job)
  if not self:save() then
    table.remove(self.state.jobs)
    self.held = {}
    return nil, self.halted
  end
  return job
end

--- First call: finish what is in the machines, then stop. Second call: stop now; anything
--- still inside a worker is collected when that worker is next seen.
function J:cancel(job)
  if job.cancel or #job.tasks == 0 then
    for _, t in ipairs(job.tasks) do
      if not t.turtle then self.state.sweep = self.state.sweep or {} self.state.sweep[t.w] = true end
    end
    self:remove(job)
  else
    job.cancel = true
  end
  self:save()
end

function J:resume(job)
  job.state, job.note, job.fails, job.retryAt = "run", nil, 0, nil
  for _, t in ipairs(job.tasks) do t.lastMove = nil end
  self:save()
end

function J:remove(job)
  job.gone = true
  for i, j in ipairs(self.state.jobs) do if j == job then table.remove(self.state.jobs, i) end end
end

-- ------------------------------------------------------------- finishing a task

local function add(t, k, n) local v = (t[k] or 0) + n t[k] = v > 0 and v or nil end

-- What the rest of this job will still need of an item.
local function demand(job, key)
  local n = 0
  for _, s in ipairs(job.steps) do
    for _, i in ipairs(s.ins) do if i.k == key then n = n + i.n * (s.runs - s.done) end end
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
  self:save()
end

function J:failed(job, why, replan)
  job.fails = (job.fails or 0) + 1
  job.note = why
  job.retryAt = os.clock() + 5
  if replan then job.replan = true end
  if job.fails >= 4 then job.state = "paused" end
end

-- ------------------------------------------------------------- turtles

function J:turtleTask(job, t)
  local step, store = job.steps[t.step], self.store
  if t.state == "load" then
    local short
    store:locked(function()
      for _, i in ipairs(step.ins) do
        for _, cell in ipairs(i.cells) do
          local got, why = store:extract(i.k, t.runs, t.w, cell)
          if got < t.runs then short = "Could not load " .. U.pretty(i.k) .. ": " .. tostring(why) return end
        end
      end
    end)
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
    for _, i in ipairs(step.ins) do for _, c in ipairs(i.cells) do slots[c] = { k = i.k, n = t.runs } end end
    -- Repeating this is safe: the turtle remembers the last task it finished.
    local r = self.net:ask(t.w, { t = "craft", task = t.id, runs = t.runs, slots = slots,
      out = step.outs[1].k, count = step.outs[1].n * t.runs }, 6)
    if not r then job.note = "Waiting for " .. t.w return end
    t.made, t.state = r.ok or nil, "unload"
    if r.ok and r.max then store.stacks[step.outs[1].k] = r.max end
    if not r.ok then self:failed(job, t.w .. ": " .. tostring(r.err), true) end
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
    if not next(r.slots) then return true end
    local moved = 0
    self.store:locked(function()
      for slot, item in pairs(r.slots) do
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

local function each(...)
  local seen, out = {}, {}
  for _, n in pairs({ ... }) do if not seen[n] then seen[n] = true out[#out + 1] = n end end
  return out
end

-- Take finished products out. all = also take back unused ingredients.
function J:collect(w, t, step, all)
  local want, stuck, reached = step and outputsOf(step) or {}, false, true
  local c = w.cfg
  self.store:locked(function()
    for _, name in ipairs(all and each(c.output, c.fluidOut, c.input, c.fluidIn) or each(c.output, c.fluidOut)) do
      local got, s = self.store:drain(name, not all and function(k) return want[k] end or nil)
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

function J:contents(w)
  local parts, c = {}, w.cfg
  for _, name in ipairs(each(c.output, c.fluidOut, c.input, c.fluidIn)) do
    local list, tanks = self.store:call(name, "list"), self.store:call(name, "tanks")
    if type(list) ~= "table" and type(tanks) ~= "table" then return nil end
    for i, s in pairs(list or {}) do parts[#parts + 1] = name .. i .. s.name .. s.count end
    for i, s in pairs(tanks or {}) do parts[#parts + 1] = name .. "t" .. i .. tostring(s.name) .. tostring(s.amount) end
  end
  table.sort(parts)
  return table.concat(parts, "|")
end

function J:machineTask(job, t)
  local step, store, w = job.steps[t.step], self.store, self.workers[t.w]
  if not w or not w.cfg then job.note = "Waiting for " .. t.w return end
  if t.state == "load" then
    local short
    if not self.net:ask(t.w, { t = "stop" }, 3) then job.note = "Waiting for " .. t.w return end
    store:locked(function()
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
    end)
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
    local r = self.net:ask(t.w, { t = "run" }, 3)
    if not r then job.note, t.lastMove = "Waiting for " .. t.w, os.clock() return end
    local before = t.lastMove
    local reached, stuck = self:collect(w, t, step)
    if t.lastMove ~= before and not self:save() then return end
    local done = true
    for _, o in ipairs(step.outs) do
      if ((t.got or {})[o.k] or 0) < o.n * t.runs then done = false end
    end
    if done then
      self.net:ask(t.w, { t = "stop" }, 3)
      job.note = nil
      self:finish(job, t, true)
    elseif not reached then job.note, t.lastMove = "Waiting for " .. t.w, os.clock()
    elseif stuck then job.note, t.lastMove = "Storage is full", os.clock()
    elseif not r.ready then job.note = t.w .. " is not turning"
    elseif t.unsure and os.clock() - t.lastMove > QUIET then
      t.state = "settle"
      self:save()
    elseif os.clock() - t.lastMove > STALL then
      job.state = "paused"
      job.note = t.w .. " has stopped producing. Check it, then resume or cancel."
      self:save()
    else job.note = nil end
  elseif t.state == "settle" then
    local now = self:contents(w)
    if not now then job.note, t.still = "Waiting for " .. t.w, nil return end
    if t.still ~= now then t.still, t.stillAt = now, os.clock() return end
    if os.clock() - t.stillAt < SETTLE then return end
    local reached, stuck = self:collect(w, t, step, true)
    if not reached or stuck then t.still = nil job.note = stuck and "Storage is full" or job.note return end
    if job.key and t.got and t.got[job.key] then job.made = job.made + t.got[job.key] end
    for i, x in ipairs(job.tasks) do if x == t then table.remove(job.tasks, i) break end end
    job.replan = true
    self:save()
  end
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
  return math.min(runs, self.state.batch[name] or self.workers[name].cfg.batch or 8)
end

function J:assign(job)
  local busy = {}
  for _, j in ipairs(self.state.jobs) do for _, t in ipairs(j.tasks) do busy[t.w] = true end end
  local names = {}
  for name in pairs(self.workers) do names[#names + 1] = name end
  table.sort(names)
  for n, step in ipairs(job.steps) do
    if step.done < step.runs then
      for _, name in ipairs(names) do
        local w = self.workers[name]
        local turtle = step.m == "crafting"
        local fits = turtle and w.role == "turtle" or not turtle and machineFor(w, step.m, step.heat)
        if fits and not busy[name] and self:online(name) and not (self.state.sweep or {})[name] then
          local runs = turtle and self:turtleBatch(job, step) or not turtle and self:machineBatch(job, step, name)
          if runs >= 1 and (turtle and self:emptyTurtle(name) or not turtle and self:machineClear(w)) then
            if job.gone or job.cancel then return end -- cancelled while we were checking the worker
            self.state.last = self.state.last + 1
            table.insert(job.tasks, { id = self.state.epoch .. "-" .. self.state.last, w = name, step = n,
              runs = runs, turtle = turtle or nil, state = "load" })
            busy[name] = true
            if not self:save() then table.remove(job.tasks) return end
            return true
          end
        end
      end
    end
  end
end

function J:machineClear(w)
  self:collect(w, nil, nil, true)
  local c = w.cfg
  for _, name in ipairs(each(c.output, c.fluidOut, c.input, c.fluidIn)) do
    local list, tanks = self.store:call(name, "list"), self.store:call(name, "tanks")
    if type(list) ~= "table" and type(tanks) ~= "table" then return false end
    if next(list or {}) then return false end
    for _, t in pairs(tanks or {}) do if (t.amount or 0) > 0 then return false end end
  end
  return true
end

function J:online(name)
  local w = self.workers[name]
  return w and w.seen and os.clock() - w.seen < 15 or false
end

function J:doReplan(job)
  if #job.tasks > 0 then return end
  local left = job.count - job.made
  if left <= 0 or job.cancel then job.replan = nil return end
  local p, err = self:plan(job.key, left, job.res)
  if not p then
    job.note, job.retryAt = err, os.clock() + RETRY
  elseif next(p.missing) then
    local k, n = next(p.missing)
    job.note = "Waiting for " .. n .. " " .. U.pretty(k)
    job.retryAt = os.clock() + RETRY
  else
    job.steps, job.res, job.replan = p.steps, p.use, nil
    self:save()
  end
end

--- One round of work. Workers run side by side; storage moves take turns.
function J:tick()
  if self.halted and not self:save() then return end
  for i = #self.state.jobs, 1, -1 do
    local job = self.state.jobs[i]
    if #job.tasks == 0 and (job.cancel or job.made >= job.count) then
      self.lastDone = not job.cancel and (U.count(job.made) .. " " .. U.pretty(job.key) .. " ready") or self.lastDone
      table.remove(self.state.jobs, i)
      self:save()
    end
  end
  local work = {}
  for _, job in ipairs(self.state.jobs) do
    if job.state == "run" and (job.retryAt or 0) - os.clock() > RETRY then job.retryAt = nil end -- clock restarted
    local waiting = job.retryAt and os.clock() < job.retryAt
    if job.state == "run" and not job.cancel and not waiting then
      if job.replan then self:doReplan(job) end
      if not job.replan then
        local started = false
        while self:assign(job) do started = true end
        if not started and #job.tasks == 0 and job.made < job.count then self:explain(job) end
      end
    end
    for _, t in ipairs(job.tasks) do
      if job.state == "run" or job.cancel then
        work[#work + 1] = function()
          if t.turtle then self:turtleTask(job, t) else self:machineTask(job, t) end
        end
      end
    end
  end
  if #work > 0 then parallel.waitForAll(table.unpack(work)) end
  self:tidy()
end

-- Nothing could start: say why, and plan again if the reserved items are gone.
function J:explain(job)
  local offline
  for _, step in ipairs(job.steps) do
    if step.done < step.runs then
      local short
      for _, i in ipairs(step.ins) do if self:ready(job, i) < 1 then short = i.k end end
      if not short then
        offline = "Waiting for a free " .. (step.m == "crafting" and "crafting turtle" or step.m .. " machine")
      end
    end
  end
  if offline then job.note = offline return end
  job.replan = true
end

-- Collect things left in workers that have no task (cancelled jobs, interrupted work).
function J:tidy()
  local busy = {}
  for _, j in ipairs(self.state.jobs) do for _, t in ipairs(j.tasks) do busy[t.w] = true end end
  for name, w in pairs(self.workers) do
    if not busy[name] and self:online(name) then
      if w.role == "turtle" and (w.used or 0) > 0 then
        if self:emptyTurtle(name) then w.used = 0 end
      elseif self.state.sweep and self.state.sweep[name] and w.cfg and self:machineClear(w) then
        self.state.sweep[name] = nil
        self:save()
      end
    end
  end
end

return J
