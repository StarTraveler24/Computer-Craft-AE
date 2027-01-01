-- Direct work on depots: CSN itself puts the item on a depot and hands each ingredient to the
-- deployer or spout above it, so no belts, chests or sorting are needed. Runs any sequenced
-- assembly whose steps the bench has stations for, and simple one-step recipes.
--
-- A bench is { stations = { { m = "create:deploying", depot = <name>, tool = <name> }, ... } }.
--
-- Facts this relies on, read from Create 6.0.10 and CC:Tweaked 1.120.2:
--  * A deployer above a depot uses up its item in the same tick the depot item changes.
--    So: look at the tool FIRST and the depot SECOND. Tool empty and item unchanged can then
--    only mean the operation has not happened.
--  * Every step changes the half-finished item's data, so its hash in list() changes.
--  * getItemDetail().durability of a half-finished item is round(13 * done / total) / 13.
--  * A depot takes a new item only while it is completely empty (slot 1; results may use 2-9).
--  * A saw never gives its item back; it drops the result onto the depot in front of it.
local U = require("csn.util")
local B = {}

-- Seconds spent on one bench before other work gets a turn.
local TURN = 4
local SLOW, STUCK = 30, 240
-- Machines that start by themselves as soon as the item lies below them.
local AUTO = { ["create:pressing"] = true, ["create:cutting"] = true }
local HINT = {
  ["create:deploying"] = "Is the deployer turning, facing down, two blocks above the depot, without a filter and not set to punch?",
  ["create:pressing"] = "Is the press turning and two blocks above the depot?",
  ["create:filling"] = "Is the spout two blocks above the depot?",
  ["create:cutting"] = "Is the saw turning, facing up, and pointing at the depot?",
}

-- Sand paper in a deployer's hand polishes what lies below it (Create 6.0.10, DeployerBlockEntity.getRecipe;
-- the export's JEI data lists the same). uses = how often one piece works; a better one only lasts longer.
B.SANDING = { tool = { "create:sand_paper", "create:red_sand_paper", "createaddition:diamond_grit_sandpaper" }, uses = 8 }

local function same(a, b) return a.i == b.i and a.g == b.g and a.f == b.f end

--- The operations a recipe needs, or nil when a bench cannot do it:
--- { ops = { { m=, i= ingredient number, n= }, ... }, loops=, part= half-finished item }
function B.ops(r)
  local function index(ing)
    for n, x in ipairs(r["in"]) do if same(x, ing) then return n end end
  end
  local kept
  for _, i in ipairs(r["in"]) do
    if i.nbt then return nil end
    kept = kept or i.keep
  end
  if r.m == "create:sandpaper_polishing" then
    local i = r["in"][1]
    if #r["in"] ~= 1 or i.f or i.n ~= 1 or kept then return nil end
    return { ops = { { m = "create:deploying", tool = B.SANDING.tool, uses = B.SANDING.uses } }, loops = 1 }
  end
  if kept then
    -- The deployer keeps what it holds, for example an axe that scrapes copper.
    local a, b = r["in"][1], r["in"][2]
    if r.m ~= "create:deploying" or #r["in"] ~= 2 or a.keep or a.f or a.n ~= 1 or b.f or r.id:find("manual_only", 1, true) then return nil end
    return { ops = { { m = "create:deploying", tool = b.i and { b.i } or r.groups[b.g].items } }, loops = 1 }
  end
  if r.steps then
    local ops = {}
    for _, s in ipairs(r.steps) do
      local m = s.m
      if #s["in"] > 1 then return nil end
      local ing = s["in"][1]
      if (m == "create:deploying" or m == "create:filling") ~= (ing ~= nil) then return nil end
      ops[#ops + 1] = { m = m, i = ing and index(ing), n = ing and ing.n }
      if ing and not ops[#ops].i then return nil end
    end
    if #ops == 0 or not r.part or r["in"][1].f then return nil end
    -- The totals must agree with the steps, or the recipe is not what it seems.
    local loops, sum = r.loops or 1, { 1 }
    for _, op in ipairs(ops) do if op.i then sum[op.i] = (sum[op.i] or 0) + op.n * loops end end
    for n, i in ipairs(r["in"]) do if i.n ~= sum[n] then return nil end end
    return { ops = ops, loops = loops, part = r.part }
  end
  local a, b = r["in"][1], r["in"][2]
  if #r["in"] > 2 or a.f and not b then return nil end
  if r.m == "create:deploying" or r.m == "create:item_application" then
    if r.id:find("manual_only", 1, true) then return nil end
    if not b and a.n == 2 then return { ops = { { m = "create:deploying", i = 1, n = 1 } }, loops = 1 } end
    if b and a.n == 1 and b.n == 1 and not a.f and not b.f then
      return { ops = { { m = "create:deploying", i = 2, n = 1 } }, loops = 1 }
    end
  elseif r.m == "create:pressing" and not b and a.n == 1 then
    return { ops = { { m = r.m } }, loops = 1 }
  elseif r.m == "create:filling" and b and a.f ~= nil ~= (b.f ~= nil) then
    local base = a.f and 2 or 1
    if r["in"][base].n == 1 then return { ops = { { m = r.m, i = 3 - base, n = r["in"][3 - base].n } }, loops = 1, base = base } end
  end
end

--- Does this bench have a station for every operation?
function B.fits(cfg, work)
  if not work then return false end
  for _, op in ipairs(work.ops) do
    local found = false
    for _, s in ipairs(cfg.stations) do if s.m == op.m then found = true end end
    if not found then return false, op.m end
  end
  return true
end

local function total(work) return #work.ops * work.loops end
local function opAt(work, done) return work.ops[done % #work.ops + 1] end
local function bar(done, all) return math.floor(13 * done / all + 0.5) end

local function station(cfg, m, near)
  local first
  for _, s in ipairs(cfg.stations) do
    if s.m == m then
      if s.depot == near then return s end
      first = first or s
    end
  end
  return first
end

-- What a tool holds: list of { slot, k, n }, or nil when it cannot be reached.
local function inTool(store, s)
  if not s.tool then return {} end
  local out = {}
  if s.m == "create:filling" then
    local tanks = store:call(s.tool, "tanks")
    if type(tanks) ~= "table" then return nil end
    for _, t in pairs(tanks) do if t.name and (t.amount or 0) > 0 then out[#out + 1] = { k = "~" .. t.name, n = t.amount } end end
    return out
  end
  local list = store:call(s.tool, "list")
  if type(list) ~= "table" then return nil end
  for i, x in pairs(list) do out[#out + 1] = { slot = i, k = store.key(x), n = x.count, name = x.name } end
  return out
end

-- Everything lying on the bench, saws included. nil when any part is out of reach.
local function onBench(store, cfg)
  local out, seen = {}, {}
  local function look(name, saw)
    if seen[name] then return true end
    seen[name] = true
    local list = store:call(name, "list")
    if type(list) ~= "table" then return false end
    for i, x in pairs(list) do out[#out + 1] = { at = name, slot = i, k = store.key(x), n = x.count, name = x.name, saw = saw } end
    return true
  end
  for _, s in ipairs(cfg.stations) do
    if s.m == "create:cutting" and not look(s.tool, true) then return nil end
  end
  local inSaws = #out
  for _, s in ipairs(cfg.stations) do if not look(s.depot) then return nil end end
  -- A saw may have dropped its item between the two looks: then the depot's is the real one.
  if #out > inSaws then for _ = 1, inSaws do table.remove(out, 1) end end
  return out
end

local function wait(job, t, text)
  t.stuckAt = t.stuckAt or os.clock()
  job.note = text
end

-- A press or saw works as soon as the item is with it, so bringing it there IS the operation.
local function bring(store, st, op, item)
  if op.m == "create:cutting" then return store:call(item.at, "pushItems", st.tool, item.slot, 1, 1) end
  if item.at == st.depot and item.slot == 1 then return 1 end
  return store:call(item.at, "pushItems", st.depot, item.slot, 1, 1)
end

-- One look and at most one action. Returns true when something moved on.
local function step(J, job, t, w, s)
  local store, cfg, work = J.store, w.cfg, s.work
  local all = total(work)
  local op = opAt(work, t.at)
  local st = station(cfg, op.m, t.where)
  local want = op.tool and t.tool or op.i and s.ins[op.i].k
  local need = op.tool and 1 or op.n
  local tool = AUTO[op.m] and {} or inTool(store, st) -- before the depot, see the top of this file
  local found = tool and onBench(store, cfg)
  if not found then
    job.note, t.stuckAt = "Waiting for " .. (cfg.label or t.w), nil
    return
  end

  if #found == 0 then
    t.lost = t.lost or os.clock()
    if os.clock() - t.lost > 10 then
      t.phase, t.why = "clear", "the item on the depot disappeared"
      J:save()
    end
    return
  end
  t.lost = nil
  local item = found[1]

  -- Pressing or cutting twice in a row can happen between two looks; the item's own progress
  -- shows how far it really is.
  if AUTO[op.m] and #found == 1 and item.name == work.part and not item.saw then
    local d = store:call(item.at, "getItemDetail", item.slot)
    if type(d) == "table" and type(d.durability) == "number" and store.key(d) == item.k then
      local seen, at = math.floor(d.durability * 13 + 0.5), t.at
      while at < all - 1 and bar(at, all) < seen and AUTO[opAt(work, at).m] do at = at + 1 end
      if at > t.at and bar(at, all) == seen then
        t.at, t.before, t.fed, t.stuckAt = at, nil, nil, nil
        return J:save()
      end
    end
  end

  if t.fed then
    local changed = false
    for _, f in ipairs(found) do if f.k ~= t.before and not f.saw then changed = true end end
    if changed then
      -- The operation happened, exactly once.
      t.at, t.before, t.fed, t.again, t.stuckAt = t.at + 1, nil, nil, nil, nil
      t.guess, t.flips = nil, nil
      if t.at >= all then t.phase = "clear"
      elseif #found > 1 or item.name ~= work.part then
        t.phase, t.why = "clear", "it made " .. U.pretty(item.name) .. " too early"
      end
      return J:save()
    end
    if AUTO[op.m] then
      if not item.saw and store:locked(function() return bring(store, st, op, item) end) ~= 1 then
        wait(job, t, "Cannot move the item. " .. HINT[op.m])
      end
    else
      local have = 0
      for _, x in ipairs(tool) do if x.k == want then have = have + x.n end end
      if have >= need then t.again = nil
      else
        -- Seen twice to be sure; the supply was already set aside, so it is not counted again.
        t.again = (t.again or 0) + 1
        if t.again >= 2 then
          local got, why = store:locked(function() return store:extract(want, need - have, st.tool) end)
          if got > 0 then t.again = nil
          else wait(job, t, "Cannot give " .. U.pretty(want) .. " to " .. st.tool .. ": " .. tostring(why)) end
        end
      end
    end
    if os.clock() - (t.fedAt or 0) > SLOW then
      -- After a restart the item can look the same for two counts (the progress is coarse). Trying
      -- the next step is harmless: a step the item is not ready for does nothing to it.
      local low = t.guess or t.at
      if work.part and item.name == work.part and not item.saw and (t.flips or 0) < 6 then
        local to = AUTO[op.m] and t.at < all - 1 and bar(t.at + 1, all) == bar(low, all) and t.at + 1 or low
        if to ~= t.at then
          t.guess, t.flips, t.at, t.before, t.fed, t.again = low, (t.flips or 0) + 1, to, nil, nil, nil
          return J:save()
        end
      end
      wait(job, t, "Step " .. (t.at + 1) .. " of " .. all .. " is not happening. " .. HINT[op.m])
    end
    return
  end

  -- Prepare the next operation: the tool empty, the item in place.
  if item.saw then return end
  if #found > 1 or item.n > 1 then
    t.phase, t.why = "clear", "there is something else on the depot"
    return J:save()
  end
  for _, x in ipairs(tool) do
    if store:locked(function() return store:insert(st.tool, x.slot, x.k, x.n) end) < x.n then
      return wait(job, t, "Cannot empty " .. st.tool .. " (remove its filter; is storage full?)")
    end
    return true
  end
  if not AUTO[op.m] and (item.at ~= st.depot or item.slot ~= 1) then
    if store:locked(function() return store:call(item.at, "pushItems", st.depot, item.slot, 1, 1) end) ~= 1 then
      return wait(job, t, "Cannot move the item to " .. st.depot)
    end
    t.where = st.depot
    return true
  end
  if op.tool then
    want = J:toolFor(job, op)
    if not want then return wait(job, t, "No " .. U.pretty(op.tool[1]) .. " in the storage") end
    t.tool = want
    if (job.res[want] or 0) > 0 then job.res[want] = job.res[want] > 1 and job.res[want] - 1 or nil end
  end
  t.where, t.before, t.fed, t.fedAt, t.again = st.depot, item.k, true, os.clock(), nil
  if want and not op.tool then
    local left = (t.hold[want] or 0) - op.n
    t.hold[want] = left > 0 and left or nil
  end
  -- Saved before anything moves: after a restart, the look above tells what happened.
  if not J:save() then return end
  store:locked(function()
    if AUTO[op.m] then bring(store, st, op, item) else store:extract(want, need, st.tool) end
  end)
  return true
end

-- Write down what is on the bench before clearing it, so a restart in the middle of clearing
-- still knows what was made.
local function snapshot(J, w, t)
  local found = onBench(J.store, w.cfg)
  if not found then return end
  t.out = {}
  for _, f in ipairs(found) do t.out[f.k] = (t.out[f.k] or 0) + f.n end
  return J:save()
end

--- Work on a bench task for a few seconds.
function B.run(J, job, t)
  local s, store, w = job.steps[t.step], J.store, J.workers[t.w]
  if not w or not w.cfg or not w.cfg.stations then job.note = "Waiting for " .. t.w return end
  if not J:ask(t.w, { t = "run", task = t.id }) then job.note, t.stuckAt = "Waiting for " .. t.w, nil return end
  local work = s.work
  if t.state == "load" then
    local base = s.ins[work.base or 1].k
    local st = station(w.cfg, work.ops[1].m)
    local got, why = store:locked(function() return store:extract(base, 1, st.depot, 1) end)
    if got < 1 then
      t.phase, t.state = "clear", "bench"
      J:failed(job, "Could not put " .. U.pretty(base) .. " on " .. st.depot .. ": " .. tostring(why), true)
      J:save()
    else
      -- From here on this task looks after its own ingredients.
      t.hold = {}
      for _, i in ipairs(s.ins) do
        t.hold[i.k] = (t.hold[i.k] or 0) + i.n
        job.res[i.k] = (job.res[i.k] or 0) > i.n and job.res[i.k] - i.n or nil
      end
      t.hold[base] = t.hold[base] > 1 and t.hold[base] - 1 or nil
      t.state, t.phase, t.at, t.where, t.taken = "bench", "work", 0, st.depot, true
      if AUTO[work.ops[1].m] then t.before, t.fed, t.fedAt = base, true, os.clock() end
    end
    if not J:save() then return end
  end
  t.hold = t.hold or {}
  local stop = os.clock() + (J.crowd and 1 or TURN) -- others wait for the end of this turn
  while t.phase == "work" and os.clock() < stop and not store.cfg.stopped and not job.gone do
    local before = t.stuckAt
    if step(J, job, t, w, s) then
      t.stuckAt = nil
      job.note = "Step " .. math.min(t.at + 1, total(work)) .. " of " .. total(work) .. " on " .. (w.cfg.label or t.w)
    else
      if before == t.stuckAt and t.stuckAt and os.clock() - t.stuckAt > STUCK and job.state == "run" and not job.cancel then
        job.state = "paused"
        J:save()
        return
      end
      sleep(0.15)
    end
    if J.halted then return end
  end
  if t.phase == "clear" and not job.gone then
    if not t.out and not snapshot(J, w, t) then job.note = J.halted or "Waiting for " .. (w.cfg.label or t.w) return end
    local reached, stuck = J:collect(w, t, s, true)
    local now = J:contents(w)
    if not reached or not now then job.note = "Waiting for " .. (w.cfg.label or t.w) return end
    if now ~= "" then
      job.note = stuck and "Cannot empty " .. (w.cfg.label or t.w) .. " (storage full, deployer filter, or a saw still cutting)" or job.note
      return
    end
    B.finish(J, job, t, s)
    J:ask(t.w, { t = "stop" })
  end
end

-- The bench is empty again: book what came out and give back what was not used.
function B.finish(J, job, t, s)
  for i, x in ipairs(job.tasks) do if x == t then table.remove(job.tasks, i) break end end
  local main = s.outs[1].k
  local got = t.got or {}
  for k, n in pairs(t.out or {}) do got[k] = math.max(got[k] or 0, n) end
  local complete = t.at and t.at >= total(s.work) or (got[main] or 0) > 0
  for k, n in pairs(t.hold or {}) do job.res[k] = (job.res[k] or 0) + n end
  if complete then
    s.done = s.done + 1
    job.tries = (job.tries or 0) + 1
    if not t.taken then job.replan = true end -- finished before it was even written down as started
    if (got[main] or 0) == 0 then
      job.misses = (job.misses or 0) + 1
      -- With a sure result, or far too much bad luck, something is wrong with the set-up.
      if not s.luck or job.misses >= math.ceil(6 / (s.chance or 1)) then J:failed(job, t.w .. " made no " .. U.pretty(main), true) end
    else job.misses, job.fails = nil, 0 end
  elseif t.taken then
    J:failed(job, (t.why or "interrupted") .. " (" .. t.w .. ")", true)
  end
  for _, o in ipairs(s.outs) do
    local n = got[o.k] or 0
    if n > 0 then
      if o.k == job.key then job.made = job.made + n end
      local keep = math.min(n, J.demand(job, o.k) - (job.res[o.k] or 0))
      if keep > 0 then job.res[o.k] = (job.res[o.k] or 0) + keep end
    end
  end
  if complete and (job.fails or 0) == 0 then job.note = nil end
  J:settled(t.w)
  J:save()
end

return B
