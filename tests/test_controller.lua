-- Whole-system tests: controller, turtles and a machine in a simulated world.
local ONLY = MODE
local real = {}
for _, k in ipairs({ "load", "pcall", "error", "assert", "type", "tostring", "tonumber", "pairs", "ipairs", "next", "select",
  "setmetatable", "getmetatable", "rawget", "rawset", "rawequal", "string", "table", "math", "coroutine", "debug", "bit32", "utf8", "xpcall", "unpack" }) do real[k] = _G[k] end
real.string, real.table = string, table
local W = assert(load(hostRead("tests/sim.lua"), "@sim", "t", _ENV))()
W.base = real

-- A pack small enough to reload hundreds of times, cut from the real one.
local env = setmetatable({}, { __index = real })
env.fs = { exists = function(p) return hostRead(ROM .. "/" .. p) ~= nil end,
  open = function(p) local s = hostRead(ROM .. "/" .. p) return s and { readAll = function() return s end, close = function() end } end }
env.loadfile = function(p, _, e) return load(hostRead(ROM .. "/" .. p), "@" .. p, "t", e) end
env.dofile = function(p) return env.loadfile(p, nil, env)() end
env.colours, env.colors, env.keys, env.window, env.term, env._G = {}, {}, {}, {}, {}, env
env.textutils = setmetatable({}, { __index = env })
assert(load(hostRead(ROM .. "/rom/apis/textutils.lua"), "@tu", "t", env.textutils))()
local json = env.textutils
local full = json.unserialiseJSON(hostRead("packs/warzone/pack.json"))
local cut, taken, groups, items, fluids, crafts = {}, {}, {}, {}, {}, {}
for _, id in ipairs({ "minecraft:chest", "minecraft:stick", "minecraft:oak_planks", "minecraft:barrel", "minecraft:hopper",
  "create:cogwheel", "create:large_cogwheel", "minecraft:iron_nugget", "create:shaft", "create:brass_ingot", "minecraft:oak_slab", "minecraft:iron_pickaxe", "create:precision_mechanism",
  "tacz_c:fuse_40mm", "~petrochem:heavy_gas_oil", "~petrochem:oil" }) do
  local fluid = id:sub(1, 1) == "~"
  local ns, path = id:match("~?(.-):(.+)")
  for _, n in ipairs(full[fluid and "fluids" or "items"][ns][path]) do
    local s = json.unserialiseJSON(hostRead("packs/warzone/recipes/" .. full.files[math.abs(n)][1]))
    for _, r in ipairs(s.recipes) do
      local want = false
      for _, o in ipairs(r.o) do want = want or (o.f and "~" .. o.f or o.i) == id and (fluid or o == r.o[1]) end
      if want and not taken[r.id] and (r.m == "crafting" or r.m == "create:mixing" or r.steps or r.m == "create:mechanical_crafting" or fluid and r.m == "petrochem:distilling") then
        taken[r.id], cut[#cut + 1] = true, r
        for k, g in pairs(s.groups) do groups[k] = g end
        local t = fluid and fluids or items
        t[ns] = t[ns] or {}
        t[ns][path] = { 1 }
      end
    end
  end
end
local body = json.serialiseJSON({ groups = groups, recipes = cut })
for _, r in ipairs(cut) do r.groups = groups if r.m == "crafting" then crafts[#crafts + 1] = r end end
local manifest = json.serialiseJSON({ format = 1, name = "Test", recipes = #cut, rev = "1", files = { { "a.json", #body } }, items = items, fluids = fluids })
local internet = true
local function http(o)
  if not internet then return nil, "Could not connect" end
  if type(o) == "string" then o = { url = o } end
  local s = o.url:find("pack.json", 1, true) and manifest or o.url:find("a.json", 1, true) and body
  if not s and tostring(o.url or o):find("index.json", 1, true) then s = "{}" end
  assert(s, o.url)
  return { readAll = function() return s end, close = function() end }
end

local passed = 0
local function check(ok, what, c)
  if not ok then error("not ok: " .. what .. (c and "\n" .. W.show(c) or ""), 0) end
  passed = passed + 1
  hostPrint("ok   " .. what)
end

-- Everybody has to be somebody now: an owner, and a secret for every computer on the cable. These
-- are written straight into the files here; security.lua goes the whole way through the screens.
local crypt = (function() local e = setmetatable({ os = { epoch = function() return 1 end, clock = function() return 1 end } }, { __index = real }) return load(hostRead("computer/csn/crypt.lua"), "@crypt", "t", e)() end)()
local BOSS, SECRET = "boss", "correct horse"
local function account(name, role, pw) local salt = ("ab"):rep(16) return { name = name, role = role, salt = salt, rounds = 1, hash = crypt.hex(crypt.stretch(pw or SECRET, crypt.bytes(salt), 1)), at = 1 } end
local function enroll(w, c, kind)
  local list = json.unserialise(w.ctl.files["csn/state/devices"] or "{devices={},gone={}}")
  local n = 1
  while list.devices["dev" .. n] do n = n + 1 end
  local key = crypt.hex(crypt.sha256("key of " .. c.name))
  list.devices["dev" .. n] = { kind = kind, name = c.name, block = kind ~= "pocket" and c.name or nil, key = key, channel = 20000 + n, last = 0, age = 1e15, fresh = true, rights = (kind == "pocket" or kind == "terminal") and "full" or nil }
  w.ctl.files["csn/state/devices"] = json.serialise(list)
  c.files["csn/state/link"] = json.serialise({ key = key, channel = 20000 + n })
  w:kill(c) w:boot(c)
  w:kill(w.ctl) w:boot(w.ctl)
  return c
end
local function world(o)
  o = o or {}
  local w = W.new({ recipes = crafts, http = http, max = { ["minecraft:iron_pickaxe"] = 1, ["minecraft:bucket"] = 16 } })
  w:chest("minecraft:chest_1", "minecraft:chest", 27, { { "minecraft:oak_log", 64 }, { "minecraft:iron_ingot", 40 } })
  w:chest("create:item_vault_1", "create:item_vault", 40, { { "minecraft:oak_log", 10 }, { "minecraft:iron_pickaxe", 1, "abc" } })
  w:chest("minecraft:chest_2", "minecraft:chest", 27, {})
  w:chest("minecraft:chest_3", "minecraft:chest", 27, {})
  w:chest("minecraft:furnace_1", "minecraft:furnace", 3, { { "minecraft:iron_ingot", 5 } })
  w:tank("create:fluid_tank_1", "create:fluid_tank", "minecraft:lava", 3000)
  w:tank("create:fluid_tank_2", "create:fluid_tank", nil, 0)
  w.ctl = w:computer("computer_0", "csn-controller.lua")
  local e = { roles = { ["minecraft:chest_2"] = "deposit", ["minecraft:chest_3"] = "output" } }
  e.security = { idle = 3600 }
  w.ctl.files["csn/state/config"] = json.serialise(e)
  w.ctl.files["csn/state/accounts"] = json.serialise({ users = { boss = account(BOSS, "owner") } })
  w.ctl.files["csn/state/seed"] = "x"
  w:kill(w.ctl) w:boot(w.ctl)
  for i = 1, o.turtles or 1 do w["t" .. i] = enroll(w, w:computer("turtle_" .. i, "csn-turtle.lua", nil, "turtle"), "turtle") end
  return w
end
-- Log in when this screen asks for it.
local function login(w, c, name, pw)
  if c == true then return end
  c = c or w.ctl
  if not W.show(c):find("CSN: log in", 1, true) then return end
  for _ = 1, 20 do w:queue(c, "key", 259) end
  for ch in (name or BOSS):gmatch(".") do w:queue(c, "char", ch) end
  w:queue(c, "key", 257)
  for ch in (pw or SECRET):gmatch(".") do w:queue(c, "char", ch) end
  w:queue(c, "key", 257)
  w:run(c == w.ctl and 0.3 or 1.2)
end
local click
function click(w, text)
  login(w)
  local c = w.ctl
  for y, row in ipairs(c.screen.rows) do
    local x = row:find(text, 1, true)
    if x then w:queue(c, "mouse_click", 1, x, y) w:run(0.2) return end
  end
  -- Pages that are not used every day are behind More.
  for _, p in ipairs({ "Storage", "Setup", "Network", "Stats", "Refinery", "Security" }) do
    if text == " " .. p .. " " then
      for y, row in ipairs(c.screen.rows) do
        local x = row:find(" More ", 1, true)
        if x then w:queue(c, "mouse_click", 1, x, y) w:run(c == w.ctl and 0.2 or 0.6) return click(w, "> " .. p .. " ") end
      end
    end
  end
  error("no button '" .. text .. "' on screen:\n" .. W.show(c), 0)
end
local function typeIn(w, s) login(w) for ch in s:gmatch(".") do w:queue(w.ctl, "char", ch) end w:run(0.2) end
local function screen(w, text) login(w) return W.show(w.ctl):find(text, 1, true) ~= nil end
local function jobsLeft(w)
  local s = w.ctl.files["csn/state/jobs"] or w.ctl.files["csn/state/jobs.new"]
  local t = s and json.unserialise(s)
  return t and #t.jobs or 0
end
-- The tab and the button are both called Craft; press the lower one.
local press
function press(w, text)
  login(w)
  local c, at = w.ctl, nil
  for y, row in ipairs(c.screen.rows) do if y > 1 and row:sub(1, 5) ~= "Find:" and row:find(text, 1, true) then at = { row:find(text, 1, true), y } end end
  if not at and (text == " Limit " or text == " Protect " or text:find("^ Priority")) then press(w, " Options ") return press(w, text) end
  if not at then error("no button '" .. text .. "':\n" .. W.show(c), 0) end
  for y, row in ipairs(c.screen.rows) do if y > 1 and row:sub(1, 5) ~= "Find:" and row:find(text, 1, true) then w:queue(c, "mouse_click", 1, (row:find(text, 1, true)), y) w:run(0.3) return end end
end
local function startJob(w, query, label, n)
  click(w, " Items ") for _ = 1, 20 do w:queue(w.ctl, "key", 259) end typeIn(w, query) press(w, label) typeIn(w, tostring(n)) press(w, " Craft ")
  if not w:run(20, function() return screen(w, "Uses:") or screen(w, "Missing") or screen(w, "No worker") end) then error("no plan:\n" .. W.show(w.ctl), 0) end
end

if not ONLY or ONLY == "basic" then
  local w = world()
  w:run(14)
  check(screen(w, "Oak Log") and screen(w, "74"), "finds chests and vaults and adds them up", w.ctl)
  check(screen(w, "3000 mB"), "finds tanks", w.ctl)
  check(not screen(w, "45"), "leaves the furnace's contents alone", w.ctl)
  typeIn(w, "lava")
  check(screen(w, "Lava") and not screen(w, "Oak Log"), "search narrows the list", w.ctl)
  for _ = 1, 4 do w:queue(w.ctl, "key", 259) end
  w:run(0.2)

  W.put(w, w.blocks["minecraft:chest_2"], "minecraft:cobblestone", nil, 100)
  w:run(12)
  check(not next(w.blocks["minecraft:chest_2"].slots) and w:total("minecraft:cobblestone") == 100, "deposits are put away")
  press(w, "Cobblestone") typeIn(w, "70") press(w, " Send ") w:run(3)
  local out = 0
  for _, s in pairs(w.blocks["minecraft:chest_3"].slots) do out = out + s.count end
  check(out == 70 and screen(w, "Sent 70"), "withdraws the exact amount", w.ctl)

  startJob(w, "chest", "Chest", 3)
  check(screen(w, "Oak Log") and screen(w, "Steps:"), "plans logs -> planks -> chest", w.ctl)
  press(w, " Start ")
  check(w:run(60, function() return jobsLeft(w) == 0 end) and w:total("minecraft:chest") == 3, "a turtle crafts it", w.ctl)
  check(w:total("minecraft:oak_log") == 74 - 6 and not next(w.blocks.turtle_1.slots) and w.dropped == 0, "using exactly the planned logs")

  startJob(w, "hopper", "Hopper", 9)
  check(screen(w, "Missing"), "says what is missing instead of starting", w.ctl)
  startJob(w, "iron pick", "Iron Pickaxe  ", 12) press(w, " Start ")
  check(w:run(120, function() return jobsLeft(w) == 0 end) and w:total("minecraft:iron_pickaxe") == 13 and w.dropped == 0,
    "unstackable results never overflow the turtle", w.ctl)

  -- Reservations.
  w = world() w:run(14)
  startJob(w, "chest", "Chest", 9) press(w, " Start ")
  w.blocks.turtle_1.here = false -- its chunk unloads
  w:run(20)
  click(w, " Items ") press(w, "Oak Log")
  check(screen(w, "(18 reserved)") or screen(w, "reserved)"), "ingredients are reserved", w.ctl)
  typeIn(w, "9999") press(w, " Send ") w:run(4)
  w.blocks.turtle_1.here = true
  check(w:run(90, function() return jobsLeft(w) == 0 end) and w:total("minecraft:chest") == 9,
    "a withdrawal cannot take them, and the job finishes once the turtle is back", w.ctl)

  -- Unloaded storage.
  w = world() w:run(14)
  w.blocks["create:item_vault_1"].here = false
  w:run(6)
  check(screen(w, "offline") and screen(w, "64"), "an unloaded vault is shown as offline, not as empty", w.ctl)
  w.blocks["create:item_vault_1"].here = true
  w:run(6)
  check(screen(w, "74"), "and counts again when it returns", w.ctl)

  -- One double chest with two modems.
  w = world()
  w:chest("minecraft:chest_9", "minecraft:chest", 27, {}, { alias = "minecraft:chest_1" })
  w.blocks["minecraft:chest_9"].slots = w.blocks["minecraft:chest_1"].slots
  w:run(25)
  check(screen(w, "74"), "a chest with two modems is counted once", w.ctl)
  w:chest("minecraft:barrel_1", "minecraft:barrel", 27, { { "minecraft:dirt", 64 } })
  w:chest("minecraft:barrel_2", "minecraft:barrel", 27, { { "minecraft:dirt", 64 } })
  w:run(25)
  check(screen(w, "128"), "two identical barrels are counted twice", w.ctl)

  -- No internet, and a full disk.
  internet = false
  w = world() w:run(14)
  check(screen(w, "Oak Log"), "storage works without internet", w.ctl)
  typeIn(w, "hopper")
  check(screen(w, "No recipes"), "and says why crafting does not", w.ctl)
  internet = true
  w = world() w:run(14)
  w.ctl.files.junk = ("x"):rep(w.disk - 1200)
  startJob(w, "chest", "Chest", 3) press(w, " Start ") w:run(20)
  check(w:total("minecraft:oak_log") == 74 and w:total("minecraft:chest") == 0, "nothing moves if the job cannot be saved", w.ctl)
  w.ctl.files.junk = nil

  -- Lost messages.
  w = world()
  local n = 0
  w.lose = function(m) if m.t ~= "d" then return false end n = n + 1 return (n * n + math.floor(n / 7)) % 11 < 4 end
  w:run(14) startJob(w, "chest", "Chest", 5) press(w, " Start ")
  check(w:run(200, function() return jobsLeft(w) == 0 end) and w:total("minecraft:chest") == 5 and w:total("minecraft:oak_log") == 64,
    "lost messages cause neither loss nor double crafting", w.ctl)

  -- Several turtles.
  w = world({ turtles = 3 }) w:run(14)
  startJob(w, "chest", "Chest", 30) press(w, " Start ")
  local together = 0
  w.each = function() local k = 0 for i = 1, 3 do if next(w.blocks["turtle_" .. i].slots) then k = k + 1 end end together = math.max(together, k) end
  check(w:run(200, function() return jobsLeft(w) == 0 end) and w:total("minecraft:chest") == 30 and w:total("minecraft:oak_log") == 14 and together >= 2, "three turtles share a job without conflict", w.ctl)
  w = world() w:run(14)
  startJob(w, "chest", "Chest", 9) press(w, " Start ") w:run(1.5)
  click(w, " Jobs ") press(w, "Chest") press(w, " Cancel ")
  w:run(30)
  check(jobsLeft(w) == 0 and not next(w.blocks.turtle_1.slots) and w:total("minecraft:oak_log") * 4 + w:total("minecraft:oak_planks") + w:total("minecraft:chest") * 8 == 296,
    "cancelling returns everything", w.ctl)
end

-- A mixer: input chest, output chest, switched by redstone. Things inside it are in no chest at all.
local function mixer(w)
  w:chest("minecraft:chest_5", "minecraft:chest", 27, {})
  w:chest("minecraft:chest_6", "minecraft:chest", 27, {})
  w:chest("minecraft:barrel_8", "minecraft:barrel", 27, { { "minecraft:copper_ingot", 20 }, { "create:zinc_ingot", 20 } })
  w.mc = w:computer("computer_7", "csn-machine.lua")
  w.mc.files["csn/state/machine"] = json.serialise({ m = { "create:mixing" }, input = "minecraft:chest_5", output = "minecraft:chest_6", heat = "heated", batch = 4, side = "left" })
  enroll(w, w.mc, "machine")
  w.inside = 0
  local t = 0
  w.machines = { function()
    t = t + 1
    if t % 20 ~= 0 or not w.mixerOn(w) then return end
    local b = w.blocks["minecraft:chest_5"]
    if w.inside > 0 then w.inside = 0 W.put(w, w.blocks["minecraft:chest_6"], "create:brass_ingot", nil, 2) return end
    local cu, zn
    for i, s in pairs(b.slots) do if s.name == "minecraft:copper_ingot" then cu = i elseif s.name == "create:zinc_ingot" then zn = i end end
    if cu and zn then
      for _, i in ipairs({ cu, zn }) do b.slots[i].count = b.slots[i].count - 1 if b.slots[i].count == 0 then b.slots[i] = nil end end
      w.inside = 1
    end
  end }
  w.mixerOn = function() return w.mc.redstone end
end
local function metal(w) return w:total("minecraft:copper_ingot") * 2 + w:total("create:brass_ingot") + w.inside * 2 end

if not ONLY or ONLY == "basic" then
  local w = world() mixer(w) w:run(14)
  startJob(w, "brass", "Brass Ingot", 20) press(w, " Start ")
  check(w:run(200, function() return jobsLeft(w) == 0 end) and w:total("create:brass_ingot") == 20 and metal(w) == 40, "a mixer makes brass in batches", w.ctl)
  startJob(w, "brass", "Brass Ingot", 8) press(w, " Start ") w:run(6)
  w.blocks["minecraft:chest_6"].here, w.blocks["minecraft:chest_5"].here = false, false
  w:kill(w.mc) w:run(60)
  check(jobsLeft(w) == 1 and not screen(w, "stopped producing"), "an unloaded machine is waited for", w.ctl)
  w.blocks["minecraft:chest_6"].here, w.blocks["minecraft:chest_5"].here = true, true
  w:boot(w.mc)
  check(w:run(200, function() return jobsLeft(w) == 0 end) and metal(w) == 40 and w:total("create:brass_ingot") == 28, "and finishes when it returns", w.ctl)
end

-- Everything a machine test needs: its computer, already set up.
local function machine(w, name, cfg)
  local c = w:computer(name, "csn-machine.lua")
  c.files["csn/state/machine"] = json.serialise(cfg)
  return enroll(w, c, "machine")
end
local function has(b, name) for i, s in pairs(b.slots) do if s.name == name then return i, s end end end
local function eat(b, name, n)
  local i, s = has(b, name)
  if not i or s.count < n then return false end
  s.count = s.count - n
  if s.count == 0 then b.slots[i] = nil end
  return true
end

-- A 5 x 3 wall of crafters making 40 mm fuses; it answers to redstone pulses like Create's.
local function wall(w)
  local grid = {}
  for y = 1, 3 do
    grid[y] = {}
    for x = 1, 5 do
      grid[y][x] = "create:mechanical_crafter_" .. (y * 10 + x)
      w:chest(grid[y][x], "create:mechanical_crafter", 1, {})
    end
  end
  w:chest("minecraft:chest_7", "minecraft:chest", 27, {})
  w:chest("minecraft:barrel_7", "minecraft:barrel", 27, { { "minecraft:gunpowder", 30 }, { "create:iron_sheet", 10 },
    { "minecraft:redstone", 10 }, { "tacz_c:primer", 10 } })
  w.wall = machine(w, "computer_8", { m = { "create:mechanical_crafting" }, grid = grid, output = "minecraft:chest_7", side = "left" })
  local seen = 0
  w.machines = { function()
    if (w.wall.pulses or 0) == seen then return end
    seen = w.wall.pulses
    local rows, all = {}, {}
    for y = 1, 3 do for x = 1, 5 do
      local b = w.blocks[grid[y][x]]
      rows[#rows + 1] = b.slots[1] and b.slots[1].name or "."
      if b.slots[1] then all[#all + 1] = b.slots[1].name b.slots[1] = nil end
    end end
    local g, r, i, p, _ = "minecraft:gunpowder", "minecraft:redstone", "create:iron_sheet", "tacz_c:primer", "."
    local out = w.blocks["minecraft:chest_7"]
    if table.concat(rows) == table.concat({ _, _, g, _, _, i, g, r, _, p, _, _, g, _, _ }) and not w.broken then
      W.put(w, out, "tacz_c:fuse_40mm", nil, 15)
    else for _, n in ipairs(all) do W.put(w, out, n, nil, 1) end end
  end }
end
local function gunpowder(w) return w:total("minecraft:gunpowder") + w:total("tacz_c:fuse_40mm") / 5 end

-- The user's own hardware on Warzone: one deployer over one depot, and a turtle.
local mechanism
for _, r in ipairs(cut) do if r.id == "create:sequenced_assembly/precision_mechanism" then mechanism = r end end
local DEPLOYER, DEPOT = "create:deployer_31", "create:depot_142"
local function depotBench(w, o)
  o = o or {}
  w:chest(DEPLOYER, "create:deployer", 1, {})
  w:chest(DEPOT, "create:depot", 9, {})
  w:chest("minecraft:barrel_7", "minecraft:barrel", 27, { { "create:golden_sheet", 9 }, { "create:cogwheel", 40 },
    { "create:large_cogwheel", 40 }, { "minecraft:iron_nugget", 40 } })
  w:bench({ { m = "create:deploying", tool = DEPLOYER, depot = DEPOT } }, mechanism, o.rolls or { "create:golden_sheet", "create:precision_mechanism" })
  if not o.bare then
    local c = json.unserialise(w.ctl.files["csn/state/config"])
    c.workers = { machine_1 = { role = "machine", here = true, cfg = { m = {}, stations = { { m = "create:deploying", tool = DEPLOYER, depot = DEPOT } } } } }
    w.ctl.files["csn/state/config"] = json.serialise(c)
    w:kill(w.ctl) w:boot(w.ctl)
  end
end
local function start(w, query, label, n) startJob(w, query, label, n) press(w, " Start ") end
-- Nothing lost, nothing fed twice, nothing left lying about.
local function benchClean(w)
  for _, n in ipairs({ "create:cogwheel", "create:large_cogwheel", "minecraft:iron_nugget" }) do
    if w:total(n) ~= 40 - (w.used[n] or 0) then return "lost " .. n end
    if (w.used[n] or 0) ~= w.tries * 5 then return "used " .. tostring(w.used[n]) .. " " .. n .. " in " .. w.tries .. " tries" end
  end
  if next(w.blocks[DEPLOYER].slots) or next(w.blocks[DEPOT].slots) then return "something is left on the bench" end
  return nil
end

-- Several stations: deploy, fill, press twice, cut.
local many = { id = "test:gadget", m = "create:sequenced_assembly", part = "test:half_gadget", loops = 3,
    ["in"] = { { i = "test:plate", n = 1 }, { i = "test:screw", n = 3 }, { f = "test:glue", n = 750 } },
    steps = { { m = "create:deploying", ["in"] = { { i = "test:screw", n = 1 } } }, { m = "create:filling", ["in"] = { { f = "test:glue", n = 250 } } },
      { m = "create:pressing", ["in"] = {} }, { m = "create:pressing", ["in"] = {} }, { m = "create:cutting", ["in"] = {} } }, o = { { i = "test:gadget", n = 1 } } }
local function gadgetWorld()
  local w = world()
  for i = 1, 4 do w:chest("create:depot_" .. i, "create:depot", 9, {}) end
  w:chest("create:deployer_1", "create:deployer", 1, {}) w:tank("create:spout_1", "create:spout", nil, 0, 1000) w:chest("create:mechanical_saw_1", "create:mechanical_saw", 1, {})
  w:chest("minecraft:barrel_7", "minecraft:barrel", 27, { { "test:plate", 5 }, { "test:screw", 20 } }) w:tank("create:fluid_tank_7", "create:fluid_tank", "test:glue", 5000)
  local st = { { m = "create:deploying", tool = "create:deployer_1", depot = "create:depot_1" }, { m = "create:filling", tool = "create:spout_1", depot = "create:depot_2" },
    { m = "create:pressing", depot = "create:depot_3" }, { m = "create:cutting", tool = "create:mechanical_saw_1", depot = "create:depot_4" } }
  w:bench(st, many, { "test:gadget" })
  local c = json.unserialise(w.ctl.files["csn/state/config"])
  c.workers = { machine_1 = { role = "machine", here = true, cfg = { m = {}, stations = st } } }
  w.ctl.files["csn/state/config"] = json.serialise(c) w:kill(w.ctl) w:boot(w.ctl)
  return w
end
-- Run fn with a recipe pack of its own.
local function swap(list, groups, fn)
  local oldBody, oldManifest, oldCrafts = body, manifest, crafts
  local it, fl = {}, {}
  for _, r in ipairs(list) do for _, o in ipairs(r.o) do
    local t, id = o.f and fl or it, o.f or o.i
    local ns, path = id:match("(.-):(.+)")
    t[ns] = t[ns] or {} t[ns][path] = { 1 }
  end end
  body = json.serialiseJSON({ groups = groups, recipes = list })
  manifest = json.serialiseJSON({ format = 1, name = "Test", recipes = #list, rev = "core", files = { { "a.json", #body } }, items = it, fluids = fl })
  crafts = {}
  for _, r in ipairs(list) do if r.m == "crafting" then r.groups = groups crafts[#crafts + 1] = r end end
  for _, r in ipairs(list) do r.groups = nil end
  local wired = {}
  for _, r in ipairs(crafts) do local c = {} for k, v in pairs(r) do c[k] = v end c.groups = groups wired[#wired + 1] = c end
  crafts = wired
  fn()
  body, manifest, crafts = oldBody, oldManifest, oldCrafts
end
local function gadgetPack(fnc)
  local oldBody, oldManifest = body, manifest
  body = json.serialiseJSON({ groups = {}, recipes = { many } })
  manifest = json.serialiseJSON({ format = 1, name = "Test", recipes = 1, rev = "9", files = { { "a.json", #body } }, items = { test = { gadget = { 1 } } }, fluids = {} })
  fnc()
  body, manifest = oldBody, oldManifest
end

if not ONLY or ONLY == "basic" then
  -- Set the bench up on screen, then make a Precision Mechanism; the first one fails.
  local w = world() depotBench(w, { bare = true })
  w:run(14)
  click(w, " Machines ") press(w, "Add a machine") w:run(0.5)
  check(screen(w, "What is this machine?") and screen(w, "found on cable"), "the set-up screen suggests what is on the cable", w.ctl)
  typeIn(w, "deploy direct") press(w, "Depot bench") w:run(0.5)
  check(screen(w, "deployer_31") and screen(w, "depot_142"), "the only deployer and depot are chosen by themselves", w.ctl)
  press(w, " Next ") press(w, "Name on screen") typeIn(w, "bench a") w:queue(w.ctl, "key", 257) w:run(0.2) press(w, " Next ") w:run(0.3)
  press(w, "Test the conn") w:run(1)
  check(screen(w, "empty"), "connections can be tested before saving", w.ctl)
  press(w, "[ Save ]") w:run(1)
  check(screen(w, "bench a") and screen(w, "depot bench") and screen(w, "idle"), "the bench is ready without a computer of its own", w.ctl)
  start(w, "precision", "Precision Mechanism", 1)
  local ok = w:run(400, function() return jobsLeft(w) == 0 end)
  check(ok and w:total("create:precision_mechanism") == 1 and w.tries == 2 and not benchClean(w) and w:total("create:golden_sheet") == 8,
    "one deployer and one depot make a Precision Mechanism; a failed one is stored and retried", w.ctl)

  -- Change it on screen, with the keyboard only.
  click(w, " Machines ") press(w, "bench a") w:run(0.3) press(w, " Edit ") w:run(0.3)
  check(screen(w, "Check and save"), "an existing machine opens at its summary", w.ctl)
  press(w, " Back ") press(w, "Only makes") typeIn(w, "shaft") w:queue(w.ctl, "key", 258) w:run(0.3)
  check(screen(w, "is not an item ID") and not screen(w, "[ Save ]"), "a wrong item ID cannot be saved", w.ctl)
  press(w, " Back ") press(w, "Only makes") for _ = 1, 9 do w:queue(w.ctl, "key", 259) end typeIn(w, "create:precision_mechanism") w:queue(w.ctl, "key", 258) w:run(0.3)
  w:queue(w.ctl, "key", 257) w:run(1)
  check(screen(w, "+ Add a machine") and json.unserialise(w.ctl.files["csn/state/config"]).workers.machine_1.cfg.only == "create:precision_mechanism", "settings are changed with the keyboard alone", w.ctl)
  press(w, "bench a") press(w, " Remove ") w:run(0.3)
  check(not screen(w, "bench a"), "and a machine can be removed", w.ctl)

  -- A machine computer without settings, set up from the controller.
  local mc = enroll(w, w:computer("computer_405", "csn-machine.lua"), "machine")
  w:run(10) click(w, " Machines ")
  check(W.show(mc):find("What is this machine?", 1, true) and screen(w, "not set up yet"), "a new machine computer reports in and shows the set-up screen", mc)
  press(w, "computer_405") press(w, " Edit ") typeIn(w, "mixer") press(w, "Mixer, fed") w:run(0.5)
  check(screen(w, "Where do ITEMS go in?"), "chests are asked for", w.ctl)
  press(w, "minecraft:chest_1") press(w, " Next ") press(w, "minecraft:chest_2") press(w, " Next ") press(w, " Next ") w:run(0.3)
  press(w, "Redstone side") w:run(0.2) press(w, "Heat") w:run(0.2) press(w, " Next ") w:run(0.3) press(w, "[ Save ]") w:run(8)
  local got = json.unserialise(mc.files["csn/state/machine"] or "{}")
  check(got.m and got.m[1] == "create:mixing" and got.input == "minecraft:chest_1" and got.output == "minecraft:chest_2" and got.side == "left" and got.heat == "heated",
    "the controller sends the settings to that computer", w.ctl)
  check(screen(w, "computer_405  mixing") and screen(w, "idle"), "which restarts with them", w.ctl)
  press(w, "Add a machine") typeIn(w, "press on") press(w, "Press on a basin, fed") w:run(1)
  check(screen(w, "used by computer_405"), "blocks of other machines cannot be chosen", w.ctl)
  press(w, " Cancel ")

  -- Trouble at the bench.
  w = world() depotBench(w, { rolls = { "create:precision_mechanism" } }) w:run(14)
  w.jammed = true
  start(w, "precision", "Precision Mechanism", 1) w:run(50) click(w, " Jobs ")
  check(screen(w, "is not happening") and (w.used["create:cogwheel"] or 0) == 0, "a bench that does not work says so", w.ctl)
  w:run(260)
  check(jobsLeft(w) == 1 and screen(w, "not happening"), "and pauses", w.ctl)
  w.jammed = nil press(w, "Precision") press(w, " Resume")
  check(w:run(200, function() return jobsLeft(w) == 0 end) and w:total("create:precision_mechanism") == 1 and not benchClean(w), "then goes on where it was", w.ctl)
  start(w, "precision", "Precision Mechanism", 1) w:run(12)
  w.blocks[DEPOT].here = false w:run(40) w.blocks[DEPOT].here = true w.blocks[DEPLOYER].here = false w:run(40) w.blocks[DEPLOYER].here = true
  check(w:run(200, function() return jobsLeft(w) == 0 end) and w:total("create:precision_mechanism") == 2 and w.tries == 2 and not benchClean(w), "an unloaded bench is waited for", w.ctl)
  start(w, "precision", "Precision Mechanism", 1) w:run(12) click(w, " Jobs ") press(w, "Precision") press(w, " Cancel ") press(w, " Stop now ") w:run(20)
  check(jobsLeft(w) == 0 and not next(w.blocks[DEPLOYER].slots) and not next(w.blocks[DEPOT].slots) and w:total(mechanism.part) == 1, "stopping stores the unfinished part", w.ctl)

  -- Missing intermediates are made by the turtle.
  w = world() depotBench(w, { rolls = { "create:precision_mechanism" } })
  w.blocks["minecraft:barrel_7"].slots = { { name = "create:golden_sheet", count = 3 }, { name = "create:cogwheel", count = 1 }, { name = "create:andesite_alloy", count = 30 } }
  w:run(14) start(w, "precision", "Precision Mechanism", 1)
  check(w:run(400, function() return jobsLeft(w) == 0 end) and w:total("create:precision_mechanism") == 1 and w.tries == 1 and w.dropped == 0, "cogwheels, shafts and nuggets are made first", w.ctl)

  gadgetPack(function()
  local w = gadgetWorld() w:run(14)
  start(w, "gadget", "Gadget", 2)
  check(w:run(400, function() return jobsLeft(w) == 0 end) and w:total("test:gadget") == 2 and w.tries == 2 and w:total("test:screw") == 14 and w:total("test:glue") == 3500,
    "deployer, spout, press and saw share one sequence", w.ctl)
  end)

  -- A big disk keeps every recipe.
  w = world() w.disk = 1000000000 w:kill(w.ctl) w:boot(w.ctl) w:run(20)
  check(w.ctl.files["csn/cache/warzone/recipes/a.json"], "a big disk keeps all recipes")
end

if not ONLY or ONLY == "basic" then
  local w = world() wall(w) w:run(14)
  startJob(w, "fuse", "Fuse 40mm", 40) press(w, " Start ")
  check(w:run(200, function() return jobsLeft(w) == 0 end) and w:total("tacz_c:fuse_40mm") == 45 and gunpowder(w) == 30,
    "mechanical crafters are filled cell by cell and started", w.ctl)
  w.broken = true
  startJob(w, "fuse", "Fuse 40mm", 15) press(w, " Start ")
  w:run(900)
  click(w, " Jobs ")
  check(jobsLeft(w) == 1 and gunpowder(w) == 30 and screen(w, "made no Fuse"), "a wall that makes nothing is paused, items returned", w.ctl)

  -- An assembly line that fails now and then.
  w = world()
  w:chest("minecraft:chest_7", "minecraft:chest", 27, {})
  w:chest("minecraft:chest_8", "minecraft:chest", 27, {})
  w:chest("minecraft:barrel_7", "minecraft:barrel", 27, { { "create:golden_sheet", 30 }, { "create:cogwheel", 64 }, { "create:cogwheel", 64 },
    { "create:large_cogwheel", 64 }, { "create:large_cogwheel", 64 }, { "minecraft:iron_nugget", 64 }, { "minecraft:iron_nugget", 64 } })
  machine(w, "computer_9", { m = { "create:sequenced_assembly" }, only = "create:precision_mechanism", input = "minecraft:chest_7",
    output = "minecraft:chest_8", batch = 2, quiet = 20 })
  local t, tries = 0, 0
  w.machines = { function()
    t = t + 1
    local b, out = w.blocks["minecraft:chest_7"], w.blocks["minecraft:chest_8"]
    if t % 60 == 0 and has(b, "create:golden_sheet") then
      eat(b, "create:golden_sheet", 1)
      for _, n in ipairs({ "create:cogwheel", "create:large_cogwheel", "minecraft:iron_nugget" }) do assert(eat(b, n, 5), "line starved of " .. n) end
      tries = tries + 1
      W.put(w, out, tries % 3 == 0 and "create:golden_sheet" or "create:precision_mechanism", nil, 1)
    end
  end }
  w:run(14)
  startJob(w, "precision", "Precision Mechanism", 6) press(w, " Start ")
  check(w:run(900, function() return jobsLeft(w) == 0 end) and w:total("create:precision_mechanism") >= 6
    and w:total("create:cogwheel") == 128 - 5 * tries, "an assembly line is run until enough really came out (" .. tries .. " tries)", w.ctl)

  -- A distillation tower: one oil in, three products out of three different blocks.
  w = world()
  w:tank("create:fluid_tank_5", "create:fluid_tank", "petrochem:oil_residue", 4000)
  for i = 6, 9 do w:tank("create:fluid_tank_" .. i, "create:fluid_tank", nil, 0) end
  w:tank("petrochem:distillation_controller_1", "petrochem:distillation_controller", nil, 0)
  local outs = {}
  for i = 1, 3 do outs[i] = "petrochem:distillation_output_" .. i w:tank(outs[i], "petrochem:distillation_output", nil, 0) end
  local cfg = { m = { "petrochem:distilling" }, mode = "DISTIL_FLASH", fluidIn = "petrochem:distillation_controller_1", fluidOut = outs, batch = 2 }
  local tower = machine(w, "computer_10", cfg)
  w.machines = { function()
    local a = w.blocks["petrochem:distillation_controller_1"].tank
    if a.name == "petrochem:oil_residue" and a.amount >= 800 then
      a.amount = a.amount - 800
      for i, o in ipairs({ { "petrochem:heavy_oil_residue", 200 }, { "petrochem:heavy_gas_oil", 300 }, { "petrochem:fuel_oil", 300 } }) do
        local tk = w.blocks[outs[i]].tank
        tk.name, tk.amount = o[1], tk.amount + o[2]
      end
    end
  end }
  w:run(14)
  startJob(w, "heavy_gas", "Heavy Gas Oil", 900)
  check(screen(w, "No worker"), "a tower in the wrong mode is not used", w.ctl)
  cfg.mode = "DISTIL_VACUUM"
  tower.files["csn/state/machine"] = json.serialise(cfg)
  w:kill(tower) w:boot(tower) w:run(8)
  startJob(w, "heavy_gas", "Heavy Gas Oil", 900)
  check(screen(w, "No worker"), "settings changed at the machine computer itself are not used", w.ctl)
  click(w, " Machines ") press(w, "computer_10") press(w, " Accept new settings ") w:run(1)
  startJob(w, "heavy_gas", "Heavy Gas Oil", 900) press(w, " Start ")
  check(w:run(200, function() return jobsLeft(w) == 0 end) and w:total("petrochem:heavy_gas_oil") == 900 and w:total("petrochem:fuel_oil") == 900
    and w:total("petrochem:oil_residue") == 1600 and w.blocks[outs[3]].tank.amount == 0, "the right mode refines oil and stores every product", w.ctl)

  -- Two machines given the same chest.
  machine(w, "computer_11", { m = { "create:milling" }, input = outs[1], output = "minecraft:chest_1" })
  w:run(10)
  click(w, " Network ")
  check(screen(w, "already used by"), "two machines sharing a block are reported", w.ctl)
end

if not ONLY or ONLY == "basic" then
  -- Priorities.
  local w = world()
  w:chest("minecraft:barrel_5", "minecraft:barrel", 27, {})
  w:run(14) click(w, " Storage ") press(w, "minecraft:barrel_5") press(w, " + ")
  check(screen(w, "Priority 1"), "a block's priority can be set", w.ctl)
  W.put(w, w.blocks["minecraft:chest_2"], "minecraft:oak_log", nil, 20) w:run(10)
  check(W.show and has(w.blocks["minecraft:barrel_5"], "minecraft:oak_log") and w.blocks["minecraft:barrel_5"].slots[1].count == 20, "high priority storage fills first")
  click(w, " Items ") press(w, "Oak Log") typeIn(w, "70") press(w, " Send ") w:run(3)
  check(w.blocks["minecraft:barrel_5"].slots[1].count == 20, "and is emptied last")

  -- Excluded chests are never touched, whatever is asked.
  click(w, " Storage ") press(w, "minecraft:barrel_5") press(w, " ignore ") click(w, " Items ") w:run(5)
  press(w, "Oak Log") typeIn(w, "999") press(w, " Send ") w:run(3)
  W.put(w, w.blocks["minecraft:chest_2"], "minecraft:dirt", nil, 64) w:run(8)
  check(w.blocks["minecraft:barrel_5"].slots[1].count == 20 and not has(w.blocks["minecraft:barrel_5"], "minecraft:dirt"), "an ignored chest is neither emptied nor filled", w.ctl)

  -- Fluids are sent in mB.
  w = world() w:run(14)
  click(w, " Storage ") press(w, "create:fluid_tank_2") press(w, " output ") w:run(4)
  click(w, " Items ") press(w, "Lava") typeIn(w, "1500") press(w, " Send ") w:run(3)
  check(w.blocks["create:fluid_tank_2"].tank.amount == 1500 and w:total("minecraft:lava") == 3000, "fluid is sent to an output tank by the mB", w.ctl)

  -- Keeping things in stock.
  w = world() w:run(14)
  click(w, " Items ") typeIn(w, "chest") press(w, "Chest") typeIn(w, "4") press(w, " Keep ")
  check(w:run(120, function() return w:total("minecraft:chest") == 4 and jobsLeft(w) == 0 end), "stock is made without asking", w.ctl)
  w:run(40)
  check(w:total("minecraft:chest") == 4, "but no more than asked")
  press(w, " Send ") w:run(3)
  for i in pairs(w.blocks["minecraft:chest_3"].slots) do w.blocks["minecraft:chest_3"].slots[i] = nil end
  check(w:run(120, function() return w:total("minecraft:chest") == 4 and jobsLeft(w) == 0 end), "and is made again after some is taken", w.ctl)

  -- Emergency stop, in the middle of a job.
  w = world() w:run(14)
  startJob(w, "chest", "Chest", 9) press(w, " Start ") w:run(1)
  click(w, " STOP ") w:run(0.5)
  local moves = w.moves
  W.put(w, w.blocks["minecraft:chest_2"], "minecraft:dirt", nil, 5)
  w:run(20) w:kill(w.ctl) w:boot(w.ctl) w:run(30)
  check(w.moves == moves and screen(w, "EMERGENCY STOP"), "after STOP nothing moves, even after a restart", w.ctl)
  click(w, " RESUME ALL ")
  check(w:run(120, function() return jobsLeft(w) == 0 end) and w:total("minecraft:chest") == 9 and w:total("minecraft:oak_log") == 56, "and the job finishes after resuming", w.ctl)

  -- Recipe view, and recipes only known from JEI.
  click(w, " Items ") typeIn(w, "brass") press(w, "Brass Ingot") press(w, " Recipe ") w:run(2) w:queue(w.ctl, "key", 267) w:run(0.2)
  check(screen(w, "create:mixing (heated)") and screen(w, "no machine set up"), "recipes can be inspected, with the reason they cannot run", w.ctl)
  for _, r in ipairs(cut) do if r.id == "minecraft:hopper" then r.jei = true end end
  body = json.serialiseJSON({ groups = groups, recipes = (function() local c = {} for i, r in ipairs(cut) do c[i] = {} for k, v in pairs(r) do if k ~= "groups" then c[i][k] = v end end end return c end)() })
  local old = manifest
  manifest = json.serialiseJSON({ format = 1, name = "Test", recipes = #cut, rev = "2", files = { { "a.json", #body } }, items = items, fluids = fluids })
  w = world() w:run(14)
  startJob(w, "hopper", "Hopper", 1)
  check(screen(w, "No worker here can make this") and not screen(w, " Start "), "a recipe known only from JEI is never run", w.ctl)
  for _, r in ipairs(cut) do r.jei = nil end
  body = json.serialiseJSON({ groups = groups, recipes = (function() local c = {} for i, r in ipairs(cut) do c[i] = {} for k, v in pairs(r) do if k ~= "groups" then c[i][k] = v end end end return c end)() })
  manifest = json.serialiseJSON({ format = 1, name = "Test", recipes = #cut, rev = "3", files = { { "a.json", #body } }, items = items, fluids = fluids })

  -- A terminal computer elsewhere on the cable.
  w = world()
  local tc = enroll(w, w:computer("computer_20", "csn-terminal.lua"), "terminal")
  local n = 0
  w:run(20) login(w, tc)
  w.lose = function(m, c) if c ~= w.ctl or m.t ~= "d" then return false end n = n + 1 return n % 4 == 0 end
  w:run(20)
  check(W.show(tc):find("Oak Log", 1, true), "a terminal computer shows the storage", tc)
  for ch in ("lava"):gmatch(".") do w:queue(tc, "char", ch) end
  w:run(12)
  check(W.show(tc):find("Lava", 1, true) and not W.show(tc):find("Oak Log", 1, true) and screen(w, "Oak Log"), "has its own search, and repairs lost messages", tc)
  w:kill(w.ctl) w:run(40)
  check(W.show(tc):find("Connection lost", 1, true), "and says when the controller is gone", tc)
  w:boot(w.ctl) w:run(20)
  check(W.show(tc):find("log in", 1, true) and not W.show(tc):find("Oak", 1, true), "then comes back, and wants to know who is there", tc)
  w.lose = nil login(w, tc) w:run(3)
  check(W.show(tc):find("Items", 1, true), "and shows everything again after logging in", tc)

  for _, tab in ipairs({ "Items", "Jobs", "Stock", "Machines", "Refinery", "Stats", "Storage", "Network", "Setup", "More" }) do click(w, " " .. tab .. " ") w:run(0.3) if tab == "Network" or tab == "Refinery" then hostPrint(W.show(w.ctl)) end end
  check(true, "every screen draws")
end

-- ------------------------------------------------------------- crash at every single step
local function crashes(name, victim, build, begin, verify, stride)
  local at, runs, seen = 0, 0, {}
  while true do
    at = at + stride
    local w = build()
    w:run(14)
    begin(w)
    w.victim, w.ops, w.killAt = w[victim], 0, at
    local ok, done = pcall(w.run, w, 400, function() return jobsLeft(w) == 0 and w.ctl.on and (w.killed or w.now > 14 / 0.05 + 1200) end)
    if ok then w:run(25) end
    if not w.killed then break end
    runs = runs + 1
    seen[w.killed:match("^%a+")] = true
    local why = not ok and done or not done and "job never finished" or verify(w)
    if why then error(("%s: crash #%d (%s): %s\n%s\n%s"):format(name, at, w.killed, why, w.ctl.files["csn/state/jobs"] or "-", W.show(w.ctl)), 0) end
  end
  check(runs > 5, ("%s: survived a crash at each of %d points"):format(name, runs))
end

if not ONLY or ONLY == "basic" then
  -- Setting up a wall of crafters on the machine computer itself.
  local w = world()
  for i = 1, 4 do w:chest("create:mechanical_crafter_" .. i, "create:mechanical_crafter", 1, {}) end
  local m = enroll(w, w:computer("computer_32", "csn-machine.lua"), "machine")
  w:run(1)
  local real1 = w.ctl
  w.ctl = m
  typeIn(w, "wall") press(w, "Wall of mech") w:run(0.3)
  press(w, "Crafters wide") press(w, "Crafters high") w:run(0.2)
  for y, row in ipairs(m.screen.rows) do if y > 2 and row:find("Crafters wide", 1, true) then break end end
  press(w, "Find each") w:run(1.5)
  local order = { 3, 1, 4, 2 }
  w.ctl = m
  for i = 1, 4 do
    check(screen(w, "number " .. ((i - 1) % 2 + 1)), "asks for crafter " .. i, m)
    w.blocks["create:mechanical_crafter_" .. order[i]].slots[1] = { name = "minecraft:dirt", count = 1 }
    w:run(2.5)
  end
  click(w, " Next ") press(w, "minecraft:chest_1") click(w, " Next ") w:run(0.3) press(w, "Redstone pulse") click(w, " Next ") w:run(0.3) press(w, "[ Save ]") w:run(5)
  w.ctl = real1
  local cfg = json.unserialise(m.files["csn/state/machine"])
  check(cfg.grid[1][1]:sub(-1) == "3" and cfg.grid[1][2]:sub(-1) == "1" and cfg.grid[2][1]:sub(-1) == "4" and cfg.grid[2][2]:sub(-1) == "2" and cfg.side == "left",
    "setup finds each crafter by watching it")

  -- The diagnostic program looks at everything and moves nothing.
  w = world() w:kill(w.ctl) w:kill(w.t1)
  local d = w:computer("computer_40", "csn-diag.lua")
  w:kill(d) d.answers, d.once, d.whole = {}, true, true w:boot(d)
  check(w:run(20, function() return d.done end) and d.files["csn-report.txt"]:find("create:item_vault_1  (on the cable)", 1, true)
    and d.files["csn-report.txt"]:find("minecraft:lava, 3000 mB", 1, true) and w.moves == nil or w.moves == 0, "the diagnostic program reports every block", d)
end

if not ONLY or ONLY == "basic" then
  -- An advanced monitor with its on-screen keyboard.
  local w = world()
  w.ctl.monitor = W.screen(36, 24)
  w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  local function touch(text)
    for y, row in ipairs(w.ctl.monitor.rows) do
      local x = row:find(text, 1, true)
      if x then w:queue(w.ctl, "monitor_touch", "top", x, y) w:run(0.2) return end
    end
    error("not on monitor: " .. text .. "\n" .. table.concat(w.ctl.monitor.rows, "\n"), 0)
  end
  local function on(text) return table.concat(w.ctl.monitor.rows, "\n"):find(text, 1, true) end
  local function letter(ch)
    for y, row in ipairs(w.ctl.monitor.rows) do
      if row:find("^1 2 3") or row:find("^q w e") or row:find("^a s d") or row:find("^z x c") then
        local x = ch == " " and (row:find("^z x c") and 15 or nil) or ch ~= " " and row:find(ch, 1, true) -- the space bar is between m and :
        if x and x < 21 then w:queue(w.ctl, "monitor_touch", "top", x, y) w:run(0.1) return end
      end
    end
    error("no key " .. ch, 0)
  end
  for ch in BOSS:gmatch(".") do letter(ch) end
  touch("Password:")
  for ch in SECRET:gmatch(".") do letter(ch) end
  touch(" Log in ") w:run(1)
  touch("Find:")
  touch("l _") touch("a s d") touch("v b n")
  check(on("Lava") and not on("Oak Log"), "a monitor has its own touch keyboard")
  touch("ok") touch("[x]") touch("Oak Log") touch(" +64") touch(" Send ") w:run(3)
  check(on("Sent 64"), "and can send items")
end

if not ONLY or ONLY == "crash" or ONLY == "four" then
  gadgetPack(function()
    crashes("controller, four stations", "ctl", gadgetWorld, function(w) start(w, "gadget", "Gadget", 1) end, function(w)
      if w:total("test:gadget") ~= 1 or w.tries ~= 1 then return "made " .. w:total("test:gadget") .. " in " .. w.tries .. " tries" end
      if w:total("test:screw") ~= 17 or w:total("test:glue") ~= 4250 then return "used too much" end
      for i = 1, 4 do if next(w.blocks["create:depot_" .. i].slots) then return "left on a depot" end end
    end, 1)
  end)
end
if not ONLY or ONLY == "crash" then
  local function chestJob(w) startJob(w, "chest", "Chest", 5) press(w, " Start ") end
  local function verifyChest(w)
    local c, l, p = w:total("minecraft:chest"), w:total("minecraft:oak_log"), w:total("minecraft:oak_planks")
    if w.dropped > 0 then return "items dropped" end
    if l * 4 + p + c * 8 ~= 296 then return ("items lost: %d logs %d planks %d chests"):format(l, p, c) end
    if c ~= 5 then return "made " .. c .. " chests, not 5" end
    if next(w.blocks.turtle_1.slots) then return "items left in turtle" end
  end
  crashes("controller, turtle job", "ctl", world, chestJob, verifyChest, 1)
  crashes("turtle", "t1", world, chestJob, verifyChest, 1)
  local function fuses(w) startJob(w, "fuse", "Fuse 40mm", 15) press(w, " Start ") end
  local function verifyFuse(w)
    if gunpowder(w) ~= 30 then return "items lost: " .. gunpowder(w) end
    if w:total("tacz_c:fuse_40mm") < 15 then return "not made" end
    for i = 11, 35 do local b = w.blocks["create:mechanical_crafter_" .. i] if b and next(b.slots) then return "items left in crafters" end end
  end
  local function walled() local w = world() wall(w) return w end
  crashes("controller, crafter wall", "ctl", walled, fuses, verifyFuse, 1)
  local function make1(w) start(w, "precision", "Precision Mechanism", 1) end
  crashes("controller, depot bench", "ctl", function() local w = world() depotBench(w) return w end, make1, function(w)
    if w:total("create:precision_mechanism") ~= 1 then return "made " .. w:total("create:precision_mechanism") end
    if w.tries ~= 2 then return w.tries .. " tries instead of 2" end
    return benchClean(w)
  end, 1)
  crashes("controller, machine job", "ctl", function() local w = world() mixer(w) return w end,
    function(w) startJob(w, "brass", "Brass Ingot", 12) press(w, " Start ") end,
    function(w)
      if metal(w) ~= 40 then return "metal lost: " .. metal(w) end
      if w:total("create:brass_ingot") < 12 then return "only " .. w:total("create:brass_ingot") .. " brass" end
      if w:total("create:brass_ingot") > 20 then return "far too much brass" end
      if next(w.blocks["minecraft:chest_5"].slots) or next(w.blocks["minecraft:chest_6"].slots) then return "items left in machine" end
    end, 1)
end
if not ONLY or ONLY == "crash" then
  -- Everything going wrong at once, at random.
  for seed = 1, 40 do
    math.randomseed(seed)
    local w = world({ turtles = 2 })
    w:run(14) startJob(w, "chest", "Chest", 7) press(w, " Start ")
    local ends = w.now + 2400
    w.lose = function() return w.now < ends and math.random() < 0.1 end
    w.each = function()
      if w.now >= ends then for _, b in pairs(w.blocks) do b.here = true end return end
      if math.random() < 0.01 then
        local names = { "minecraft:chest_1", "create:item_vault_1", "turtle_1", "turtle_2" }
        local b = w.blocks[names[math.random(#names)]]
        b.here = not b.here
      end
      if math.random() < 0.004 then
        local c = ({ w.ctl, w.t1, w.t2 })[math.random(3)]
        if c.on then w:kill(c) c.reboot = w.now + math.random(5, 100) end
      end
    end
    local done = w:run(600, function() return w.now > ends and w.ctl.on and jobsLeft(w) == 0 end)
    w.each, w.lose = nil, nil
    w:run(25)
    local c, l, p = w:total("minecraft:chest"), w:total("minecraft:oak_log"), w:total("minecraft:oak_planks")
    if not done or w.dropped > 0 or l * 4 + p + c * 8 ~= 296 or c < 7 or next(w.blocks.turtle_1.slots) or next(w.blocks.turtle_2.slots) then
      error(("chaos seed %d: done=%s dropped=%d logs=%d planks=%d chests=%d\n%s\n%s"):format(seed, tostring(done), w.dropped, l, p, c, w.ctl.files["csn/state/jobs"] or "-", W.show(w.ctl)), 0)
    end
    if c > 7 then w.extra = true extraRuns = (extraRuns or 0) + 1 end
  end
  check(true, "40 random runs of unloading, crashes and lost messages lost nothing (" .. (extraRuns or 0) .. " made extra)")
end

-- ------------------------------------------------------------- machines worked directly
local raw = { "test:a", "test:b", "test:cat", "test:ore", "minecraft:charcoal", "create:blaze_cake" }
local kit = {
  -- "junk" needs only part of what "alloy" needs: it must never get the chance.
  { id = "test:junk", m = "create:mixing", ["in"] = { { i = "test:a", n = 3 } }, o = { { i = "test:junk", n = 1 } } },
  { id = "test:alloy", m = "create:mixing", heat = "heated", ["in"] = { { i = "test:a", n = 3 }, { i = "test:b", n = 1 }, { f = "test:juice", n = 250 } },
    o = { { i = "test:alloy", n = 2 }, { f = "test:slag", n = 100 } } },
  { id = "test:star", m = "create:mixing", heat = "superheated", ["in"] = { { i = "test:alloy", n = 2 }, { i = "test:b", n = 2 } }, o = { { i = "test:star", n = 1 } } },
  { id = "test:gel", m = "create:mixing", ["in"] = { { i = "test:b", n = 1 }, { i = "test:cat", n = 1 } }, o = { { i = "test:gel", n = 1 }, { i = "test:cat", n = 1 } } },
  { id = "test:vast", m = "create:mixing", ["in"] = { { f = "test:juice", n = 1500 } }, o = { { i = "test:vast", n = 1 } } },
  { id = "test:oil", m = "create:compacting", ["in"] = { { i = "test:dust", n = 2 } }, o = { { f = "test:oil", n = 300 }, { i = "test:cake", n = 1 } } },
  { id = "test:dust", m = "create:milling", ["in"] = { { i = "test:a", n = 1 } }, o = { { i = "test:dust", n = 1 }, { i = "test:bran", n = 1, c = 0.5 } } },
  { id = "test:crushed", m = "create:crushing", ["in"] = { { i = "test:ore", n = 1 } }, o = { { i = "test:crushed", n = 1 }, { i = "test:gravel", n = 1, c = 0.5 } } },
  { id = "test:ingot", m = "smelting", ["in"] = { { i = "test:crushed", n = 1 } }, o = { { i = "test:ingot", n = 1 } } },
  { id = "test:sheet", m = "create:pressing", ["in"] = { { i = "test:ingot", n = 1 } }, o = { { i = "test:sheet", n = 1 } } },
}
local function kitPack(fnc)
  local oldBody, oldManifest = body, manifest
  local it, fl = {}, {}
  for _, r in ipairs(kit) do for _, o in ipairs(r.o) do if o.f then fl[o.f:sub(6)] = { 1 } else it[o.i:sub(6)] = { 1 } end end end
  body = json.serialiseJSON({ groups = {}, recipes = kit })
  manifest = json.serialiseJSON({ format = 1, name = "Test", recipes = #kit, rev = "8", files = { { "a.json", #body } }, items = { test = it }, fluids = { test = fl } })
  fnc()
  body, manifest = oldBody, oldManifest
end
local BASIN, MILL, GAP, UNDER, FURNACE, PRESS, HAND = "create:basin_1", "create:millstone_1", "create:crushing_wheel_controller_1", "create:depot_1", "minecraft:furnace_9", "create:depot_2", "create:deployer_1"
local function plant(o)
  o = o or {}
  local w = world()
  local list = {}
  for i, n in ipairs(raw) do list[i] = { n, 60 } end
  if o.poor then list[5] = nil end
  w:chest("minecraft:barrel_7", "minecraft:barrel", 27, list)
  w:tank("create:fluid_tank_7", "create:fluid_tank", "test:juice", 5000)
  w:tank("create:fluid_tank_8", "create:fluid_tank", nil, 0) w:tank("create:fluid_tank_9", "create:fluid_tank", nil, 0)
  local function off() return w.jammed end
  w:basin(BASIN, "create:mixing", kit, { heat = w:burner(HAND), off = off })
  w:basin("create:basin_2", "create:compacting", kit)
  w:millstone(MILL, kit, off)
  w:wheels(GAP, UNDER, kit, off)
  w:furnace(FURNACE, "minecraft:furnace", "smelting", kit, { ["minecraft:charcoal"] = 1600 })
  w:press(PRESS, kit, off)
  if not o.bare then
    local c = json.unserialise(w.ctl.files["csn/state/config"])
    local function here(cfg) cfg.direct = true return { role = "machine", here = true, cfg = cfg } end
    c.workers = {
      machine_1 = here({ m = { "create:mixing" }, input = BASIN, fluidIn = BASIN, output = BASIN, fluidOut = BASIN, heat = "superheated", burners = { HAND }, fuel = "minecraft:charcoal" }),
      machine_2 = here({ m = { "create:compacting" }, input = "create:basin_2", fluidIn = "create:basin_2", output = "create:basin_2", fluidOut = "create:basin_2" }),
      machine_3 = here({ m = { "create:milling" }, input = MILL, fluidIn = MILL, output = MILL, fluidOut = MILL }),
      machine_4 = here({ m = { "create:crushing" }, input = GAP, fluidIn = GAP, output = UNDER }),
      machine_5 = here({ m = { "smelting" }, input = FURNACE, fluidIn = FURNACE, output = FURNACE, fluidOut = FURNACE, fuel = "minecraft:charcoal" }),
      machine_6 = here({ m = { "create:pressing" }, input = PRESS, fluidIn = PRESS, output = PRESS, fluidOut = PRESS }),
    }
    w.ctl.files["csn/state/config"] = json.serialise(c)
    w:kill(w.ctl) w:boot(w.ctl)
  end
  return w
end
-- Every item is either still there or was used by a recipe that really ran.
local function books(w)
  local n = { ["test:a"] = 60, ["test:b"] = 60, ["test:cat"] = 60, ["test:ore"] = 60, ["test:juice"] = 5000 }
  local left = {}
  for _, r in ipairs(kit) do
    local runs = (w.runs or {})[r.id] or 0
    for _, i in ipairs(r["in"]) do local k = i.i or i.f n[k] = (n[k] or 0) - i.n * runs end
    for _, o in ipairs(r.o) do local k = o.i or o.f if o.c then left[k] = true else n[k] = (n[k] or 0) + o.n * runs end end
  end
  for k, v in pairs(n) do if not left[k] and w:total(k) ~= v then return k .. ": " .. w:total(k) .. " instead of " .. v end end
  if w:total("minecraft:charcoal") + w:total("create:blaze_cake") + (w.burnt or 0) ~= 120 then return "fuel lost" end
  if w.dropped > 0 then return "dropped" end
  -- A power cut between two moves of one tick can leave a basin half loaded; what it then makes
  -- of that is counted and stored like anything else.
  if (w.runs or {})["test:junk"] and not w.killed then return "made junk" end
  return nil
end
local function idle(w)
  for _, n in ipairs({ BASIN, "create:basin_2", MILL, GAP, UNDER, PRESS, HAND }) do if next(w.blocks[n].slots) then return n .. " is not empty: " .. json.serialise(w.blocks[n].slots, { compact = true }) .. (w.ctl.files["csn/state/jobs"] or "") end end
  for _, n in ipairs({ BASIN, "create:basin_2" }) do for _, t in ipairs(w.blocks[n].tanks) do if t.amount > 0 then return n .. " holds fluid" end end end
  return nil
end
local function finished(w) return w:run(400, function() return jobsLeft(w) == 0 end) end

if not ONLY or ONLY == "direct" then kitPack(function()
  local w = plant() w:run(14)
  start(w, "alloy", "Alloy", 10)
  check(finished(w) and w:total("test:alloy") == 10 and w:total("test:slag") == 500 and not books(w), "a basin mixes items and fluid with heat, and gives both products (" .. tostring(books(w)) .. ")", w.ctl)
  w:run(25)
  check(not idle(w), "the basin is left empty and no fuel is left in the deployer: " .. tostring(idle(w)), w.ctl)
  start(w, "star", "Star", 2)
  check(finished(w) and w:total("test:star") == 2 and w:total("create:blaze_cake") < 60 and not books(w), "blaze cakes are fed only for superheated recipes", w.ctl)
  start(w, "gel", "Gel", 3)
  check(finished(w) and w:total("test:gel") == 3 and w:total("test:cat") == 60, "a recipe that gives back an ingredient works", w.ctl)
  startJob(w, "vast", "Vast", 1)
  check(screen(w, "No worker"), "a recipe that does not fit in a basin is refused", w.ctl)
  start(w, "oil", "Oil", 600)
  check(finished(w) and w:total("test:oil") == 600 and w:total("test:cake") == 2, "a press on a basin makes a fluid from milled dust", w.ctl)
  start(w, "sheet", "Sheet", 20)
  local ok = finished(w) w:run(25)
  check(ok and w:total("test:sheet") == 20 and w:total("test:ore") == 40 and not books(w) and not idle(w), "ore is crushed, smelted and pressed: " .. tostring(books(w) or idle(w)), w.ctl)
  check(w:total("test:gravel") > 0, "by-products are stored")

  -- A machine that stands still.
  w = plant() w:run(14) w.jammed = true
  start(w, "dust", "Dust", 5) w:run(200)
  check(jobsLeft(w) == 1 and screen(w, "stopped producing"), "a millstone that does not turn pauses the job", w.ctl)
  w.jammed = nil press(w, "Dust") press(w, " Resume ")
  check(finished(w) and w:total("test:dust") == 5 and not books(w), "which goes on when it turns again", w.ctl)

  -- Stopping a job whose items cannot be taken back out.
  w = plant() w:run(14) w.jammed = true
  start(w, "dust", "Dust", 5) w:run(5) press(w, "Dust") press(w, " Cancel ") w:run(0.5) press(w, " Stop now ") w:run(30)
  check(jobsLeft(w) == 0 and w.blocks[MILL].slots[1], "a stopped millstone keeps what it holds", w.ctl)
  w.jammed = nil w:run(40)
  check(w:total("test:dust") == 5 and not w.blocks[MILL].slots[2] and not books(w), "and its flour is stored once it has ground it", w.ctl)

  -- No fuel.
  w = plant({ poor = true }) w:run(14) start(w, "@test ingot", "Ingot", 2) w:run(30)
  click(w, " Jobs ")
  check(jobsLeft(w) == 1 and screen(w, "Out of Charcoal"), "running out of fuel is reported", w.ctl)
  W.put(w, w.blocks["minecraft:chest_2"], "minecraft:charcoal", nil, 5)
  check(finished(w) and w:total("test:ingot") == 2, "and work goes on when there is some", w.ctl)

  -- The basin's chunk unloads in the middle of a batch.
  w = plant() w:run(14) start(w, "alloy", "Alloy", 12)
  w:run(60, function() return next(w.blocks[BASIN].slots) end)
  w.blocks[BASIN].here = false w:run(60)
  check(jobsLeft(w) == 1 and not screen(w, "stopped producing"), "an unloaded basin is waited for", w.ctl)
  w.blocks[BASIN].here = true
  check(finished(w) and w:total("test:alloy") >= 12 and not books(w), "and used again when it returns", w.ctl)

  -- A kind of machine CSN has never heard of, described in a file.
  w = plant({ bare = true })
  w.ctl.files["csn/state/kinds"] = [[{ { m = "create:milling", name = "Grinder", direct = { block = "somemod:grinder$", ask = "Which grinder?",
    size = 10, slot = 1, outs = { 2, 10 }, batch = 8, hint = "Is it powered?" } } }]]
  w:millstone("somemod:grinder_0", kit).type = "somemod:grinder"
  w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  click(w, " Machines ") press(w, "Add a machine") typeIn(w, "grinder") press(w, "Grinder") w:run(1) press(w, "[ Save ]") w:run(2)
  start(w, "dust", "Dust", 4)
  check(finished(w) and w:total("test:dust") == 4 and not books(w), "a machine described in a file is worked like any other", w.ctl)

  -- Setting one up: choose the kind, save.
  w = plant({ bare = true }) w:run(14)
  click(w, " Machines ") press(w, "Add a machine") typeIn(w, "millstone") press(w, "Millstone") w:run(1)
  check(screen(w, "Block") and screen(w, MILL) and screen(w, "[ Save ]"), "the only millstone is found by itself", w.ctl)
  press(w, "[ Save ]") w:run(2)
  press(w, "Add a machine") typeIn(w, "mixer over") press(w, "Mixer over") w:run(1)
  check(screen(w, "Which basin?") and screen(w, "basin_2"), "with two basins it asks which", w.ctl)
  press(w, "create:basin_1") w:run(0.5) press(w, "Heat") press(w, "Burners fed by") w:run(1.5) press(w, HAND) press(w, " Back ") press(w, " Next ") w:run(0.3)
  check(screen(w, "Burner fed by") and screen(w, "Charcoal"), "a burner's deployer can be chosen", w.ctl)
  press(w, "[ Save ]") w:run(2)
  local cfg = json.unserialise(w.ctl.files["csn/state/config"]).workers.machine_2.cfg
  check(cfg.direct and cfg.input == BASIN and cfg.heat == "heated" and cfg.burners[1] == HAND, "and is saved", w.ctl)
  start(w, "alloy", "Alloy", 4)
  check(finished(w) and w:total("test:alloy") == 4 and not books(w), "a machine set up on screen works at once", w.ctl)
  w.blocks["create:crushing_wheel_controller_1"].size = 20
  click(w, " Machines ") press(w, "Add a machine") typeIn(w, "crushing") press(w, "Crushing wheels") w:run(1)
  press(w, "create:depot_1") w:run(0.5) press(w, " Next ") w:run(0.3) press(w, "[ Save ]") w:run(1)
  check(screen(w, "20 slots instead of 32"), "a block that is not laid out as expected is refused", w.ctl)
end) end

-- ------------------------------------------------------------- refinery, engines, power
-- The live recipes of the server: petroleum to gasoline through every kind of tower.
local refine, usable = {}, {}
for _, id in ipairs({ "electrolyzing/basic_desalting", "distilling/basic_flash", "distilling/basic_atmospheric", "distilling/basic_vacuum", "mixing/steam", "mixing/basic_gasoline" }) do usable["petrochem:" .. id] = true end
for _, f in ipairs(full.files) do
  local text = hostRead("packs/warzone/recipes/" .. f[1])
  if text:find("petrochem:distilling", 1, true) or text:find("petrochem:mixing/steam", 1, true) or text:find("petrochem:electrolyzing/", 1, true) or text:find("petrochem:mixing/basic_gasoline", 1, true) then
    for _, r in ipairs(json.unserialiseJSON(text).recipes) do if usable[r.id] then usable[r.id] = nil refine[#refine + 1] = r end end
  end
end
assert(not next(usable), "a refinery recipe is missing from the pack")
local function oilPack(fnc)
  local old = kit
  kit = refine
  local oldBody, oldManifest = body, manifest
  local it, fl = { petrochem = {} }, { petrochem = {} }
  for _, r in ipairs(kit) do for _, o in ipairs(r.o) do local k = o.f or o.i; (o.f and fl or it).petrochem[k:sub(11)] = { 1 } end end
  body = json.serialiseJSON({ groups = {}, recipes = kit })
  manifest = json.serialiseJSON({ format = 1, name = "Test", recipes = #kit, rev = "7", files = { { "a.json", #body } }, items = it, fluids = fl })
  fnc()
  kit, body, manifest = old, oldBody, oldManifest
end
local MODES = { "DISTIL_FLASH", "DISTIL_ATMOSPHERIC", "DISTIL_VACUUM" }
local function refinery(o)
  o = o or {}
  local w = world()
  w:chest("minecraft:barrel_7", "minecraft:barrel", 27, { { "minecraft:charcoal", 64 } })
  w:tank("create:fluid_tank_3", "create:fluid_tank", "petrochem:petroleum", 8000)
  w:tank("create:fluid_tank_4", "create:fluid_tank", "minecraft:water", 5000)
  for i = 5, 20 do w:tank("create:fluid_tank_" .. i, "create:fluid_tank", nil, 0) end
  w.rpm, w.fe = 64, 1000
  w:gauge("Create_Speedometer_0", "Create_Speedometer", { getSpeed = function() return w.rpm end })
  w:gauge("petrochem:electrolyzer_0", "petrochem:electrolyzer", { getEnergy = function() return w.fe end, getEnergyCapacity = function() return 5000 end })
  w:basin("create:basin_1", "create:mixing", kit, { heat = w:burner("create:deployer_1"), off = function() return w.rpm == 0 end })
  w:basin("create:basin_2", "petrochem:electrolyzing", kit, { off = function() return w.fe == 0 end })
  local function here(cfg) return { role = "machine", here = true, cfg = cfg } end
  local workers = {
    machine_1 = here({ m = { "create:mixing" }, direct = true, input = "create:basin_1", fluidIn = "create:basin_1", output = "create:basin_1", fluidOut = "create:basin_1",
      heat = "heated", burners = { "create:deployer_1" }, fuel = "minecraft:charcoal", gauges = { "Create_Speedometer_0" } }),
    machine_2 = here({ m = { "petrochem:electrolyzing" }, direct = true, input = "create:basin_2", fluidIn = "create:basin_2", output = "create:basin_2", fluidOut = "create:basin_2",
      gauges = { "petrochem:electrolyzer_0" } }),
  }
  for t, mode in ipairs(MODES) do
    local outs, hand = {}, "create:deployer_" .. (t + 1)
    for i = 1, 4 do outs[i] = "petrochem:distillation_output_" .. (t * 10 + i) end
    w:tower("petrochem:distillation_controller_" .. t, outs, kit, mode, { heat = t > 1 and w:burner(hand) or nil, pump = true })
    if not o.bare then
      workers["machine_" .. (t + 2)] = here({ m = { "petrochem:distilling" }, direct = true, mode = mode, input = "petrochem:distillation_controller_" .. t, fluidIn = "petrochem:distillation_controller_" .. t,
        fluidOut = outs, burners = t > 1 and { hand } or nil, fuel = t > 1 and "minecraft:charcoal" or nil })
    end
  end
  local c = json.unserialise(w.ctl.files["csn/state/config"])
  c.workers = workers
  w.ctl.files["csn/state/config"] = json.serialise(c)
  w:kill(w.ctl) w:boot(w.ctl)
  return w
end
local function oilBooks(w)
  local n = { ["petrochem:petroleum"] = 8000, ["minecraft:water"] = 5000, ["petrochem:steam"] = -(w.steamed or 0) }
  for _, r in ipairs(refine) do
    local runs = (w.runs or {})[r.id] or 0
    for _, i in ipairs(r["in"]) do n[i.f] = (n[i.f] or 0) - i.n * runs end
    for _, o in ipairs(r.o) do if o.f then n[o.f] = (n[o.f] or 0) + o.n * runs end end
  end
  for k, v in pairs(n) do if w:total(k) ~= v then return k .. ": " .. w:total(k) .. " instead of " .. v end end
  return nil
end

if not ONLY or ONLY == "direct" then oilPack(function()
  local w = refinery() w:run(14)
  start(w, "gasoline", "Gasoline", 800)
  check(w:run(900, function() return jobsLeft(w) == 0 end) and w:total("petrochem:gasoline") >= 800 and not oilBooks(w),
    "petroleum is refined to gasoline through all three towers, steam made on the way: " .. tostring(oilBooks(w)), w.ctl)
  check((w.runs["petrochem:mixing/steam"] or 0) > 0 and w:total("petrochem:diesel") > 0, "steam is made when the flash tower runs short, by-products are stored", w.ctl)

  -- Engines are kept filled, never from what a job has reserved.
  w:engine("petrochem:medium_engine_0", "petrochem:medium_engine", 4)
  w:run(12) click(w, " Machines ") press(w, "Add a machine") typeIn(w, "engine") press(w, "Engine or turbine") w:run(1) press(w, "petrochem:medium_engine_0") w:run(0.5) press(w, " Next ") w:run(0.3)
  check(screen(w, "Diesel"), "the fuel an engine takes is suggested", w.ctl)
  press(w, " Next ") w:run(0.3) press(w, "[ Save ]")
  w:run(60, function() return w.blocks["petrochem:medium_engine_0"].tank.amount > 100 end)
  local d = w.blocks["petrochem:medium_engine_0"].tank
  check(d.name == "petrochem:diesel" and d.amount > 100, "and the engine is filled", w.ctl)

  -- Power failing in the middle.
  w = refinery() w:run(14) w.fe = 0
  start(w, "desalted", "Desalted Oil", 500) w:run(20)
  check(jobsLeft(w) == 1 and w:total("petrochem:petroleum") == 8000 and not next(w.runs or {}) and screen(w, "out of energy"), "without power nothing is loaded, and the job says why", w.ctl)
  w.fe = 1000
  check(finished(w) and w:total("petrochem:desalted_oil") == 500, "work starts when power returns", w.ctl)
  w.rpm = 0 w:run(5) click(w, " Network ")
  check(screen(w, "standing still"), "a stopped shaft is shown", w.ctl)

  -- The same with a stressometer, and with a gauge that stops answering.
  w = refinery()
  local used = 900
  w:gauge("Create_Stressometer_0", "Create_Stressometer", { getStress = function() return used end, getStressCapacity = function() return 512 end })
  local c = json.unserialise(w.ctl.files["csn/state/config"])
  c.workers.machine_2.cfg.gauges = { "Create_Stressometer_0" }
  w.ctl.files["csn/state/config"] = json.serialise(c)
  w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  start(w, "desalted", "Desalted Oil", 500) w:run(20)
  check(not next(w.runs or {}) and screen(w, "overstressed"), "an overstressed shaft gets no work", w.ctl)
  used = 100 w.blocks["Create_Stressometer_0"].here = false w:run(20)
  check(not next(w.runs or {}) and screen(w, "does not answer"), "nor does one whose gauge does not answer", w.ctl)
  w.blocks["Create_Stressometer_0"].here = true
  check(finished(w) and w:total("petrochem:desalted_oil") == 500, "until it is fine again", w.ctl)

  -- Setting up a tower on screen.
  w = refinery({ bare = true }) w:run(14)
  for t = 2, 3 do w.blocks["petrochem:distillation_controller_" .. t].here = false for i = 1, 4 do w.blocks["petrochem:distillation_output_" .. t .. i].here = false end end
  w:run(3)
  click(w, " Machines ") press(w, "Add a machine") typeIn(w, "distillation tower") press(w, "Distillation tower") w:run(1)
  check(screen(w, "* petrochem:distillation_output_14"), "the outputs of the only tower are chosen", w.ctl)
  press(w, " Next ") w:run(0.3) press(w, "Mode set on") w:run(0.3) press(w, " Next ") w:run(0.3) press(w, "[ Save ]") w:run(2)
  start(w, "naphta", "Light Naphta", 200)
  check(w:run(600, function() return jobsLeft(w) == 0 end) and w:total("petrochem:light_naphta") >= 200 and not oilBooks(w), "and it refines at once", w.ctl)
end) end
if not ONLY or ONLY == "oilcrash" then oilPack(function()
  crashes("controller, refinery", "ctl", refinery, function(w) start(w, "heavy_gas", "Heavy Gas Oil", 300) end, function(w)
    w:run(60)
    if w:total("petrochem:heavy_gas_oil") < 300 then return "made too little" end
    return oilBooks(w)
  end, 1)
end) end

if not ONLY or ONLY == "directcrash" then kitPack(function()
  local function verify(item, n, most)
    return function(w)
      w:run(60)
      local got = w:total(item)
      if got < n or got > (most or n) then return "made " .. got end
      return books(w) or idle(w)
    end
  end
  crashes("controller, basin with a burner", "ctl", plant, function(w) start(w, "alloy", "Alloy", 6) end, verify("test:alloy", 6, 10), 1)
  crashes("controller, mill and press on a basin", "ctl", plant, function(w) start(w, "oil", "Oil", 600) end, verify("test:oil", 600, 900), 1)
  crashes("controller, wheels, furnace and press", "ctl", plant, function(w) start(w, "sheet", "Sheet", 6) end, verify("test:sheet", 6, 12), 1)
end) end

-- ------------------------------------------------------------- targets, statistics, fetching
-- Change the controller's settings as if they had been set on screen, and restart it.
local function conf(w, fn)
  local c = json.unserialise(w.ctl.files["csn/state/config"])
  c.stock, c.rules, c.caps = c.stock or {}, c.rules or {}, c.caps or {}
  fn(c)
  w.ctl.files["csn/state/config"] = json.serialise(c)
  w:kill(w.ctl) w:boot(w.ctl)
end
local function inside(w, block, name)
  local n = 0
  for _, s in pairs(w.blocks[block].slots or {}) do if s.name == name then n = n + s.count end end
  return n
end
local function takeFrom(w, name, n)
  for _, b in pairs(w.blocks) do for i, s in pairs(b.slots or {}) do
    if s.name == name and n > 0 then local k = math.min(n, s.count) s.count, n = s.count - k, n - k if s.count == 0 then b.slots[i] = nil end end
  end end
end

if not ONLY or ONLY == "targets" then
  local w = world()
  conf(w, function(c) c.stock["minecraft:chest"] = 4 c.rules["minecraft:chest"] = { max = 7 } end)
  check(w:run(150, function() return w:total("minecraft:chest") == 7 and jobsLeft(w) == 0 end), "a target is filled up to its maximum", w.ctl)
  w:run(40)
  check(w:total("minecraft:chest") == 7, "and no further", w.ctl)
  takeFrom(w, "minecraft:chest", 2) w:run(50)
  check(w:total("minecraft:chest") == 5 and jobsLeft(w) == 0, "above the minimum nothing is made", w.ctl)
  takeFrom(w, "minecraft:chest", 2)
  check(w:run(150, function() return w:total("minecraft:chest") == 7 and jobsLeft(w) == 0 end), "below it, it is filled up again", w.ctl)

  -- Wood for only one of two targets.
  w = world()
  takeFrom(w, "minecraft:oak_log", 72)
  conf(w, function(c)
    c.stock["minecraft:chest"], c.stock["minecraft:stick"] = 1, 16
    c.rules["minecraft:stick"] = { prio = 5 }
  end)
  w:run(120)
  check(w:total("minecraft:stick") >= 16 and w:total("minecraft:chest") == 0, "the more important target gets the last wood", w.ctl)

  -- An important reserve is not eaten by something less important; a person may use it.
  w = world()
  takeFrom(w, "minecraft:oak_log", 74)
  W.put(w, w.blocks["minecraft:chest_1"], "minecraft:oak_planks", nil, 20)
  conf(w, function(c) c.stock["minecraft:chest"], c.stock["minecraft:oak_planks"] = 2, 20 c.rules["minecraft:oak_planks"] = { prio = 3 } end)
  w:run(80)
  check(w:total("minecraft:oak_planks") == 20 and w:total("minecraft:chest") == 0, "a reserve is not used up for a less important target", w.ctl)
  click(w, " Stock ")
  check(screen(w, "missing Oak Log"), "and the reason is shown", w.ctl)
  startJob(w, "chest", "Chest", 1) press(w, " Start ")
  check(w:run(60, function() return w:total("minecraft:chest") == 1 end), "but anyone may ask for it", w.ctl)

  -- Job order.
  w = world() w:run(14)
  w.blocks.turtle_1.here = false
  startJob(w, "chest", "Chest", 6) press(w, " Start ") w:run(1)
  startJob(w, "barrel", "Barrel", 2) press(w, " Start ") w:run(1)
  click(w, " Jobs ") press(w, "Barrel") press(w, " Sooner ") w:run(1)
  w.blocks.turtle_1.here = true
  local first
  w:run(200, function() first = first or w:total("minecraft:barrel") > 0 and "barrel" or w:total("minecraft:chest") >= 6 and "chest" return first end)
  check(first == "barrel", "a job can be moved forward", w.ctl)

  -- Fetching: what is there plus what is missing, all in the output chest.
  w = world()
  W.put(w, w.blocks["minecraft:chest_1"], "minecraft:chest", nil, 2)
  w:run(14)
  click(w, " Items ") typeIn(w, "chest") press(w, "Chest") typeIn(w, "5") press(w, " Fetch ") w:run(1)
  check(w:run(90, function() return jobsLeft(w) == 0 end) and inside(w, "minecraft:chest_3", "minecraft:chest") == 5 and w:total("minecraft:chest") == 5,
    "a fetched item waits in the output chest, using what was in stock", w.ctl)
  click(w, " Jobs ")
  check(screen(w, "ready in the output chest"), "and the screen says so", w.ctl)
  click(w, " Stats ")
  check(screen(w, "MADE") and screen(w, "TAKEN OUT") and screen(w, "WORKING TIME"), "statistics are kept", w.ctl)
  local rows = table.concat(w.ctl.screen.rows, "\n")
  check(rows:find("MADE.-Chest +3") and rows:find("USED.-Oak Planks +24") and rows:find("TAKEN OUT.-Chest +5"), "with the right numbers", w.ctl)
  w:run(320) w:kill(w.ctl) w:boot(w.ctl) w:run(14) click(w, " Stats ") press(w, " Day ") w:run(0.3)
  check(table.concat(w.ctl.screen.rows, "\n"):find("MADE.-Chest +3"), "that survive a restart", w.ctl)

  -- The output chest is full.
  w = world()
  for i = 1, 27 do w.blocks["minecraft:chest_3"].slots[i] = { name = "minecraft:dirt", count = 64 } end
  w:run(14)
  click(w, " Items ") typeIn(w, "chest") press(w, "Chest") typeIn(w, "3") press(w, " Fetch ") w:run(40)
  click(w, " Jobs ")
  check(jobsLeft(w) == 1 and screen(w, "output chest is full"), "a full output chest is reported and the items stay reserved", w.ctl)
  w.blocks["minecraft:chest_3"].slots = {}
  check(w:run(40, function() return jobsLeft(w) == 0 end) and inside(w, "minecraft:chest_3", "minecraft:chest") == 3, "until there is room", w.ctl)

  -- Somebody takes reserved items out of the chest by hand.
  w = world() w:run(14)
  w.blocks.turtle_1.here = false
  startJob(w, "chest", "Chest", 3) press(w, " Start ") w:run(20)
  takeFrom(w, "minecraft:oak_log", 70) w:run(20)
  w.blocks.turtle_1.here = true w:run(60)
  click(w, " Jobs ")
  check(jobsLeft(w) == 1 and screen(w, "Waiting for"), "a job notices that reserved items were taken", w.ctl)
  W.put(w, w.blocks["minecraft:chest_2"], "minecraft:oak_log", nil, 20)
  check(w:run(150, function() return jobsLeft(w) == 0 end) and w:total("minecraft:chest") == 3, "and goes on when there are new ones", w.ctl)

  -- Old settings and jobs of v0.4.0 keep working.
  w = world()
  conf(w, function(c) c.rules, c.caps, c.stock["minecraft:chest"] = nil, nil, 2 end)
  w.ctl.files["csn/state/jobs"] = json.serialise({ epoch = 5, last = 3, stacks = {}, batch = {}, jobs = { { id = 3, key = "minecraft:stick", count = 4, made = 0, res = { ["minecraft:oak_planks"] = 2 }, tasks = {}, state = "run", replan = true, steps = {} } } })
  w:kill(w.ctl) w:boot(w.ctl)
  check(w:run(120, function() return jobsLeft(w) == 0 and w:total("minecraft:chest") == 2 and w:total("minecraft:stick") >= 4 end), "settings and jobs of the previous version carry on", w.ctl)

  oilPack(function()
    -- A by-product at its limit stops automatic work, and only that.
    local w = refinery()
    conf(w, function(c) c.stock["~petrochem:kerosene"] = 300 c.rules["~petrochem:diesel"] = { max = 100 } end)
    w:run(60) click(w, " Refinery ")
    check(jobsLeft(w) == 0 and not next(w.runs or {}) and screen(w, "Would exceed the limit"), "nothing is made that would exceed the limit of a by-product", w.ctl)
    conf(w, function(c) c.rules["~petrochem:diesel"].max = 5000 end)
    check(w:run(600, function() return w:total("petrochem:kerosene") >= 300 end) and not oilBooks(w), "with room below the limit it is made", w.ctl)
    click(w, " Refinery ") w:run(1)
    local fuels = screen(w, "FUELS") and screen(w, "Diesel")
    for _ = 1, 3 do w:queue(w.ctl, "key", 267) w:run(0.3) end
    check(fuels and screen(w, "TOWERS"), "the refinery page shows fuels and towers", w.ctl)

    -- Tank sizes are learned when a tank is full, and then nothing is made that does not fit.
    w = refinery()
    for i = 5, 20 do w.blocks["create:fluid_tank_" .. i] = nil end
    w.blocks["create:fluid_tank_2"] = nil
    for i = #w.order, 1, -1 do if not w.blocks[w.order[i]] then table.remove(w.order, i) end end
    conf(w, function(c) c.stock["~petrochem:desalted_oil"] = 500 for i = 1, 4 do c.caps["create:fluid_tank_" .. i] = 8000 end end)
    w:run(60) click(w, " Refinery ")
    check(not next(w.runs or {}) and screen(w, "No tank room"), "without tank room nothing is started", w.ctl)
    w.blocks["create:fluid_tank_4"].tank.amount = 7600
    w.blocks["create:fluid_tank_4"].cap = 8000
    w:tank("create:fluid_tank_30", "create:fluid_tank", "minecraft:water", 1000)
    conf(w, function(c) c.caps = {} c.stock = {} c.roles["create:fluid_tank_30"] = "deposit" c.roles["create:fluid_tank_3"] = "ignore" end)
    w:run(20)
    local caps = json.unserialise(w.ctl.files["csn/state/config"]).caps
    check(caps["create:fluid_tank_4"] == 8000, "a tank's size is learned when it is full", w.ctl)

    -- No power: nothing automatic is started.
    w = refinery()
    conf(w, function(c) c.stock["~petrochem:desalted_oil"] = 500 end)
    w.fe = 0 w:run(60) click(w, " Stock ")
    check(jobsLeft(w) == 0 and screen(w, "No power"), "a target waits while there is no power", w.ctl)
    w.fe = 1000
    check(w:run(120, function() return w:total("petrochem:desalted_oil") >= 500 end), "and is made when there is", w.ctl)
  end)
end
if not ONLY or ONLY == "fetchcrash" then
  crashes("controller, fetch", "ctl", function()
    local w = world()
    W.put(w, w.blocks["minecraft:chest_1"], "minecraft:chest", nil, 2)
    return w
  end, function(w) click(w, " Items ") typeIn(w, "chest") press(w, "Chest") typeIn(w, "5") press(w, " Fetch ") end, function(w)
    if not w.ctl.files["csn/state/jobs"] then return end
    local wood = w:total("minecraft:oak_log") * 4 + w:total("minecraft:oak_planks") + w:total("minecraft:chest") * 8
    if wood ~= 296 + 16 then return "wood " .. wood end
    local out = inside(w, "minecraft:chest_3", "minecraft:chest")
    -- Killed before the job was written down: nothing was asked for.
    if out ~= 5 and not (out == 0 and w:total("minecraft:chest") == 2) then return out .. " in the output chest" end
  end, 1)
end

-- ------------------------------------------------------------- pocket computers
local function airWorld()
  local w = world()
  w.ctl.radio = "too"
  w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  return w
end
local function on(w, c, fn) local old = w.ctl w.ctl = c local ok, err = pcall(fn) w.ctl = old if not ok then error(err, 0) end end
local function sees(c, text) return W.show(c):find(text, 1, true) ~= nil end
local function codeOnScreen(w)
  for _, row in ipairs(w.ctl.screen.rows) do local t = row:match("^(%w%w%w%w%w %w%w%w%w%w %w%w%w%w%w %w%w%w%w%w)") if t then return t end end
end
local function newCode(w, may) click(w, " Security ") press(w, "> Devices") w:run(0.3) press(w, "Pair a pocket") w:run(0.3) press(w, may) w:run(0.5) return assert(codeOnScreen(w), W.show(w.ctl)) end
local function pocket(w, code, name)
  local p = w:computer(name or "pocket_1", "csn-pocket.lua", nil, nil, "only")
  w:run(1)
  for ch in code:gsub(" ", ""):lower():gmatch(".") do w:queue(p, "char", ch) end
  w:run(0.5) w:queue(p, "key", 257) w:run(8)
  login(w, p) w:run(1)
  return p
end
local function pocketState(w) for id, d in pairs(json.unserialise(w.ctl.files["csn/state/devices"]).devices) do if d.kind == "pocket" then return d, id end end end
local function linked(p) return not sees(p, "Connection lost") and not sees(p, "Authenticat") and not sees(p, "Waiting for") and not sees(p, "Join CSN") end
local function tab(w, p, name) on(w, p, function() click(w, " Menu ") w:run(0.6) click(w, " " .. name .. " ") w:run(0.6) end) end

if not ONLY or ONLY == "pocket" then
  local w = airWorld()
  local code = newCode(w, "send, fetch")
  local p = pocket(w, code)
  check(sees(p, "Oak Log") and sees(p, "Menu"), "a pocket computer is paired and shows the storage", p)
  local d = pocketState(w)
  check(not d.code and not d.next and #d.key == 64 and not w.ctl.files["csn/state/devices"]:find(code:gsub(" ", ""), 1, true), "the typed code is replaced by a secret of its own")
  local open = true
  for _, h in ipairs(w.heard) do local t = json.serialise(h.msg) if t:find("Oak", 1, true) or t:find("Menu", 1, true) or t:find(SECRET, 1, true) or t:find(d.key, 1, true) then open = false end end
  check(open and #w.heard > 5, "nothing readable goes over the air")

  -- A whole order from far away.
  tab(w, p, "Items")
  for ch in ("chest"):gmatch(".") do w:queue(p, "char", ch) end w:run(1)
  on(w, p, function() press(w, "Chest") w:run(0.6) typeIn(w, "3") w:run(0.6) press(w, " Fetch ") w:run(1.5) end)
  check(sees(p, "#1 Chest"), "a job is started and followed from the pocket computer", p)
  check(w:run(90, function() return jobsLeft(w) == 0 end) and inside(w, "minecraft:chest_3", "minecraft:chest") == 3, "and waits in the output chest", w.ctl)
  w:run(3)
  check(sees(p, "3 Chest ready"), "the pocket computer says when it is ready", p)

  -- What it may not do.
  tab(w, p, "Security")
  on(w, p, function() press(w, "> Devices") end) w:run(1)
  check(not codeOnScreen({ ctl = p }) and sees(p, "Not allowed"), "pairing is impossible over radio", p)
  tab(w, p, "Storage")
  on(w, p, function() press(w, "chest_1") w:run(0.6) press(w, " ignore ") end) w:run(1)
  check(not (json.unserialise(w.ctl.files["csn/state/config"]).roles or {})["minecraft:chest_1"], "settings are refused to a device that may only use things", p)
  on(w, p, function() click(w, " Menu ") w:run(0.6) click(w, " STOP ") end) w:run(1)
  check(not json.unserialise(w.ctl.files["csn/state/config"]).stopped, "so is the emergency stop", p)

  -- Out of reach, and back; the controller restarts.
  w.jam = function() return true end w:run(20)
  check(sees(p, "Connection lost"), "losing contact is shown", p)
  w.jam = nil w:run(12)
  check(linked(p), "and contact comes back by itself", p)
  w:kill(w.ctl) w:run(15) w:boot(w.ctl) w:run(20)
  check(linked(p) and sees(p, "log in"), "also after the controller restarts", p)
  w:kill(p) w:run(5) startJob(w, "stick", "Stick", 4) press(w, " Start ") w:run(30) w:boot(p) w:run(12)
  check(sees(p, "4 Stick ready"), "what was missed is told on connecting", p)

  -- An attacker who recorded everything and can send anything.
  local ch = d.channel
  local before = w.ctl.files["csn/state/config"]
  local function state() return table.concat({ w.ctl.files["csn/state/jobs"]:gsub("last=%d+", ""), json.serialise(w.blocks["minecraft:chest_3"].slots) }) end
  local s = state()
  local tape = {}
  for i, h in ipairs(w.heard) do tape[i] = h end
  for i, h in ipairs(tape) do w:radio(h.ch, h.msg) if i % 10 == 0 then w:run(1.2) end end
  w:run(10)
  check(state() == s and jobsLeft(w) == 0 and linked(p), "replaying every recorded message does nothing", w.ctl)
  for i = 1, 40 do
    local m = tape[#tape - i].msg
    w:radio(ch, { t = m.t, s = (m.s or 0) + 1000, b = m.b, m = m.m, n = m.n, e = (m.e or 0) + 1e6 }) w:run(0.3)
  end
  for _, m in ipairs({ "x", 5, {}, { t = "h1" }, { t = "h1", n = ("a"):rep(16), e = 9e15, m = ("b"):rep(32) }, { t = "h1", n = {}, e = {}, m = {} },
    { t = "h1", n = ("a"):rep(16), e = 9e12 + 0.5, m = "x" }, { t = "h1", n = ("a"):rep(16), e = 1 / 0, m = "x" }, { t = "h1", n = ("a"):rep(16), e = 0 / 0, m = "x" }, { t = "d", s = 1 / 0, b = "", m = "" }, { t = "d", s = 9e15, b = ("x"):rep(100), m = "y" }, { t = "d", s = 0 / 0, b = "", m = "" }, { t = "d", b = ("x"):rep(100000), s = 1, m = "z" } }) do w:radio(ch, m) end
  w:run(5)
  check(state() == s and w.ctl.on and not screen(w, "messages:") and linked(p), "changed and senseless messages do nothing", w.ctl)
  w:radio(4717, { csn = 1, from = "turtle_1", to = "controller", t = "hello", role = "machine", kind = "machine", cfg = { m = { "create:mixing" }, input = "minecraft:chest_1" } }) w:run(2)
  check(not w.ctl.air.channels[4717] and w:total("minecraft:chest") == 3, "nobody can pretend over radio to be a machine on the cable")

  -- Flooding: the channel is closed, the storage goes on working, contact returns.
  for _ = 1, 40 do for _ = 1, 12 do w:radio(ch, { t = "d", s = 9e15, b = "x", m = "y" }) end w:run(0.1) end
  check(not w.ctl.air.channels[ch], "a flooded channel is closed", w.ctl)
  startJob(w, "stick", "Stick", 4) press(w, " Start ")
  check(w:run(30, function() return jobsLeft(w) == 0 end), "while the controller goes on working", w.ctl)
  w:run(50)
  check(w.ctl.air.channels[ch] and linked(p), "and opened again later", p)

  -- Somebody saw the code on the screen and tries it afterwards.
  local thief = pocket(w, code, "pocket_9") w:run(10)
  check(not sees(thief, "Oak Log") and linked(p), "a used code is worthless", thief)
  w:kill(thief)

  -- Removal.
  local d2, id2 = pocketState(w)
  click(w, " Security ") press(w, "> Devices") w:run(0.3) press(w, d2.name) w:run(0.3) press(w, " Lock ") w:run(4)
  check(pocketState(w).locked and sees(p, "Locked"), "a device can be locked", p)
  w:run(20)
  check(not w.ctl.air.channels[ch], "and is then not listened to at all")
  press(w, " Unlock ") w:run(20)
  check(linked(p) and sees(p, "log in"), "unlocked it comes back, and asks who is there", p)
  press(w, " Remove ") w:run(2)
  check(not pocketState(w) and sees(p, "Join CSN") and not p.files["csn/state/link"], "a removed device forgets its secret", p)

  -- One that may only look.
  w = airWorld()
  p = pocket(w, newCode(w, "only look"))
  on(w, p, function() press(w, "Oak Log") w:run(0.6) press(w, " Send ") end) w:run(3)
  check(sees(p, "Not allowed") and not next(w.blocks["minecraft:chest_3"].slots), "a device that may only look cannot take anything", p)

  -- A code nobody used runs out.
  w = airWorld()
  code = newCode(w, "all that")
  w:run(620)
  check(not pocketState(w), "an unused code runs out", w.ctl)

  -- Lost messages while pairing and working. (A lost key is typed again by hand; not tried here.)
  for try = 3, 5 do
    w = airWorld()
    local n = 0
    local function bad() n = n + 1 return n % try == 0 end
    w.jam = bad
    code = newCode(w, "all that")
    p = w:computer("pocket_1", "csn-pocket.lua", nil, nil, "only") w:run(1)
    for ch in code:gsub(" ", ""):gmatch(".") do w:queue(p, "char", ch) end w:run(0.5) w:queue(p, "key", 257) w:run(60)
    w.jam = nil w:run(12) login(w, p) w:run(2)
    w.jam = bad
    W.put(w, w.blocks["minecraft:chest_1"], "minecraft:bread", nil, 5) w:run(60)
    check(sees(p, "Oak Log") and sees(p, "Bread") and not pocketState(w).code, "pairing and showing work although every " .. try .. ". message is lost", p)
  end
end
if not ONLY or ONLY == "pocketcrash" then
  -- Power fails at every moment of pairing, on either side.
  for _, victim in ipairs({ "ctl", "p" }) do
    local at, runs = 0, 0
    while true do
      at = at + 1
      local w = airWorld()
      local code = newCode(w, "all that")
      local p = w:computer("pocket_1", "csn-pocket.lua", nil, nil, "only")
      w.p = p
      w:run(1)
      for ch in code:gsub(" ", ""):gmatch(".") do w:queue(p, "char", ch) end
      w:run(0.5)
      w.victim, w.ops, w.killAt = w[victim], 0, at
      w:queue(p, "key", 257) w:run(40)
      if not w.killed then break end
      runs = runs + 1
      w.victim = nil
      -- Killed before the code was saved: it asks for it again.
      if sees(p, "Join CSN") then for ch in code:gsub(" ", ""):gmatch(".") do w:queue(p, "char", ch) end w:queue(p, "key", 257) end
      w:run(40) login(w, p) w:run(2)
      if not sees(p, "Oak Log") or pocketState(w).code or pocketState(w).next then error("pairing, " .. victim .. " crash #" .. at .. " (" .. w.killed .. "):\n" .. W.show(p), 0) end
      if runs > 40 then break end
    end
    check(runs > 3, "pairing survived a crash of the " .. (victim == "p" and "pocket computer" or "controller") .. " at each of " .. runs .. " points")
  end
end

-- ------------------------------------------------------------- engines, boilers, finding machines
local function here(cfg) return { role = "machine", here = true, cfg = cfg } end
local function setup(w, fn)
  local c = json.unserialise(w.ctl.files["csn/state/config"])
  fn(c)
  w.ctl.files["csn/state/config"] = json.serialise(c)
  w:kill(w.ctl) w:boot(w.ctl)
  return w
end
local E1, E2 = "petrochem:medium_engine_1", "petrochem:medium_engine_2"
-- An electrolyzer that needs a turning shaft, and something that turns it.
local function powered(o)
  local w = refinery()
  local gauge = "Create_Speedometer_9"
  w.need = o.need or 1
  w.sources = {}
  function w.power() local n = 0 for _, f in ipairs(w.sources) do if f() then n = n + 1 end end return n end
  w:basin("create:basin_9", "petrochem:electrolyzing", kit, { off = function() return w.power() < w.need end })
  if o.stress then
    gauge = "Create_Stressometer_9"
    w:gauge(gauge, "Create_Stressometer", { getStress = function() return w.power() > 0 and 300 or 0 end, getStressCapacity = function() return w.power() * 256 end })
  else w:gauge(gauge, "Create_Speedometer", { getSpeed = function() return w.power() > 0 and 64 or 0 end }) end
  local add = {}
  for i = 1, o.engines or 1 do
    local n = i == 1 and E1 or E2
    local b, signal = w:engine(n, "petrochem:medium_engine", 4), o.relay ~= false and w:relay("redstone_relay_" .. i) or function() return false end
    w["signal" .. i] = signal
    w.sources[i] = function() return b.tank.amount > 0 and not signal() end
    add["engine_" .. i] = here({ m = {}, supply = true, input = n, feed = "~petrochem:petroleum", keep = 1000, gauges = { gauge }, demand = true, relay = o.relay ~= false and "redstone_relay_" .. i or nil })
  end
  if o.boiler then
    w.level = w:boiler("create:fluid_tank_99")
    w.sources = { function() return w.level() >= 6 end }
    add = { boiler = here({ m = {}, supply = true, boiler = true, input = "create:fluid_tank_99", feed = "~minecraft:water", level = 6, gauges = { gauge }, demand = true }) }
    w:tank("create:fluid_tank_98", "create:fluid_tank", "minecraft:water", 100000)
  end
  return setup(w, function(c)
    for n, x in pairs(add) do c.workers[n] = x end
    c.workers.machine_2 = here({ m = { "petrochem:electrolyzing" }, direct = true, input = "create:basin_9", fluidIn = "create:basin_9", output = "create:basin_9", fluidOut = "create:basin_9", gauges = { gauge } })
  end)
end
local function desalt(w, n) start(w, "desalted", "Desalted Oil", n or 500) end

if not ONLY or ONLY == "power" then oilPack(function()
  local w = powered({}) w:run(30)
  check(w.signal1() and w.blocks[E1].tank.amount >= 900 and w.power() == 0, "an engine nobody needs is filled but switched off", w.ctl)
  click(w, " Network ")
  check(not screen(w, "standing still") and screen(w, "engines off"), "which is not shown as a fault", w.ctl)
  desalt(w)
  check(w:run(20, function() return w.power() == 1 end), "work starts the engine", w.ctl)
  check(finished(w) and w:total("petrochem:desalted_oil") == 500, "and is done", w.ctl)
  w:run(30) check(w.power() == 1, "it runs on for a while")
  w:run(50) check(w.power() == 0 and w.signal1(), "then it is switched off again", w.ctl)

  local n = w.switched w:run(20) check(w.switched - n <= 12, "a relay is not told the same all the time (" .. w.switched - n .. ")")

  -- The emergency stop.
  desalt(w, 1000) w:run(12) check(w.power() == 1, "the engine runs")
  click(w, " STOP ") w:run(4)
  check(w.power() == 0, "the emergency stop also stops the engine", w.ctl)
  click(w, "RESUME") w:run(12)
  check(w.power() == 1 and finished(w), "and resuming starts it", w.ctl)

  -- The controller restarts in the middle, and the relay comes back without its signal.
  w = powered({}) w:run(20) desalt(w, 1500) w:run(12) w:kill(w.ctl) w:run(5) w:boot(w.ctl)
  check(finished(w) and w:total("petrochem:desalted_oil") == 1500, "a restart in the middle is survived", w.ctl)
  w:run(90) for _, s in ipairs({ "top", "bottom", "left", "right", "front", "back" }) do w.blocks.redstone_relay_1.api.setOutput(s, false) end w:run(14)
  check(w.signal1(), "a relay that forgot its signal is given it again")
  w.blocks.redstone_relay_1.here = false w:run(14)
  check(screen(w, "redstone_relay_1 does not"), "a missing relay is reported", w.ctl)

  -- An engine that never comes.
  w = powered({}) w:run(20) w.sources = { function() return false end } desalt(w) w:run(20)
  check(screen(w, "starting"), "waiting for an engine is said", w.ctl)
  w:run(40) check(screen(w, "standing still") and not next(w.runs or {}), "an engine that does not start is a fault, and nothing was loaded", w.ctl)

  -- More engines when one is not enough.
  w = powered({ engines = 2, stress = true, need = 2 }) w:run(20) check(w.power() == 0, "two engines wait")
  desalt(w)
  check(finished(w) and w.power() == 2, "a second engine joins when the first is overstressed", w.ctl)
  w = powered({ engines = 2 }) w:run(20) desalt(w, 1500) w:run(25)
  check(w.power() == 1 and finished(w), "but not when one is enough", w.ctl)

  -- Without a relay only the fuel can be withheld.
  w = powered({ relay = false }) w:run(30)
  check(w.blocks[E1].tank.amount == 0, "an engine without a switch gets no fuel while it is not needed", w.ctl)
  desalt(w) check(finished(w) and w:total("petrochem:desalted_oil") == 500, "and is fuelled for work", w.ctl)

  -- Steam.
  w = powered({ boiler = true }) w:run(30)
  check(w.power() == 0 and w:total("minecraft:water") == 105000, "a boiler nobody needs gets no water", w.ctl)
  desalt(w, 1500) check(w:run(30, function() return w.level() >= 6 end), "work gives it water", w.ctl)
  local low = 99
  for _ = 1, 40 do w:run(0.25) low = math.min(low, w.level()) end
  check(low == 6, "without a gap, at exactly the level asked for (" .. low .. ")", w.ctl)
  check(finished(w), "the work is done on steam", w.ctl)
  w:run(80) check(w.level() == 0, "and the water is stopped afterwards", w.ctl)
  w.blocks["create:fluid_tank_98"].tank.amount = 0 w.blocks["create:fluid_tank_4"].tank.amount = 100 w:run(8)
  w.lastRuns = json.serialise(w.runs) desalt(w) w:run(20)
  check(screen(w, "Out of Water"), "no water is reported", w.ctl)

  -- A battery is charged when it runs low, up to nearly full.
  w = powered({}) local fe = 400
  w:gauge("energy_9", "energy_9", { getEnergy = function() return fe end, getEnergyCapacity = function() return 1000 end })
  setup(w, function(c) c.workers.engine_1.cfg.gauges = { "energy_9" } c.workers.machine_2.cfg.gauges = { "energy_9" } end)
  w:run(25) check(w.power() == 0, "a battery that is not low is left alone", w.ctl)
  fe = 200 w:run(6) check(w.power() == 1, "a low battery starts the engine", w.ctl)
  fe = 600 w:run(6) check(w.power() == 1, "which goes on until it is nearly full")
  fe = 950 w:run(6) check(w.power() == 0, "and then stops", w.ctl)

  -- Setting one up on screen.
  w = powered({}) setup(w, function(c) c.workers.engine_1 = nil end) w:run(14)
  click(w, " Machines ") press(w, "Find machines") w:run(3)
  check(screen(w, E1) and screen(w, "Keep filled with") and screen(w, "ALSO ON THE CABLE"), "a free engine is found", w.ctl)
  press(w, E1) w:run(3) click(w, " Back ") press(w, "supplied with") w:run(0.3) press(w, " Edit ") w:run(0.5) press(w, " Back ") w:run(0.5)
  press(w, "Runs") press(w, "Its power shown") w:run(0.5) press(w, "Create_Speedometer_9") press(w, " Back ") w:run(0.3)
  press(w, "Switched by") w:run(0.5) press(w, "redstone_relay_1") press(w, " Back ") w:run(0.3) press(w, " Next ") w:run(0.3) press(w, "[ Save ]") w:run(20)
  check(w.signal1() and w.power() == 0, "and set up with its relay and gauge on screen", w.ctl)
  press(w, "supplied with") w:run(0.3) press(w, " Remove ") w:run(3)
  check(not w.signal1(), "a removed engine is let go", w.ctl)
end) end

if not ONLY or ONLY == "find" then
  local w = world()
  w:chest("create:millstone_1", "create:millstone", 10, {})
  w:chest("create:millstone_2", "create:millstone", 11, {})
  w:chest("minecraft:blast_furnace_1", "minecraft:blast_furnace", 3, {})
  w:chest("create:crushing_wheel_controller_1", "create:crushing_wheel_controller", 32, {})
  w:chest("create:depot_1", "create:depot", 9, {})
  local b = w:chest("create:basin_5", "create:basin", 18, {}) b.tanks = { { amount = 0, cap = 1000 }, { amount = 0, cap = 1000 }, { amount = 0, cap = 1000 }, { amount = 0, cap = 1000 } }
  w:run(14)
  local before = json.serialise(w.blocks["create:millstone_1"].slots)
  click(w, " Machines ") press(w, "Find machines") w:run(3)
  check(screen(w, "create:millstone_1") and not screen(w, "create:millstone_2") and screen(w, "Mixer over a basin") and screen(w, "Press over a basin"), "machines are found; one with unknown slots is not offered; what hangs over a basin is asked", w.ctl)
  press(w, "Add all") w:run(4)
  local c = json.unserialise(w.ctl.files["csn/state/config"])
  local kinds = {}
  for _, x in pairs(c.workers) do if x.cfg then kinds[x.cfg.m[1]] = x.cfg end end
  check(kinds["create:milling"] and kinds["smelting"] and kinds["blasting"] and kinds["create:crushing"] and kinds["create:crushing"].output == "create:depot_1" and not kinds["create:mixing"], "the certain ones are added with one tap", w.ctl)
  press(w, "Mixer over a basin") w:run(4)
  c = json.unserialise(w.ctl.files["csn/state/config"])
  local n = 0 for _ in pairs(c.workers) do n = n + 1 end
  check(n == 6 and not screen(w, "create:basin_5") and before == json.serialise(w.blocks["create:millstone_1"].slots), "the basin after one answer, and nothing was moved", w.ctl)
end
-- Hostile computers and people. In a file of its own, with the same simulated world.
if not ONLY or ONLY:find("^security") then
  assert(load(hostRead("tests/test_security.lua"), "@test_security", "t", _ENV))({ W = W, world = world, check = check, click = click, press = press, typeIn = typeIn, screen = screen,
    login = login, enroll = enroll, account = account, json = json, crypt = crypt, inside = inside, jobsLeft = jobsLeft, startJob = startJob, only = ONLY, SECRET = SECRET, BOSS = BOSS, http = http,
    airWorld = airWorld, newCode = newCode, sees = sees, on = on, mixer = mixer,
    plant = plant, kitPack = kitPack, crashes = crashes, start = start, books = books, idle = idle, finished = finished, BASIN = BASIN })
end

-- The core: storage, planning, crafting, the terminal and setting up. And how fast it is.
if not ONLY or ONLY:find("^core") then
  assert(load(hostRead("tests/test_core.lua"), "@test_core", "t", _ENV))({ W = W, world = world, check = check, click = click, press = press, typeIn = typeIn, screen = screen, login = login,
    enroll = enroll, account = account, json = json, jobsLeft = jobsLeft, startJob = startJob, start = start, only = ONLY, SECRET = SECRET, BOSS = BOSS, crashes = crashes, crafts = crafts, swap = swap, http = http, crypt = crypt })
end

hostPrint(passed .. " checks passed")
