-- A small world of computers, chests, tanks, turtles and machines on one cable.
-- Chest calls take a game tick and answer through events, exactly where real bugs hide.
local W = {}
local TICK = 0.05

local function copy(v)
  if type(v) ~= "table" then return v end
  local o = {}
  for k, x in pairs(v) do o[k] = copy(x) end
  return o
end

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
  if not s or crafter(from) or from.type == "create:mechanical_saw" or from.gives and not from.gives(slot) then return 0 end
  if to.takes then
    toSlot = to.takes(s, toSlot)
    if not toSlot then return 0 end
  end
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
-- Blocks with several tanks: a fluid sits in one tank only; what comes out cannot be put in.
local function flows(from, to, limit, name)
  local moved = 0
  local a = from.tanks or { from.tank }
  local b = to.tanks or { to.tank }
  for _, t in ipairs(a) do
    if t.amount > 0 and not t.locked and (not name or t.name == name) then
      name = t.name
      local into
      for _, x in ipairs(b) do if not x.out and x.amount > 0 and x.name == name then into = x end end
      for _, x in ipairs(b) do if not x.out and x.amount <= 0 then into = into or x end end
      local n = into and math.min(limit or 1e9, t.amount, (into.cap or to.cap) - into.amount) or 0
      if n > 0 then
        t.amount, into.amount, into.name = t.amount - n, into.amount + n, name
        moved, limit = moved + n, (limit or 1e9) - n
      end
      if (limit or 1) <= 0 then break end
    end
  end
  return moved
end
local function flow(from, to, limit, name)
  if from.tanks or to.tanks then return flows(from, to, limit, name) end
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
  local worn = s and s.nbt and tonumber(s.nbt:match("^worn(%d)"))
  return s and { damage = worn, maxDamage = worn and 8, name = s.name, count = s.count, nbt = s.nbt, maxCount = w:stack(s.name), tags = w.tags and w.tags[s.name] or {},
    durability = s.at and math.floor(13 * s.at + 0.5) / 13 or nil } or nil
end
-- pushItems and pullItems know only names on the cable they were called over.
local function other(w, name)
  local b = w.blocks[name]
  if not b or not b.here or w.over and not w:on(b, w.over) then error("Target '" .. tostring(name) .. "' does not exist", 0) end
  return b.alias and w.blocks[b.alias] or b
end
function methods.pushItems(w, b, to, slot, limit, toSlot) return move(w, b, slot, other(w, to), limit, toSlot) end
function methods.pullItems(w, b, from, slot, limit, toSlot) return move(w, other(w, from), slot, b, limit, toSlot) end
function methods.tanks(w, b)
  if b.tanks then
    local o = {}
    for i, t in ipairs(b.tanks) do if t.amount > 0 then o[i] = { name = t.name, amount = t.amount } end end
    return o
  end
  return b.tank.amount > 0 and { { name = b.tank.name, amount = b.tank.amount } } or {}
end
function methods.pushFluid(w, b, to, limit, name) return flow(b, other(w, to), limit, name) end
function methods.pullFluid(w, b, from, limit, name) return flow(other(w, from), b, limit, name) end
local MOVES = { pushItems = true, pullItems = true, pushFluid = true, pullFluid = true }


-- ------------------------------------------------------------- computers

function W:computer(name, program, args, kind, radio)
  local c = { radio = radio, name = name, program = program, args = args or {}, files = {}, id = #self.computers + 1, w = self, kind = kind }
  if kind == "turtle" then self:chest(name, "computercraft:turtle_advanced", 16, {}, { turtle = true }) end
  self.computers[#self.computers + 1] = c
  c.net = name
  self:boot(c)
  return c
end

--- Something on the air, from a computer or from an attacker (from = nil).
function W:radio(ch, msg, from)
  for _, o in ipairs(self.computers) do
    if o ~= from and o.on and o.radio and o.air.channels[ch] then self:queue(o, "modem_message", o.radio == "only" and "back" or "left", ch, ch, copy(msg), 99) end
  end
end

--- Several cables: a block has .net, a computer .nets = { side = cable }. w.bridge = { a = b } makes
--- cable a a part of cable b, as when somebody connects them.
function W:netOf(n) n = n or "1" return self.bridge and self.bridge[n] or n end
function W:on(b, net) return self:netOf(b.net) == self:netOf(net) end
--- Something on a cable, from a computer (and its modem) or from an attacker (c = nil).
function W:cable(ch, msg, c, side, net)
  net = self:netOf(net)
  for _, o in ipairs(self.computers) do
    for s, wire in pairs(o.on and o.wires or {}) do
      if not (o == c and s == side) and wire[ch] and self:netOf(o.nets and o.nets[s]) == net and self:connected(o) and (not c or self:connected(c)) then self:queue(o, "modem_message", s, ch, ch, copy(msg), 1) end
    end
  end
end

function W:queue(c, ...) if c.on and #c.events < 256 then c.events[#c.events + 1] = table.pack(...) end end

function W:kill(c)
  c.on, c.co, c.events, c.timers = false, nil, {}, {}
end

function W:boot(c)
  local w = self
  c.on, c.events, c.timers, c.started, c.tid, c.wire = true, {}, {}, w.now, 0, {}
  c.wires = { back = c.wire }
  local env = setmetatable({}, { __index = function(_, k) return W.base[k] end })
  env._G, env._ENV = env, env
  c.env = env
  local function norm(p) return (p:gsub("^/+", ""):gsub("//+", "/"):gsub("/$", "")) end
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
  function fs.getSize(p) local s = c.files[norm(p)] if not s then error("/" .. norm(p) .. ": No such file", 0) end return #s end
  function fs.getFreeSpace() return w.disk - used() end
  function fs.combine(...) return norm(table.concat({ ... }, "/")) end
  function fs.list(p) p = norm(p) .. "/" local o = {} for k in pairs(c.files) do if k:sub(1, #p) == p then o[#o + 1] = k:sub(#p + 1) end end return o end
  function fs.delete(p)
    step("delete " .. p) p = norm(p) c.files[p] = nil
    for k in pairs(c.files) do if k:sub(1, #p + 1) == p .. "/" then c.files[k] = nil end end
    step("deleted " .. p)
  end
  function fs.move(a, b) a, b = norm(a), norm(b) if c.files[b] then error("File exists", 0) end c.files[b], c.files[a] = c.files[a], nil step("saved " .. b) end
  function fs.open(p, mode)
    p = norm(p)
    if mode:sub(1, 1) == "r" then
      local s = c.files[p] or (p:sub(1, 4) == "rom/" and hostRead(ROM .. "/" .. p)) or nil
      return s and { readAll = function() return s end, close = function() end }
    end
    w.writes = (w.writes or 0) + 1
    if mode:sub(1, 1) ~= "a" then c.files[p] = "" else c.files[p] = c.files[p] or "" end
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
  function os.epoch() return 1000000 + (w.later or 0) + w.now * 50 end
  function os.date() return "2026-12-31 12:00" end
  function os.getComputerLabel() return c.label end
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
  local function cableModem(side)
  local modem = {}
  local net = c.nets and c.nets[side] or "1"
  c.wires[side] = c.wires[side] or {}
  local wire = c.wires[side]
  local function mine(n) local b = w.blocks[n] return b and b.here and n ~= c.name and w:on(b, net) and b or nil end
  function modem.isWireless() return false end
  function modem.open(ch) assert(ch % 1 == 0 and ch >= 0 and ch <= 65535) c.open = true wire[ch] = true end
  function modem.close(ch) wire[ch] = nil end
  function modem.transmit(ch, reply, msg)
    msg = copy(msg)
    w.wired = w.wired or {}
    w.wired[#w.wired + 1] = { ch = ch, msg = msg, from = c.name, net = net }
    if w.lose and w.lose(msg, c) then return end
    -- A busy server: messages arrive, but late. w.slow = seconds each way.
    if w.slow then w.late = w.late or {} w.late[#w.late + 1] = { at = w.now + math.floor(w.slow / TICK), ch, msg, c, side, net } return end
    w:cable(ch, msg, c, side, net)
  end
  function modem.getNameLocal() if side ~= "back" then return c.lit and c.lit[side] end return c.net end
  function modem.getNamesRemote()
    local o = {}
    for _, n in ipairs(w.order) do if mine(n) then o[#o + 1] = n end end
    return o
  end
  function modem.getTypeRemote(n)
    local b = mine(n)
    if not b then return nil end
    if b.turtle then return "turtle" end
    if b.api then return b.type, b.api.getEnergy and "energy_storage" or nil end
    if b.slots and b.tanks then return b.type, "fluid_storage", "inventory" end
    if b.slots then return b.type, "inventory" end
    return b.type, "fluid_storage"
  end
  function modem.hasTypeRemote(n, t) for _, x in ipairs({ modem.getTypeRemote(n) }) do if x == t then return true end end return false end
  function modem.getMethods() return {} end
  function modem.isPresentRemote(n) return mine(n) ~= nil end
  function modem.callRemote(n, m, ...)
    local a = table.pack(...)
    w.calls = (w.calls or 0) + 1
    return onMain(function()
      local b = mine(n)
      if not b then error("No such peripheral", 0) end
      w.over = net
      if b.api then if b.api[m] then return b.api[m](table.unpack(a, 1, a.n)) end error("No such method " .. m, 0) end
      if b.turtle or not (b.slots and not m:find("[Ff]luid") and m ~= "tanks" or (b.tank or b.tanks) and (m:find("Fluid") or m == "tanks")) then error("No such method " .. m, 0) end
      local real = b.alias and w.blocks[b.alias] or b
      return methods[m](w, real, table.unpack(a, 1, a.n))
    end, MOVES[m] and m .. " " .. n or nil)
  end
  return modem
  end
  local modem = cableModem("back")
  local sides = { back = modem, top = c.monitor }
  for side in pairs(c.nets or {}) do sides[side] = side == "back" and modem or cableModem(side) end
  -- An Ender Modem: everybody who has the channel open hears it, at any distance.
  local ender = { channels = {} }
  c.air = ender
  function ender.isWireless() return true end
  function ender.open(ch) assert(ch % 1 == 0 and ch >= 0 and ch <= 65535) ender.channels[ch] = true end
  function ender.close(ch) ender.channels[ch] = nil end
  function ender.transmit(ch, reply, msg)
    msg = copy(msg)
    w.heard = w.heard or {}
    w.heard[#w.heard + 1] = { ch = ch, msg = msg, from = c.name }
    if w.jam and w.jam(ch, msg, c) then return end
    w:radio(ch, msg, c)
  end
  if c.radio then
    sides.left = ender
    if c.radio == "only" then sides = { back = ender } end
  end
  env.peripheral = { getMethods = function(n)
      if sides[n] then local o = {} for k in pairs(sides[n]) do o[#o + 1] = k end return o end
      return w.blocks[n].slots and { "size", "list", "getItemDetail", "pushItems", "pullItems" } or { "tanks", "pushFluid", "pullFluid" }
    end, getNames = function() local o = {} for _, n in ipairs({ "back", "left", "right", "bottom", "top" }) do if sides[n] then o[#o + 1] = n end end return o end,
    hasType = function(n, t) return t == (n == "top" and "monitor" or "modem") end,
    getType = function(n) return n == "top" and "monitor" or "modem" end,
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
  c.settings = c.settings or {}
  env.settings = { get = function(k, d) if c.settings[k] ~= nil then return c.settings[k] end return d end, set = function(k, v) c.settings[k] = v end, save = function() end }
  env.package = { path = "" }
  env.redstone = { setOutput = function(_, v) if v and not c.redstone then c.pulses = (c.pulses or 0) + 1 end c.redstone = v end,
    getSides = function() return { "left", "right", "back" } end }
  env.colours = setmetatable({}, { __index = env })
  assert(env.load(hostRead(ROM .. "/rom/apis/colors.lua"), "@colors", "t", env.colours))()
  for k, v in pairs(W.colours) do env.colours[k] = v end
  env.colors = env.colours
  env.keys = { enter = 257, tab = 258, down = 264, up = 265, backspace = 259, pageUp = 266, pageDown = 267 }
  env.print = function(...) c.last = table.concat({ ... }, " ") end
  env.write, env.printError = env.print, env.print
  c.screen = W.screen(c.radio == "only" and 26 or 51, c.radio == "only" and 20 or 19)
  env.term = setmetatable({ current = function() return c.screen end }, { __index = function(_, k) return c.screen[k] end })
  -- What is on this computer's own disk comes first, then the program as it is in the repository.
  local function source(p) p = norm(p) return c.files[p] or assert(hostRead("computer/" .. p), "no such program " .. p) end
  env.shell = { run = function(p, ...) local ok, err = env.pcall(assert(env.load(source(p), "@" .. p)), ...) if not ok then c.failed = err end return ok end }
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
    if not loaded[n] then loaded[n] = assert(env.load(c.own and source(n:gsub("%.", "/") .. ".lua") or hostRead("computer/" .. n:gsub("%.", "/") .. ".lua"), "@" .. n))() end
    return loaded[n]
  end
  c.co = coroutine.create(function() assert(env.load(hostRead("computer/" .. c.program), "@" .. c.program))(table.unpack(c.args)) end)
  c.filter = nil
  c.events[1] = { n = 0 }
  if w.booted then w.booted(c) end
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

-- ------------------------------------------------------------- machines worked directly
-- Slots, limits and timing as in Create 6.0.10 and Minecraft 1.21.1. rolls: true or false for each
-- product that is only likely, in turn. self.runs counts what every recipe really did.

local function every(w, fn) w.machines = w.machines or {} table.insert(w.machines, fn) end
local function count(b, name, from, to)
  local n = 0
  for i = from, to do local s = b.slots[i] if s and s.name == name then n = n + s.count end end
  return n
end
function W:products(r)
  local out = {}
  self.runs = self.runs or {}
  self.runs[r.id] = (self.runs[r.id] or 0) + 1
  for _, o in ipairs(r.o) do
    local yes = true
    if o.c then self.roll = (self.roll or 0) + 1 yes = self.roll % 2 == 1 end
    if yes then out[#out + 1] = o end
  end
  return out
end

--- A basin under a mixer, press or electrolyzer. o.heat() -> nil, "heated", "superheated".
function W:basin(name, m, recipes, o)
  o = o or {}
  local b = self:chest(name, "create:basin", 18, {})
  b.tanks = { { amount = 0, cap = 1000, out = true }, { amount = 0, cap = 1000, out = true }, { amount = 0, cap = 1000 }, { amount = 0, cap = 1000 } }
  -- The same item is refused in a second slot; products have nine slots of their own.
  function b.takes(s, at)
    for i = 1, 9 do if b.slots[i] and b.slots[i].name == s.name then return (not at or at == i) and i or nil end end
    for i = 1, 9 do if not b.slots[i] then return (not at or at == i) and i or nil end end
  end
  local function use(r, really)
    local heat = o.heat and o.heat() or nil
    if r.heat == "superheated" and heat ~= "superheated" or r.heat == "heated" and not heat then return false end
    for _, i in ipairs(r["in"]) do
      if i.i then
        if count(b, i.i, 1, 18) < i.n then return false end
      else
        local t = 0
        for _, x in ipairs(b.tanks) do if x.name == i.f then t = t + x.amount end end
        if t < i.n then return false end
      end
    end
    if not really then return true end
    for _, i in ipairs(r["in"]) do
      local n = i.n
      if i.i then
        for s = 1, 18 do if n > 0 and b.slots[s] and b.slots[s].name == i.i then local k = math.min(n, b.slots[s].count) take(b, s, k) n = n - k end end
      else for _, x in ipairs(b.tanks) do if x.name == i.f then local k = math.min(n, x.amount) x.amount, n = x.amount - k, n - k end end end
    end
    return true
  end
  local now, left
  every(self, function()
    if o.off and o.off() then return end
    if now then
      left = left - 1
      if left > 0 then return end
      -- What it began with is what it makes, even when more has been added since.
      if use(now, true) then
        for _, p in ipairs(self:products(now)) do
          if p.i then
            local n = p.n
            for s = 10, 18 do if n > 0 and (not b.slots[s] or b.slots[s].name == p.i) then n = n - put(self, b, p.i, nil, n, s) end end
            self.dropped = self.dropped + n
          else
            local into
            for i = 1, 2 do local t = b.tanks[i] if t.amount > 0 and t.name == p.f then into = t end end
            for i = 1, 2 do local t = b.tanks[i] if t.amount <= 0 then into = into or t end end
            into.name, into.amount = p.f, into.amount + p.n
          end
        end
      end
      now = nil
    end
    for _, r in ipairs(recipes) do
      if r.m == m and use(r) and (not now or #r["in"] > #now["in"]) then now, left = r, 30 end
    end
  end)
  return b
end

--- One item in, a timer, products in slots of their own. Millstone and furnace.
local function grinder(w, b, m, recipes, ticks, first, last, may)
  local left
  every(w, function()
    local s = b.slots[1]
    if not s or not may() then left = nil return end
    for _, r in ipairs(recipes) do
      if r.m == m and r["in"][1].i == s.name then
        left = (left or ticks) - 1
        if left > 0 then return end
        left = nil
        take(b, 1, 1)
        for _, p in ipairs(w:products(r)) do
          local n = p.n
          for i = first, last do if n > 0 and (not b.slots[i] or b.slots[i].name == p.i) then n = n - put(w, b, p.i, nil, n, i) end end
          w.dropped = w.dropped + n
        end
        return
      end
    end
  end)
end
function W:millstone(name, recipes, off)
  local b = self:chest(name, "create:millstone", 10, {})
  function b.takes(_, at) return (at or 1) == 1 and 1 or nil end
  function b.gives(i) return i > 1 end
  grinder(self, b, "create:milling", recipes, 40, 2, 10, function() return not (off and off()) end)
  return b
end
function W:furnace(name, type, m, recipes, fuels)
  local b = self:chest(name, type, 3, {})
  function b.takes(s, at)
    if at == 2 then return fuels[s.name] and 2 or nil end
    return (at or 1) == 1 and 1 or nil
  end
  local burn = 0
  every(self, function() burn = math.max(0, burn - 1) end)
  grinder(self, b, m, recipes, 60, 3, 3, function()
    if burn == 0 and b.slots[2] then burn = fuels[b.slots[2].name] self.burnt = (self.burnt or 0) + 1 take(b, 2, 1) end
    return burn > 0
  end)
  return b
end

--- Two wheels: the gap takes one push while empty, gives nothing back, and drops its products
--- one after another on the depot below.
function W:wheels(name, depot, recipes, off)
  local b, left, done = self:chest(name, "create:crushing_wheel_controller", 32, {}), nil, false
  local d = self:chest(depot, "create:depot", 9, {})
  function b.takes(_, at) return (at or 1) == 1 and not next(b.slots) and 1 or nil end
  function b.gives() return false end
  every(self, function()
    if not next(b.slots) then left, done = nil, false return end
    if off and off() then return end
    left = (left or 40) - 1
    if left > 0 then return end
    if not done then
      local s, out = b.slots[1], {}
      for _, r in ipairs(recipes) do
        if r.m == "create:crushing" and r["in"][1].i == s.name then
          for _ = 1, s.count do for _, p in ipairs(self:products(r)) do
            local last = out[#out]
            for _, x in ipairs(out) do if x.name == p.i and x.count < 64 then last = x end end
            if last and last.name == p.i and last.count + p.n <= 64 then last.count = last.count + p.n else out[#out + 1] = { name = p.i, count = p.n } end
          end end
        end
      end
      b.slots, done = {}, true
      for i, x in ipairs(out) do b.slots[i + 1] = x end
      return
    end
    for i = 1, 32 do if b.slots[i] and not next(d.slots) then d.slots[1], b.slots[i] = b.slots[i], nil end end
  end)
  return b
end

--- A press two blocks above a depot, working through the stack that lies there.
function W:press(depot, recipes, off)
  local d, left = self:chest(depot, "create:depot", 9, {}), nil
  every(self, function()
    local s = d.slots[1]
    if not s or off and off() then left = nil return end
    for _, r in ipairs(recipes) do
      if r.m == "create:pressing" and r["in"][1].i == s.name then
        left = (left or 30) - 1
        if left > 0 then return end
        left = nil
        take(d, 1, 1)
        for _, p in ipairs(self:products(r)) do
          if not d.slots[1] then d.slots[1] = { name = p.i, count = p.n }
          else local n = p.n for i = 2, 9 do if n > 0 and (not d.slots[i] or d.slots[i].name == p.i) then n = n - put(self, d, p.i, nil, n, i) end end end
        end
        return
      end
    end
  end)
  return d
end

--- A blaze burner nobody can reach, and the deployer that points at it. Returns heat().
function W:burner(deployer)
  local d, burn, hot = self:chest(deployer, "create:deployer", 1, {}), 0, false
  local FUEL = { ["minecraft:charcoal"] = 1600, ["minecraft:coal"] = 1600, ["create:blaze_cake"] = 3200 }
  every(self, function()
    burn = burn - 1
    if burn <= 0 then if hot then burn, hot = 5000, false else burn = 0 end end
    local s = d.slots[1]
    if s and FUEL[s.name] and self.now % 24 == 0 then
      local cake = s.name == "create:blaze_cake"
      if (cake or not hot) and (cake and not hot or burn <= 500) then
        burn, hot = FUEL[s.name], cake
        self.burnt = (self.burnt or 0) + 1
        take(d, 1, 1)
      end
    end
  end)
  return function() return burn > 0 and (hot and "superheated" or "heated") or nil end
end

--- A distillation tower of Petrochem 1.3.3. mode = what is set on it; o.heat(), o.pump.
function W:tower(name, outs, recipes, mode, o)
  o = o or {}
  local b = self:tank(name, "petrochem:distillation_controller", nil, 0)
  local air = { name = "petrochem:air", amount = 0, cap = 8000, out = true }
  b.tanks = { { amount = 0, cap = 4000, locked = true }, { amount = 0, cap = 4000, locked = true }, air }
  for _, n in ipairs(outs) do self:tank(n, "petrochem:distillation_output", nil, 0, 4000).tanks = { { amount = 0, cap = 4000, out = true } } end
  local left
  every(self, function()
    if mode == "DISTIL_VACUUM" then air.amount = math.min(8000, air.amount + 60) if o.pump then air.amount = 0 end end
    local steam
    for i = 1, 2 do if b.tanks[i].name == "petrochem:steam" then steam = b.tanks[i] end end
    if mode == "DISTIL_FLASH" and not (steam and steam.amount >= 1000) or mode ~= "DISTIL_FLASH" and not (o.heat and o.heat())
      or mode == "DISTIL_VACUUM" and air.amount >= 500 then return end
    for _, r in ipairs(recipes) do
      local i = r["in"][1]
      for t = 1, 2 do
        local x = b.tanks[t]
        if r.mode == mode and x.name == i.f and x.amount >= i.n then
          left = (left or 40) - 1
          if left > 0 then return end
          left = nil
          for p, q in ipairs(r.o) do if self.blocks[outs[p]].tanks[1].amount + q.n > 4000 then left = 5 return end end
          for p, q in ipairs(self:products(r)) do local y = self.blocks[outs[p]].tanks[1] y.name, y.amount = q.f, y.amount + q.n end
          x.amount = x.amount - i.n
          if mode == "DISTIL_FLASH" then steam.amount, self.steamed = steam.amount - 500, (self.steamed or 0) + 500 end
          return
        end
      end
    end
  end)
  return b
end
--- An engine burning one mB of its fluid every so many ticks.
function W:engine(name, type, ticks)
  local b = self:tank(name, type, nil, 0, 2000)
  every(self, function() if self.now % ticks == 0 and b.tank.amount > 0 then b.tank.amount, self.burnt = b.tank.amount - 1, (self.burnt or 0) + 1 end end)
  return b
end
--- A Redstone Relay. on(name) -> is any side giving a signal?
function W:relay(name)
  local out = {}
  self:gauge(name, "redstone_relay", { getOutput = function(s) return out[s] or false end,
    setOutput = function(s, v) assert(type(s) == "string" and type(v) == "boolean") out[s] = v self.switched = (self.switched or 0) + 1 end })
  return function() for _, v in pairs(out) do if v then return true end end return false end
end
--- A boiler of Create 6.0.10: keeps nothing, counts the best quarter second of the last ten.
--- Returns level().
function W:boiler(name)
  local b, ring, now = self:tank(name, "create:fluid_tank", nil, 0, 1e9), {}, 0
  every(self, function()
    now, b.tank.amount = now + b.tank.amount, 0
    if self.now % 5 == 0 then table.insert(ring, 1, now) ring[11], now = nil, 0 end
  end)
  return function() local best = 0 for _, n in ipairs(ring) do best = math.max(best, n) end return math.floor(best / 5 / 10) end
end
--- A gauge: api = { method = function() ... end }
function W:gauge(name, type, api)
  self.blocks[name] = { name = name, type = type, api = api, here = true }
  self.order[#self.order + 1] = name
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
      local back = {}
      for i in pairs(want) do back[i] = (self.empties or {})[b.slots[i].name] take(b, i, runs) end
      -- Empties go back into their slot, or where there is room; what does not fit falls on the ground
      -- (TurtleInventoryCrafting and TurtleCraftCommand in CC:Tweaked 1.120.2).
      local made = r.o[1].n * runs
      self.dropped = self.dropped + made - put(self, b, self.trick or r.o[1].i, nil, made)
      for i, name in pairs(back) do self.dropped = self.dropped + runs - put(self, b, name, nil, runs) end
      self.crafts = (self.crafts or 0) + 1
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
  if coroutine.status(co) == "dead" and (c.once or c.ends) then c.done = true self:kill(c) return end
  if coroutine.status(co) == "dead" then error(c.name .. " stopped: " .. tostring(c.last), 0) end
  c.filter = f
end

local function w_late(w, m) w:cable(m[1], m[2], m[3], m[4], m[5]) end
function W:tick()
  self.now = self.now + 1
  -- With the emergency stop on, any move at all is a failure.
  self.moves = self.moves or 0
  for _, m in ipairs(self.machines or {}) do m(self) end
  while self.late and self.late[1] and self.late[1].at <= self.now do w_late(self, table.remove(self.late, 1)) end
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
      for _, t in ipairs(b.tanks or { b.tank }) do if t.name == name then n = n + t.amount end end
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
