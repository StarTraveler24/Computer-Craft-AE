-- Works out how to craft something: every step, what it uses and what is missing.
-- Pure calculation: moves nothing and changes nothing outside its own result.
local bench = require("csn.bench")
local P = {}
local BUDGET = 4000
local MAX_CHOICES = 6

-- Fluids share one namespace with items; "~" in front marks a fluid.
local function fluidKey(x) return "~" .. x.f end

--- ctx: make(name, isFluid) -> recipes or nil, err;  free(key) -> amount;  can(recipe) -> bool
function P.plan(ctx, target, count)
  local extra, use, missing, steps, made = {}, {}, {}, {}, {}
  local undoLog, budget, problem = {}, BUDGET, nil
  local known = {}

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
    if key:find("#", 1, true) then return out end
    local isFluid = key:sub(1, 1) == "~"
    local list, err = ctx.make(isFluid and key:sub(2) or key, isFluid)
    if not list then problem = err return out end
    for _, r in ipairs(list) do
      local gives, ok, luck = 0, ctx.can(r), nil
      local main = r.o[1]
      -- A product that is only likely: plan with the average, count what really arrives.
      if main.c and main.c >= 0.05 and r.m ~= "crafting" and not main.nbt and not main.v and main.n > 0
        and (isFluid and main.f == key:sub(2) or not isFluid and main.i == key) then
        gives, luck = main.n * main.c, true
      end
      for _, o in ipairs(r.o) do
        if (isFluid and o.f == key:sub(2) or not isFluid and o.i == key) and not o.c then
          luck = nil
          if o.nbt or o.v or o.n <= 0 then ok = false else gives = gives + o.n end
        end
      end
      for _, i in ipairs(r["in"]) do if i.nbt or i.n <= 0 then ok = false end end
      if ok and gives > 0 then out[#out + 1] = { r = r, gives = gives, luck = luck } end
    end
    table.sort(out, function(a, b)
      local ca, cb = a.r.m == "crafting", b.r.m == "crafting"
      if ca ~= cb then return ca end
      if (a.luck or false) ~= (b.luck or false) then return not a.luck end
      return a.r.id < b.r.id
    end)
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
  local failed, looped = {}, false
  local function make(opts, n, stack)
    local plain, best, short = {}, nil, nil
    for _, k in ipairs(opts) do if k:find("^~?minecraft:") then plain[#plain + 1] = k end end
    for _, k in ipairs(opts) do if not k:find("^~?minecraft:") then plain[#plain + 1] = k end end
    local tries, before = 0, looped
    for _, k in ipairs(plain) do
      if tries >= 16 then break end
      if #candidates(k) == 0 then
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
      set(steps, #steps + 1, step)
      left = left - runs
    end
    set(extra, key, math.max(0, math.floor(extra[key] - n + 1e-6)))
    return short
  end

  function need(key, n, stack, fresh)
    if BUDGET - budget > 0 and budget % 100 == 0 then
      os.queueEvent("csn_yield") os.pullEvent("csn_yield")
    end
    if not fresh then
      local e = math.min(extra[key] or 0, n)
      if e > 0 then set(extra, key, extra[key] - e) n = n - e end
      local s = math.min(math.max(0, ctx.free(key) - (use[key] or 0)), n)
      if s > 0 then set(use, key, (use[key] or 0) + s) n = n - s end
      if n <= 0 then return 0 end
    end
    if stack[key] then looped = true end
    if stack[key] or stack.depth > 24 or budget <= 0 then return miss(key, n) end
    local list = candidates(key)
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

  local craftable = #candidates(target) > 0
  need(target, count, { depth = 0 }, true)
  if problem then return nil, problem end
  return { key = target, count = count, steps = steps, use = use, missing = missing,
    craftable = craftable, tooBig = budget <= 0 }
end

return P
