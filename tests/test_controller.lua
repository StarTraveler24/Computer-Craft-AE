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
  w.ctl.files["csn/state/config"] = json.serialise(e)
  w:kill(w.ctl) w:boot(w.ctl)
  for i = 1, o.turtles or 1 do w["t" .. i] = w:computer("turtle_" .. i, "csn-turtle.lua", nil, "turtle") end
  return w
end
local function click(w, text, nth)
  local c = w.ctl
  for y, row in ipairs(c.screen.rows) do
    local x = row:find(text, 1, true)
    if x then w:queue(c, "mouse_click", 1, x, y) w:run(0.2) return end
  end
  error("no button '" .. text .. "' on screen:\n" .. W.show(c), 0)
end
local function typeIn(w, s) for ch in s:gmatch(".") do w:queue(w.ctl, "char", ch) end w:run(0.2) end
local function screen(w, text) return W.show(w.ctl):find(text, 1, true) ~= nil end
local function jobsLeft(w)
  local s = w.ctl.files["csn/state/jobs"] or w.ctl.files["csn/state/jobs.new"]
  local t = s and json.unserialise(s)
  return t and #t.jobs or 0
end
-- The tab and the button are both called Craft; press the lower one.
local function press(w, text)
  local c, at = w.ctl, nil
  for y, row in ipairs(c.screen.rows) do if y > 2 and row:find(text, 1, true) then at = { row:find(text, 1, true), y } end end
  if not at then error("no button '" .. text .. "':\n" .. W.show(c), 0) end
  for y, row in ipairs(c.screen.rows) do if y > 2 and row:find(text, 1, true) then w:queue(c, "mouse_click", 1, (row:find(text, 1, true)), y) w:run(0.3) return end end
end
local function startJob(w, query, label, n)
  click(w, " Craft ") for _ = 1, 20 do w:queue(w.ctl, "key", 259) end typeIn(w, query) press(w, label) typeIn(w, tostring(n)) press(w, " Craft ")
  if not w:run(20, function() return screen(w, "Uses:") or screen(w, "Missing") or screen(w, "No worker") end) then error("no plan:\n" .. W.show(w.ctl), 0) end
end

if ONLY ~= "crash" and ONLY ~= "four" then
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
  startJob(w, "iron pick", "Iron Pickaxe", 12) press(w, " Start ")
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
  click(w, " Craft ")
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
  w.lose = function(m) if m.t == "hello" then return false end n = n + 1 return n % 3 == 0 end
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
  w:kill(w.mc) w:boot(w.mc)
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

if ONLY ~= "crash" and ONLY ~= "four" then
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
  w:kill(c) w:boot(c)
  return c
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
local function gadgetPack(fnc)
  local oldBody, oldManifest = body, manifest
  body = json.serialiseJSON({ groups = {}, recipes = { many } })
  manifest = json.serialiseJSON({ format = 1, name = "Test", recipes = 1, rev = "9", files = { { "a.json", #body } }, items = { test = { gadget = { 1 } } }, fluids = {} })
  fnc()
  body, manifest = oldBody, oldManifest
end

if ONLY ~= "crash" and ONLY ~= "four" then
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
  local mc = w:computer("computer_405", "csn-machine.lua")
  w:run(6)
  check(W.show(mc):find("What is this machine?", 1, true) and screen(w, "not set up yet"), "a new machine computer reports in and shows the set-up screen", mc)
  press(w, "computer_405") press(w, " Edit ") typeIn(w, "mixer") press(w, "Mixer") w:run(0.5)
  check(screen(w, "Where do ITEMS go in?"), "chests are asked for", w.ctl)
  press(w, "minecraft:chest_1") press(w, " Next ") press(w, "minecraft:chest_2") press(w, " Next ") press(w, " Next ") w:run(0.3)
  press(w, "Redstone side") w:run(0.2) press(w, "Heat") w:run(0.2) press(w, " Next ") w:run(0.3) press(w, "[ Save ]") w:run(8)
  local got = json.unserialise(mc.files["csn/state/machine"] or "{}")
  check(got.m and got.m[1] == "create:mixing" and got.input == "minecraft:chest_1" and got.output == "minecraft:chest_2" and got.side == "left" and got.heat == "heated",
    "the controller sends the settings to that computer", w.ctl)
  check(screen(w, "computer_405  mixing") and screen(w, "idle"), "which restarts with them", w.ctl)
  press(w, "Add a machine") typeIn(w, "press on") press(w, "Press on a basin") w:run(1)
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

if ONLY ~= "crash" and ONLY ~= "four" then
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
  w:kill(tower) w:boot(tower) w:run(5)
  startJob(w, "heavy_gas", "Heavy Gas Oil", 900) press(w, " Start ")
  check(w:run(200, function() return jobsLeft(w) == 0 end) and w:total("petrochem:heavy_gas_oil") == 900 and w:total("petrochem:fuel_oil") == 900
    and w:total("petrochem:oil_residue") == 1600 and w.blocks[outs[3]].tank.amount == 0, "the right mode refines oil and stores every product", w.ctl)

  -- Two machines given the same chest.
  machine(w, "computer_11", { m = { "create:milling" }, input = outs[1], output = "minecraft:chest_1" })
  w:run(10)
  click(w, " Network ")
  check(screen(w, "already used by"), "two machines sharing a block are reported", w.ctl)
end

if ONLY ~= "crash" and ONLY ~= "four" then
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
  click(w, " Craft ") typeIn(w, "chest") press(w, "Chest") typeIn(w, "4") press(w, " Keep ")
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
  click(w, " Craft ") typeIn(w, "brass") press(w, "Brass Ingot") press(w, " Recipe ") w:run(2) w:queue(w.ctl, "key", 267) w:run(0.2)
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
  local tc = w:computer("computer_20", "csn-terminal.lua")
  local n = 0
  w.lose = function(m) if m.t ~= "frame" then return false end n = n + 1 return n % 4 == 0 end
  w:run(20)
  check(W.show(tc):find("Oak Log", 1, true), "a terminal computer shows the storage", tc)
  for ch in ("lava"):gmatch(".") do w:queue(tc, "char", ch) end
  w:run(12)
  check(W.show(tc):find("Lava", 1, true) and not W.show(tc):find("Oak Log", 1, true) and screen(w, "Oak Log"), "has its own search, and repairs lost messages", tc)
  w:kill(w.ctl) w:run(40)
  check(W.show(tc):find("does not answer", 1, true), "and says when the controller is gone", tc)
  w:boot(w.ctl) w:run(20)
  check(W.show(tc):find("Items", 1, true), "then comes back", tc)

  for _, tab in ipairs({ "Items", "Craft", "Jobs", "Machines", "Storage", "Network", "Setup" }) do click(w, " " .. tab .. " ") w:run(0.3) if tab == "Network" or tab == "Setup" then hostPrint(W.show(w.ctl)) end end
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

if ONLY ~= "crash" and ONLY ~= "four" then
  -- Setting up a wall of crafters on the machine computer itself.
  local w = world()
  for i = 1, 4 do w:chest("create:mechanical_crafter_" .. i, "create:mechanical_crafter", 1, {}) end
  local m = w:computer("computer_32", "csn-machine.lua")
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

if ONLY ~= "crash" and ONLY ~= "four" then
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
  touch("Find:")
  touch("l _") touch("a s d") touch("v b n")
  check(on("Lava") and not on("Oak Log"), "a monitor has its own touch keyboard")
  touch("ok") touch("[x]") touch("Oak Log") touch(" +64") touch(" Send ") w:run(3)
  check(on("Sent 64"), "and can send items")
end

if ONLY == "crash" or ONLY == "four" or not ONLY then
  gadgetPack(function()
    crashes("controller, four stations", "ctl", gadgetWorld, function(w) start(w, "gadget", "Gadget", 1) end, function(w)
      if w:total("test:gadget") ~= 1 or w.tries ~= 1 then return "made " .. w:total("test:gadget") .. " in " .. w.tries .. " tries" end
      if w:total("test:screw") ~= 17 or w:total("test:glue") ~= 4250 then return "used too much" end
      for i = 1, 4 do if next(w.blocks["create:depot_" .. i].slots) then return "left on a depot" end end
    end, 1)
  end)
end
if ONLY ~= "basic" and ONLY ~= "four" then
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
if ONLY ~= "basic" and ONLY ~= "four" then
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
hostPrint(passed .. " checks passed")
