-- A small world of computers, chests, tanks, turtles and machines on one cable.
-- Chest calls take a game tick and answer through events, exactly where real bugs hide.
local W = {}
local TICK = 0.05

function W.new(opts)
  local w = { blocks = {}, computers = {}, now = 0, tasks = {}, dropped = 0, ops = 0, recipes = opts.recipes,
    http = opts.http, max = opts.max or {}, disk = 1000000, order = {}, log = {} }
  return setmetatable(w, { __index = W })
end

function W:chest(name, type, size, items, extra)
  local b = { name = name, type = type, size = size, slots = {}, here = true }
  for i, s in pairs(items or {}) do b.slots[i] = { name = s[1], count = s[2], nbt = s[3] } end
  for k, v in pairs(extra or {}) do b[k] = v end
  self.blocks[name] = b
  self.order[#self.order + 1] = name
  return b
end
function W:tank(name, type, fluid, amount, cap)
  local b = { name = name, type = type, tank = { name = fluid, amount = amount or 0 }, cap = cap or 16000, here = true }
  self.blocks[name] = b
  self.order[#self.order + 1] = name
  return b
end
function W:stack(name) return self.max[name] or 64 end

local function put(w, b, name, nbt, n, slot)
  local moved = 0
  local function into(i)
    local s = b.slots[i]
    if n > 0 and (not s or s.name == name and s.nbt == nbt) then
      local k = math.min(n, w:stack(name) - (s and s.count or 0))
      if k > 0 then
        b.slots[i] = s or { name = name, count = 0, nbt = nbt, at = nbt and tonumber(nbt:match("^step(.*)")) }
        b.slots[i].count, n, moved = b.slots[i].count + k, n - k, moved + k
      end
    end
  end
  if slot then into(slot) else
    for i = 1, b.size do if b.slots[i] then into(i) end end
    for i = 1, b.size do into(i) end
  end
  return moved
end
W.put = put
local function take(b, i, n)
  b.slots[i].count = b.slots[i].count - n
  if b.slots[i].count <= 0 then b.slots[i] = nil end
end
-- Create's crafters hold one item each and never give it back.
local function crafter(b) return b.type == "create:mechanical_crafter" end
-- Create 6.0.10: a depot takes an item only in slot 1 and only while wholly empty, a deployer has
-- one hand, a saw takes one item and never gives anything back.
local function move(w, from, slot, to, limit, toSlot)
  w.moves = (w.moves or 0) + 1
  local s = from.slots[slot]
  if not s or crafter(from) or from.type == "create:mechanical_saw" then return 0 end
  if to.type == "create:depot" then
    if (toSlot or 1) ~= 1 or next(to.slots) then return 0 end
    toSlot = 1
  elseif to.type == "create:mechanical_saw" then
    if (toSlot or 1) ~= 1 or next(to.slots) then return 0 end
    toSlot, limit = 1, 1
  end
  if crafter(to) then if next(to.slots) then return 0 end limit = 1 end
  local moved = put(w, to, s.name, s.nbt, math.min(limit or 64, s.count), toSlot)
  if moved > 0 then take(from, slot, moved) end
  return moved
end
local function flow(from, to, limit, name)
  local a, b = from.tank, to.tank
  if a.amount <= 0 or name and a.name ~= name or b.amount > 0 and b.name ~= a.name then return 0 end
  local n = math.min(limit or 1e9, a.amount, to.cap - b.amount)
  a.amount, b.amount = a.amount - n, b.amount + n
  if n > 0 then b.name = a.name end
  return n
end

local methods = {}
function methods.size(w, b) return b.size end
function methods.list(w, b)
  local out = {}
  for i, s in pairs(b.slots) do out[i] = { name = s.name, count = s.count, nbt = s.nbt } end
  return out
end
function methods.getItemDetail(w, b, i)
  local s = b.slots[i]
  return s and { name = s.name, count = s.count, nbt = s.nbt, maxCount = w:stack(s.name),
    durability = s.at and math.floor(13 * s.at + 0.5) / 13 or nil } or nil
end
local function other(w, name)
  local b = w.blocks[name]
  if not b or not b.here then error("Target '" .. tostring(name) .. "' does not exist", 0) end
  return b
end
function methods.pushItems(w, b, to, slot, limit, toSlot) return move(w, b, slot, other(w, to), limit, toSlot) end
function methods.pullItems(w, b, from, slot, limit, toSlot) return move(w, other(w, from), slot, b, limit, toSlot) end
function methods.tanks(w, b) return b.tank.amount > 0 and { { name = b.tank.name, amount = b.tank.amount } } or {} end
function methods.pushFluid(w, b, to, limit, name) return flow(b, other(w, to), limit, name) end
function methods.pullFluid(w, b, from, limit, name) return flow(other(w, from), b, limit, name) end
local MOVES = { pushItems = true, pullItems = true, pushFluid = true, pullFluid = true }

local function copy(v)
  if type(v) ~= "table" then return v end
  local o = {}
  for k, x in pairs(v) do o[k] = copy(x) end
  return o
end

-- ------------------------------------------------------------- computers

function W:computer(name, program, args, kind)
  local c = { name = name, program = program, args = args or {}, files = {}, id = #self.computers + 1, w = self, kind = kind }
  if kind == "turtle" then self:chest(name, "computercraft:turtle_advanced", 16, {}, { turtle = true }) end
  self.computers[#self.computers + 1] = c
  c.net = name
  self:boot(c)
  return c
end

function W:queue(c, ...) if c.on and #c.events < 256 then c.events[#c.events + 1] = table.pack(...) end end

function W:kill(c)
  c.on, c.co, c.events, c.timers = false, nil, {}, {}
end

function W:boot(c)
  local w = self
  c.on, c.events, c.timers, c.started, c.tid = true, {}, {}, w.now, 0
  local env = setmetatable({}, { __index = function(_, k) return W.base[k] end })
  env._G, env._ENV = env, env
  c.env = env
  local function norm(p) return (p:gsub("^/+", ""):gsub("//+", "/")) end
  local function used() local n = 0 for _, s in pairs(c.files) do n = n + #s end return n end
  local function step(what)
    if c ~= w.victim then return end
    w.ops = w.ops + 1
    if w.ops == w.killAt then w.killed = what w:kill(c) c.reboot = w.now + 3 coroutine.yield("dead") end
  end
  local fs = {}
  env.fs = fs
  function fs.isDir(p) p = norm(p) .. "/" for k in pairs(c.files) do if k:sub(1, #p) == p then return true end end return false end
  function fs.exists(p) p = norm(p) return c.files[p] ~= nil or fs.isDir(p) or (p:sub(1, 4) == "rom/" and hostRead(ROM .. "/" .. p) ~= nil) end
  function fs.getDir(p) return norm(p):match("^(.*)/[^/]*$") or "" end
  function fs.makeDir() end
  function fs.getFreeSpace() return w.disk - used() end
  function fs.combine(...) return norm(table.concat({ ... }, "/")) end
  function fs.list(p) p = norm(p) .. "/" local o = {} for k in pairs(c.files) do if k:sub(1, #p) == p then o[#o + 1] = k:sub(#p + 1) end end return o end
  function fs.delete(p) step("delete " .. p) c.files[norm(p)] = nil step("deleted " .. p) end
  function fs.move(a, b) a, b = norm(a), norm(b) if c.files[b] then error("File exists", 0) end c.files[b], c.files[a] = c.files[a], nil step("saved " .. b) end
  function fs.open(p, mode)
    p = norm(p)
    if mode:sub(1, 1) == "r" then
      local s = c.files[p] or (p:sub(1, 4) == "rom/" and hostRead(ROM .. "/" .. p)) or nil
      return s and { readAll = function() return s end, close = function() end }
    end
    c.files[p] = ""
    step("open " .. p)
    return { write = function(s)
      if used() + #s > w.disk then error("Out of space", 0) end
      c.files[p] = c.files[p] .. s:sub(1, math.floor(#s / 2)) step("half " .. p)
      c.files[p] = c.files[p] .. s:sub(math.floor(#s / 2) + 1)
    end, close = function() end }
  end
  function env.load(s, n, m, e) return W.base.load(s, n, m or "t", e or env) end
  function env.loadfile(p, m, e) local f = fs.open(p, "r") if not f then return nil, "File not found" end return env.load(f.readAll(), "@" .. p, "t", e) end
  function env.dofile(p) return assert(env.loadfile(p))() end
  local os = {}
  env.os = os
  os.pullEventRaw = coroutine.yield
  function os.pullEvent(f) local r = table.pack(coroutine.yield(f)) if r[1] == "terminate" then error("Terminated", 0) end return table.unpack(r, 1, r.n) end
  function os.startTimer(s) c.tid = c.tid + 1 c.timers[c.tid] = w.now + math.max(1, math.floor(s / TICK + 0.5)) return c.tid end
  function os.cancelTimer(i) c.timers[i] = nil end
  function os.queueEvent(...) w:queue(c, ...) end
  function os.clock() return (w.now - c.started) * TICK end
  function os.epoch() return 1000000 + w.now * 50 end
  function os.getComputerID() return c.id end
  function env.sleep(s) local t = os.startTimer(s or 0) repeat local _, x = os.pullEvent("timer") until x == t end
  os.sleep = env.sleep
  function os.reboot() w:kill(c) c.reboot = w.now + 3 coroutine.yield("dead") end
  local function onMain(fn, what)
    c.tid = c.tid + 1
    local id = c.tid
    w.tasks[#w.tasks + 1] = { c = c, id = id, fn = fn, what = what, on = c.started }
    while true do
      local _, got, ok, r = coroutine.yield("task_complete")
      if got == id then if not ok then error(r, 0) end return table.unpack(r, 1, r.n) end
    end
  end
  local modem = {}
  function modem.isWireless() return false end
  function modem.open() c.open = true end
  function modem.transmit(ch, reply, msg)
    msg = copy(msg)
    if w.lose and w.lose(msg) then return end
    for _, o in ipairs(w.computers) do if o ~= c and o.open and w:connected(o) and w:connected(c) then w:queue(o, "modem_message", "back", ch, reply, copy(msg), 1) end end
  end
  function modem.getNameLocal() return c.net end
  function modem.getNamesRemote()
    local o = {}
    for _, n in ipairs(w.order) do local b = w.blocks[n] if b.here and n ~= c.name then o[#o + 1] = n end end
    return o
  end
  function modem.getTypeRemote(n)
    local b = w.blocks[n]
    if not b or not b.here then return nil end
    if b.turtle then return "turtle" end
    if b.slots then return b.type, "inventory" end
    return b.type, "fluid_storage"
  end
  function modem.hasTypeRemote(n, t) for _, x in ipairs({ modem.getTypeRemote(n) }) do if x == t then return true end end return false end
  function modem.getMethods() return {} end
  function modem.callRemote(n, m, ...)
    local a = table.pack(...)
    return onMain(function()
      local b = w.blocks[n]
      if not b or not b.here then error("No such peripheral", 0) end
      if b.turtle or not (b.slots and not m:find("[Ff]luid") and m ~= "tanks" or b.tank and (m:find("Fluid") or m == "tanks")) then error("No such method " .. m, 0) end
      local real = b.alias and w.blocks[b.alias] or b
      return methods[m](w, real, table.unpack(a, 1, a.n))
    end, MOVES[m] and m .. " " .. n or nil)
  end
  local sides = { back = modem, top = c.monitor }
  env.peripheral = { getMethods = function(n)
      if sides[n] then local o = {} for k in pairs(sides[n]) do o[#o + 1] = k end return o end
      return w.blocks[n].slots and { "size", "list", "getItemDetail", "pushItems", "pullItems" } or { "tanks", "pushFluid", "pullFluid" }
    end, getNames = function() return c.monitor and { "back", "top" } or { "back" } end,
    hasType = function(n, t) return t == (n == "back" and "modem" or "monitor") end,
    getType = function(n) return n == "back" and "modem" or "monitor" end,
    call = function(n, m, ...) return sides[n][m](...) end, wrap = function(n) return sides[n] end }
  if c.whole then
    local p = env.peripheral
    p.getNames = function() local o = { "back" } for _, n in ipairs(modem.getNamesRemote()) do if not w.blocks[n].turtle then o[#o + 1] = n end end return o end
    p.getType = function(n) if n == "back" then return "modem", "peripheral_hub" end return modem.getTypeRemote(n) end
    p.hasType = function(n, t) for _, x in ipairs({ p.getType(n) }) do if x == t then return true end end return false end
    p.call = function(n, m, ...) if n == "back" then return modem[m](...) end return modem.callRemote(n, m, ...) end
    modem.isPresentRemote = function(n) return w.blocks[n] ~= nil end
  end
  env.http = w.http and { get = w.http } or nil
  env.settings = { get = function(_, d) return d end, set = function() end, save = function() end }
  env.redstone = { setOutput = function(_, v) if v and not c.redstone then c.pulses = (c.pulses or 0) + 1 end c.redstone = v end,
    getSides = function() return { "left", "right", "back" } end }
  env.colours = setmetatable({}, { __index = env })
  assert(env.load(hostRead(ROM .. "/rom/apis/colors.lua"), "@colors", "t", env.colours))()
  for k, v in pairs(W.colours) do env.colours[k] = v end
  env.colors = env.colours
  env.keys = { enter = 257, tab = 258, down = 264, up = 265, backspace = 259, pageUp = 266, pageDown = 267 }
  env.print = function(...) c.last = table.concat({ ... }, " ") end
  env.write, env.printError = env.print, env.print
  c.screen = W.screen(51, 19)
  env.term = setmetatable({ current = function() return c.screen end }, { __index = function(_, k) return c.screen[k] end })
  env.shell = {}
  env.bit32 = { band = function(a, b) local r, p = 0, 1 while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + p end a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2 end return r end,
    rshift = function(a, n) return math.floor(a / 2 ^ n) end, lshift = function(a, n) return a * 2 ^ n end, bor = function(a, b) return a + b end }
  env.window = setmetatable({}, { __index = env })
  assert(env.load(hostRead(ROM .. "/rom/apis/window.lua"), "@window", "t", env.window))()
  if c.kind == "turtle" then
    local b = w.blocks[c.name]
    env.turtle = {
      getItemDetail = function(i, d) local s = b.slots[i] return s and { name = s.name, count = s.count, nbt = s.nbt, maxCount = d and w:stack(s.name) or nil } or nil end,
      select = function() end,
      craft = function(n) return onMain(function() return w:craft(b, n) end, n > 0 and "craft" or nil) end,
    }
  end
  env._HOST = "ComputerCraft (simulated)"
  if c.answers then
    env.print = function(...) local t = {} for i, v in ipairs({ ... }) do t[i] = tostring(v) end c.said = (c.said or "") .. table.concat(t, "\t") .. "\n" end
    env.write = function(s) c.said = (c.said or "") .. s end
    env.read = function() env.sleep(0.1) return assert(table.remove(c.answers, 1), "asked too much:\n" .. tostring(c.said)) end
  end
  env.parallel = setmetatable({}, { __index = env })
  assert(env.load(hostRead(ROM .. "/rom/apis/parallel.lua"), "@parallel", "t", env.parallel))()
  env.textutils = setmetatable({}, { __index = env })
  assert(env.load(hostRead(ROM .. "/rom/apis/textutils.lua"), "@textutils", "t", env.textutils))()
  if c.answers then env.textutils.pagedPrint = function(s) env.print(s) end end
  local loaded = {}
  function env.require(n)
    if not loaded[n] then loaded[n] = assert(env.load(hostRead("computer/" .. n:gsub("%.", "/") .. ".lua"), "@" .. n))() end
    return loaded[n]
  end
  c.co = coroutine.create(function() assert(env.load(hostRead("computer/" .. c.program), "@" .. c.program))(table.unpack(c.args)) end)
  c.filter = nil
  c.events[1] = { n = 0 }
end

--- Tools over depots, all working on one sequenced recipe. stations = { { m, tool, depot } };
--- rolls = what successive sequences end in. Counts what was used in self.used.
function W:bench(stations, r, rolls)
  local n, all, t = #r.steps, #r.steps * r.loops, 0
  self.used, self.tries = {}, 0
  local function apply(s, d, item)
    local at = item.name == r.part and math.floor(item.at * all + 0.5) or item.name == r["in"][1].i and 0
    if not at or item.count ~= 1 then return end
    local st = r.steps[at % n + 1]
    if st.m ~= s.m then return end
    local ing, b = st["in"][1], s.tool and self.blocks[s.tool]
    if s.m == "create:deploying" then
      if not b.slots[1] or b.slots[1].name ~= ing.i then return end
      take(b, 1, 1)
    elseif s.m == "create:filling" then
      if b.tank.name ~= ing.f or b.tank.amount < ing.n then return end
      b.tank.amount = b.tank.amount - ing.n
    end
    local key = ing and (ing.i or ing.f)
    if key then self.used[key] = (self.used[key] or 0) + ing.n end
    if at == 0 then self.used.base = (self.used.base or 0) + 1 end
    if at + 1 < all then return { name = r.part, count = 1, at = (at + 1) / all, nbt = "step" .. (at + 1) / all } end
    self.tries = self.tries + 1
    return { name = rolls[(self.tries - 1) % #rolls + 1], count = 1 }
  end
  self.machines = self.machines or {}
  table.insert(self.machines, function()
    t = t + 1
    for i, s in ipairs(stations) do
      local d = self.blocks[s.depot]
      if (t + i * 7) % 24 == 0 and not self.jammed and d.here then
        if s.m == "create:cutting" then
          local b = self.blocks[s.tool]
          if b.slots[1] and not next(d.slots) then
            local new = apply(s, d, b.slots[1])
            if new then b.slots[1], d.slots[1] = nil, new end
          end
        elseif d.slots[1] then
          local new = apply(s, d, d.slots[1])
          if new then d.slots[1] = new end
        end
      end
    end
  end)
end

function W:connected(c) return c.on and (not self.blocks[c.name] or self.blocks[c.name].here) end

function W:craft(b, n)
  for _, r in ipairs(self.recipes) do
    local want, ok, runs = {}, true, 64
    if r.grid then
      for y, row in ipairs(r.grid) do for x = 1, #row do
        local ch = row:byte(x)
        if ch ~= 46 then want[(y - 1) * 4 + x] = r["in"][ch - 64] end
      end end
    else
      local i = 1
      for _, ing in ipairs(r["in"]) do for _ = 1, ing.n do want[math.floor((i - 1) / 3) * 4 + (i - 1) % 3 + 1] = ing i = i + 1 end end
    end
    for i = 1, 16 do
      local s, ing = b.slots[i], want[i]
      local fits = not s and not ing
      if s and ing then
        for _, id in ipairs(ing.i and { ing.i } or r.groups[ing.g].items) do if id == s.name then fits = true end end
        runs = math.min(runs, s.count)
      end
      ok = ok and fits
    end
    if ok then
      if n == 0 then return true end
      runs = math.min(runs, n)
      for i in pairs(want) do take(b, i, runs) end
      local made = r.o[1].n * runs
      self.dropped = self.dropped + made - put(self, b, r.o[1].i, nil, made)
      return true
    end
  end
  return false, "No matching recipes"
end

function W:resume(c, ev)
  if not c.on or not c.co then return end
  if c.filter and ev.n > 0 and ev[1] ~= c.filter and ev[1] ~= "terminate" then return end
  local co = c.co
  local ok, f = coroutine.resume(co, table.unpack(ev, 1, ev.n))
  if c.co ~= co then return end -- killed while running
  if not ok then error(c.name .. " crashed: " .. tostring(f), 0) end
  if coroutine.status(co) == "dead" and c.once then c.done = true self:kill(c) return end
  if coroutine.status(co) == "dead" then error(c.name .. " stopped: " .. tostring(c.last), 0) end
  c.filter = f
end

function W:tick()
  self.now = self.now + 1
  -- With the emergency stop on, any move at all is a failure.
  self.moves = self.moves or 0
  for _, m in ipairs(self.machines or {}) do m(self) end
  if self.each then self.each(self) end
  for _, c in ipairs(self.computers) do
    if not c.on and c.reboot and self.now >= c.reboot then c.reboot = nil self:boot(c) end
    for id, at in pairs(c.timers) do if at <= self.now then c.timers[id] = nil self:queue(c, "timer", id) end end
  end
  local tasks = self.tasks
  self.tasks = {}
  for _, t in ipairs(tasks) do
    local alive = t.c.on and t.c.started == t.on
    if alive then
      local function hit(what)
        if not t.what or t.c ~= self.victim then return end
        self.ops = self.ops + 1
        if self.killAt == self.ops then self.killed = what .. t.what self:kill(t.c) t.c.reboot = self.now + 3 end
      end
      hit("before ")
      if t.c.on then
        local r = table.pack(pcall(t.fn))
        hit("after ")
        if r[1] then self:queue(t.c, "task_complete", t.id, true, table.pack(table.unpack(r, 2, r.n)))
        else self:queue(t.c, "task_complete", t.id, false, r[2]) end
      end
    end
  end
  for _ = 1, 50 do
    local any = false
    for _, c in ipairs(self.computers) do
      while c.on and #c.events > 0 do any = true self:resume(c, table.remove(c.events, 1)) end
    end
    if not any then break end
  end
end

function W:run(seconds, untilFn)
  for _ = 1, seconds / TICK do
    self:tick()
    if untilFn and untilFn() then return true end
  end
  return not untilFn
end

--- Everything that exists anywhere, so nothing can hide.
function W:total(name)
  local n = 0
  for _, b in pairs(self.blocks) do
    if not b.alias then
      for _, s in pairs(b.slots or {}) do if s.name == name then n = n + s.count end end
      if b.tank and b.tank.name == name then n = n + b.tank.amount end
    end
  end
  return n
end

W.colours = {}
for i, n in ipairs({ "white", "orange", "magenta", "lightBlue", "yellow", "lime", "pink", "grey", "lightGrey", "cyan", "purple", "blue", "brown", "green", "red", "black" }) do W.colours[n] = 2 ^ (i - 1) end
W.colours.gray, W.colours.lightGray = W.colours.grey, W.colours.lightGrey

function W.screen(wd, h)
  local s, x, y = { rows = {} }, 1, 1
  function s.getSize() return wd, h end
  function s.clear() for i = 1, h do s.rows[i] = (" "):rep(wd) end end
  function s.setCursorPos(a, b) x, y = a, b end
  function s.write(t)
    assert(type(t) == "string" or type(t) == "number") t = tostring(t)
    local r = s.rows[y] or (" "):rep(wd)
    local out = r:sub(1, x - 1) .. t .. r:sub(x + #t)
    s.rows[y] = out:sub(1, wd)
    x = x + #t
  end
  function s.setTextColour(c) assert(type(c) == "number") end
  s.setBackgroundColour = s.setTextColour
  function s.blit(t, f, b) assert(#t == #f and #t == #b and #t == wd and y >= 1 and y <= h) s.write(t) end
  function s.getPaletteColour() return 0, 0, 0 end
  for _, n in ipairs({ "setCursorBlink", "setPaletteColour", "clearLine" }) do s[n] = function() end end
  function s.setTextScale() end
  function s.isColour() return true end
  s.isColor, s.setTextColor, s.setBackgroundColor = s.isColour, s.setTextColour, s.setBackgroundColour
  s.setPaletteColor, s.getPaletteColor = s.setPaletteColour, s.getPaletteColour
  s.clear()
  return s
end
function W.show(c) return table.concat(c.screen.rows, "\n") end

return W
