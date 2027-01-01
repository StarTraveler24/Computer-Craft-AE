-- Works out how to craft something: every step, what it uses and what is missing.
-- Pure calculation: moves nothing and changes nothing outside its own result.
local bench = require("csn.bench")
local U = require("csn.util")
local P = {}
local BUDGET = 4000
local MAX_CHOICES = 6
local FIRST, AROUND = 1200, 700 -- steps of the first search, and things looked at when that fails

-- What stays behind when something is used up in a crafting grid (Minecraft 1.21.1, Items.java). The
-- recipe export does not say so; containers of other mods are stored when they turn up, not planned.
P.EMPTY = { ["minecraft:water_bucket"] = "minecraft:bucket", ["minecraft:lava_bucket"] = "minecraft:bucket", ["minecraft:milk_bucket"] = "minecraft:bucket",
  ["minecraft:honey_bottle"] = "minecraft:glass_bottle", ["minecraft:dragon_breath"] = "minecraft:glass_bottle" }

-- Fluids share one namespace with items; "~" in front marks a fluid.
local function fluidKey(x) return "~" .. x.f end

--- ctx: make(name, isFluid) -> recipes or nil, err;  free(key) -> amount;  can(recipe) -> bool, why not;
--- worn(name) -> uses left in started tools, whether a whole or a started one is there (optional)
function P.plan(ctx, target, count)
  local extra, use, missing, steps, made = {}, {}, {}, {}, {}
  local undoLog, limit, problem = {}, FIRST, nil
  local budget, known, why = limit, {}, {}
  -- Second search: what each thing costs to get, and each recipe (see survey below).
  local cost, price

  local function set(t, k, v)
    undoLog[#undoLog + 1] = { t, k, t[k] }
    t[k] = v
  end
  local function undo(mark)
    for i = #undoLog, mark + 1, -1 do
      local u = undoLog[i]
      u[1][u[2]] = u[3]
      undoLog[i] = nil
    end
  end
  local function free(k) return (extra[k] or 0) + math.max(0, ctx.free(k) - (use[k] or 0)) end

  -- Recipes that reliably give exactly this item and that something here can carry out.
  local function candidates(key)
    if known[key] then return known[key] end
    local out = {}
    known[key] = out
    if key:find("#", 1, true) then
      why[key] = { "this one has data of its own (damage, enchantment, contents). Only the plain item can be crafted" }
      return out
    end
    local isFluid = key:sub(1, 1) == "~"
    local list, err = ctx.make(isFluid and key:sub(2) or key, isFluid)
    if not list then problem = err return out end
    for _, r in ipairs(list) do
      local gives, luck = 0, nil
      local ok, no = ctx.can(r)
      local main = r.o[1]
      -- A product that is only likely: plan with the average, count what really arrives.
      if main.c and main.c >= 0.05 and r.m ~= "crafting" and not main.nbt and not main.v and main.n > 0
        and (isFluid and main.f == key:sub(2) or not isFluid and main.i == key) then
        gives, luck = main.n * main.c, true
      end
      for _, o in ipairs(r.o) do
        if (isFluid and o.f == key:sub(2) or not isFluid and o.i == key) and not o.c then
          luck = nil
          if o.nbt or o.v or o.n <= 0 then ok, no = false, no or "it comes with data of its own (colour, charge, kind), which CSN cannot order" else gives = gives + o.n end
        end
      end
      if gives == 0 and ok then ok, no = false, "only left over by chance, from making " .. U.pretty(main.i or main.f) end
      for _, i in ipairs(r["in"]) do if i.nbt or i.n <= 0 then ok, no = false, no or "it needs an ingredient with special data" end end
      if ok and gives > 0 then out[#out + 1] = { r = r, gives = gives, luck = luck }
      elseif not ok and no then
        why[key] = why[key] or {}
        local seen = #why[key] >= 3
        for _, x in ipairs(why[key]) do seen = seen or x == no end
        if not seen then table.insert(why[key], no) end
      end
    end
    table.sort(out, function(a, b)
      local ca, cb = a.r.m == "crafting", b.r.m == "crafting"
      if ca ~= cb then return ca end
      if (a.luck or false) ~= (b.luck or false) then return not a.luck end
      return a.r.id < b.r.id
    end)
    return out
  end

  -- The recipes worth trying for something, best first.
  local function choices(key)
    local list, out = candidates(key), {}
    for i, c in ipairs(list) do out[i] = c if price then c.at = i end end
    if price then
      table.sort(out, function(a, b)
        local pa, pb = price[a] or 5, price[b] or 5
        if pa ~= pb then return pa < pb end
        return a.at < b.at
      end)
      -- Nothing in stock leads there: follow the shortest way and say what it lacks.
      if out[1] and (price[out[1]] or 5) >= 1 then out = { out[1] } end
    end
    for i = #out, MAX_CHOICES + 1, -1 do out[i] = nil end
    return out
  end

  local function options(r, ing)
    if ing.f then
      local o = { fluidKey(ing) }
      for _, f in ipairs(ing.alt or {}) do o[#o + 1] = "~" .. f end
      return o
    end
    return ing.i and { ing.i } or r.groups[ing.g].items
  end

  -- The best stocked choice and how many runs it covers, or nil when none is in stock.
  local function pick(opts, each, runs)
    local best, amount = opts[1], -1
    for _, k in ipairs(opts) do
      local n = free(k)
      if n > amount then best, amount = k, n end
    end
    if amount >= each * runs then return best, runs end
    if amount >= each then return best, math.floor(amount / each) end
    if #opts == 1 then return opts[1], runs end
  end

  -- Turtle slots for a recipe's grid: { [ingredient index] = { slot, ... } }
  -- (or, with width 16, cells of a mechanical crafter wall)
  local function cells(r, width)
    local out, next = {}, 1
    if r.grid then
      for y, row in ipairs(r.grid) do
        for x = 1, #row do
          local b = row:byte(x)
          if b ~= 46 then
            local i = b <= 90 and b - 64 or b - 70
            out[i] = out[i] or {}
            table.insert(out[i], (y - 1) * width + x)
          end
        end
      end
    else
      for i, ing in ipairs(r["in"]) do
        out[i] = {}
        for _ = 1, ing.n do
          table.insert(out[i], math.floor((next - 1) / 3) * 4 + (next - 1) % 3 + 1)
          next = next + 1
        end
      end
    end
    return out
  end

  local need
  -- None of the choices is in stock: take the first that can be made from what is, for
  -- example birch planks when there are only birch logs. Returns the choice and what it lacks.
  local failed, looped, held = {}, false, {}
  local function make(opts, n, stack)
    local plain, best, short = {}, nil, nil
    for _, k in ipairs(opts) do if k:find("^~?minecraft:") then plain[#plain + 1] = k end end
    for _, k in ipairs(opts) do if not k:find("^~?minecraft:") then plain[#plain + 1] = k end end
    if cost then
      local place = {}
      for i, k in ipairs(plain) do place[k] = i end
      table.sort(plain, function(a, b)
        local ca, cb = cost[a] or 5, cost[b] or 5
        -- Of things that are all missing, name what an ordinary one is made of.
        if ca >= 1 and cb >= 1 then
          ca = ca - (a:find("^~?minecraft:") and 0.01 or 0) - (#candidates(a) > 0 and 0.02 or 0)
          cb = cb - (b:find("^~?minecraft:") and 0.01 or 0) - (#candidates(b) > 0 and 0.02 or 0)
        end
        if ca ~= cb then return ca < cb end
        return place[a] < place[b]
      end)
      local near = {}
      for i, k in ipairs(plain) do if i == 1 or (cost[k] or 5) < 1 then near[#near + 1] = k end end
      plain = near
    end
    local tries, before = 0, looped
    for _, k in ipairs(plain) do
      if tries >= 16 then break end
      if #choices(k) == 0 then
        if not best or n < short then best, short = k, n end
      elseif not (failed[k] and n >= failed[k]) then
        tries, looped = tries + 1, false
        local mark = #undoLog
        local lacks = need(k, n, stack)
        if lacks == 0 then looped = before return k, 0 end
        undo(mark)
        -- Remember dead ends, unless it only failed because we are already making it.
        if not looped then failed[k] = math.min(failed[k] or n, n) end
        before = before or looped
        if not best or lacks < short then best, short = k, lacks end
      end
    end
    looped = before
    best = best or plain[1]
    return best, need(best, n, stack)
  end

  -- Reserve what a deployer holds while it works: it comes back, but it has to be there.
  local function tool(op, runs, stack)
    local whole, best = -1, op.tool[1]
    local uses, there = 0, false
    for _, k in ipairs(op.tool) do
      local left, some = 0, false
      if ctx.worn then left, some = ctx.worn(k) end
      uses, there = uses + left, there or some
      if free(k) > whole then whole, best = free(k), k end
    end
    if not op.uses then
      if there or held[best] then return 0 end
      set(held, best, true)
    end
    local n = op.uses and math.ceil(math.max(0, runs - uses) / op.uses) or 1
    if n <= 0 then return 0 end
    if whole >= n then return need(best, n, stack), best, n end
    local k, lacks = make(op.tool, n, stack)
    return lacks, k, n
  end

  local function miss(k, n) set(missing, k, (missing[k] or 0) + n) return n end

  local function try(c, key, n, stack)
    local r, short = c.r, 0
    local left = math.ceil(n / c.gives)
    local at = r.m == "crafting" and cells(r, 4) or r.m == "create:mechanical_crafting" and r.grid and cells(r, 16) or {}
    while left > 0 do
      budget = budget - 1
      if budget <= 0 then return short + miss(key, left * c.gives) end
      local runs, chosen = left, {}
      for i, ing in ipairs(r["in"]) do
        if not ing.keep then
          local k, can = pick(options(r, ing), ing.n, left)
          chosen[i] = k or false
          runs = math.min(runs, can or runs)
        end
      end
      local step = { id = r.id, m = r.m, heat = r.heat, runs = runs, done = 0, ins = {}, outs = {},
        work = r.m ~= "crafting" and bench.ops(r) or nil, mode = r.mode, overlap = r.overlap, luck = c.luck, chance = c.luck and c.gives / r.o[1].n or nil, main = r.o[1].f and "~" .. r.o[1].f or r.o[1].i,
        wide = r.grid and #r.grid[1], high = r.grid and #r.grid }
      for i, ing in ipairs(r["in"]) do
        if chosen[i] ~= nil then
          local lacks
          if chosen[i] then lacks = need(chosen[i], ing.n * runs, stack)
          else chosen[i], lacks = make(options(r, ing), ing.n * runs, stack) end
          short = short + lacks
          step.ins[#step.ins + 1] = { k = chosen[i], n = ing.n, cells = at[i] }
        end
      end
      local op = step.work and step.work.ops[1]
      if op and op.tool then
        local lacks, k, n = tool(op, runs, stack)
        short = short + lacks
        if k then step.tools = { k = k, n = n } end
      end
      for at, o in ipairs(r.o) do
        local k = o.f and fluidKey(o) or o.i
        if c.luck and at == 1 then
          step.outs[#step.outs + 1] = { k = k, n = o.n }
          set(extra, k, (extra[k] or 0) + c.gives * runs)
        elseif not o.c and not o.nbt and not o.v and o.n > 0 then
          step.outs[#step.outs + 1] = { k = k, n = o.n }
          set(extra, k, (extra[k] or 0) + o.n * runs)
        else
          step.maybe = step.maybe or {}
          step.maybe[#step.maybe + 1] = k
        end
      end
      -- Empty buckets and bottles come back.
      for _, i in ipairs(step.ins) do
        local k = P.EMPTY[i.k]
        if k and r.m == "crafting" then
          step.outs[#step.outs + 1] = { k = k, n = i.n, back = true }
          set(extra, k, (extra[k] or 0) + i.n * runs)
        elseif k then
          step.maybe = step.maybe or {}
          step.maybe[#step.maybe + 1] = k
        end
      end
      set(steps, #steps + 1, step)
      left = left - runs
    end
    set(extra, key, math.max(0, math.floor(extra[key] - n + 1e-6)))
    return short
  end

  function need(key, n, stack, fresh)
    if limit - budget > 0 and budget % 100 == 0 then
      os.queueEvent("csn_yield") os.pullEvent("csn_yield")
    end
    if not fresh then
      local e = math.min(extra[key] or 0, n)
      if e > 0 then set(extra, key, extra[key] - e) n = n - e end
      local s = math.min(math.max(0, ctx.free(key) - (use[key] or 0)), n)
      if s > 0 then set(use, key, (use[key] or 0) + s) n = n - s end
      if n <= 0 then return 0 end
    end
    if stack[key] then
      looped = true
      why[key] = why[key] or { "it takes one to make one" }
    end
    if stack[key] or stack.depth > 24 or budget <= 0 then return miss(key, n) end
    local list = choices(key)
    if #list == 0 then return miss(key, n) end
    stack[key], stack.depth = true, stack.depth + 1
    local result, best, bestShort
    if #list == 1 then
      result = try(list[1], key, n, stack)
    else
      for _, c in ipairs(list) do
        local mark = #undoLog
        local short = try(c, key, n, stack)
        if short == 0 then result = 0 break end
        undo(mark)
        if not best or short < bestShort then best, bestShort = c, short end
      end
      result = result or try(best, key, n, stack)
    end
    stack[key], stack.depth = nil, stack.depth - 1
    return result
  end

  -- Everything around the target, with what it takes to get it: (almost) nothing if it is in stock or can be
  -- made from stock, otherwise one for each raw material that is not there.
  local function parts(c)
    if not c.parts then
      c.parts = {}
      for _, ing in ipairs(c.r["in"]) do if not ing.keep then c.parts[#c.parts + 1] = options(c.r, ing) end end
      local op = c.r.m ~= "crafting" and (bench.ops(c.r) or { ops = {} }).ops[1]
      if op and op.tool then c.parts[#c.parts + 1] = op.tool end
    end
    return c.parts
  end
  local function there(k)
    if ctx.free(k) > 0 then return true end
    if ctx.worn and k:sub(1, 1) ~= "~" then return select(2, ctx.worn(k)) end
  end
  local function survey()
    local list, seen = { target }, { [target] = true }
    local at = 1
    while at <= #list and at <= AROUND do
      for _, c in ipairs(candidates(list[at])) do
        for _, opts in ipairs(parts(c)) do
          for _, k in ipairs(opts) do if not seen[k] then seen[k] = true list[#list + 1] = k end end
        end
      end
      if at % 20 == 0 then os.queueEvent("csn_yield") os.pullEvent("csn_yield") end
      at = at + 1
    end
    cost, price = {}, {}
    for n, k in ipairs(list) do
      cost[k] = k ~= target and there(k) and 0 or n >= at and 5 or #candidates(k) == 0 and 1 or math.huge
    end
    local changed, rounds = true, 0
    while changed and rounds < 40 do
      changed, rounds = false, rounds + 1
      for n = math.min(at - 1, #list), 1, -1 do
        local k = list[n]
        for _, c in ipairs(candidates(k)) do
          local sum = 0
          for _, opts in ipairs(parts(c)) do
            local low = math.huge
            for _, o in ipairs(opts) do low = math.min(low, cost[o]) end
            sum = sum + low
          end
          sum = sum + 0.001 -- of two ways that work, the shorter one
          price[c] = sum
          if sum < cost[k] then cost[k], changed = sum, true end
        end
      end
      os.queueEvent("csn_yield") os.pullEvent("csn_yield")
    end
  end

  local craftable = #candidates(target) > 0
  need(target, count, { depth = 0 }, true)
  if not problem and craftable and next(missing) then
    local old = { extra, use, missing, steps, budget }
    survey()
    extra, use, missing, steps, undoLog = {}, {}, {}, {}, {}
    failed, looped, held = {}, false, {}
    limit, budget = BUDGET, BUDGET
    need(target, count, { depth = 0 }, true)
    local function kinds(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
    if next(missing) and old[5] > 0 and (budget <= 0 or kinds(old[3]) < kinds(missing)) then extra, use, missing, steps, budget = table.unpack(old) end
  end
  if problem then return nil, problem end
  return { key = target, count = count, steps = steps, use = use, missing = missing, why = why,
    craftable = craftable, tooBig = budget <= 0 }
end

return P
