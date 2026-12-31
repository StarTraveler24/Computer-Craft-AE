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
local cut, taken, groups, items, crafts = {}, {}, {}, {}, {}
for _, id in ipairs({ "minecraft:chest", "minecraft:stick", "minecraft:oak_planks", "minecraft:barrel", "minecraft:hopper",
  "create:brass_ingot", "minecraft:oak_slab", "minecraft:iron_pickaxe" }) do
  local ns, path = id:match("(.-):(.+)")
  for _, n in ipairs(full.items[ns][path]) do
    local s = json.unserialiseJSON(hostRead("packs/warzone/recipes/" .. full.files[math.abs(n)][1]))
    for _, r in ipairs(s.recipes) do
      if r.o[1].i == id and (r.m == "crafting" or r.m == "create:mixing") and not taken[r.id] then
        taken[r.id], cut[#cut + 1] = true, r
        for k, g in pairs(s.groups) do groups[k] = g end
        items[ns] = items[ns] or {}
        items[ns][path] = { 1 }
      end
    end
  end
end
local body = json.serialiseJSON({ groups = groups, recipes = cut })
for _, r in ipairs(cut) do r.groups = groups if r.m == "crafting" then crafts[#crafts + 1] = r end end
local manifest = json.serialiseJSON({ format = 1, name = "Test", recipes = #cut, rev = "1", files = { { "a.json", #body } }, items = items, fluids = json.empty_json_object or {} })
local internet = true
local function http(o)
  if not internet then return nil, "Could not connect" end
  local s = o.url:find("pack.json", 1, true) and manifest or o.url:find("a.json", 1, true) and body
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

if ONLY ~= "crash" then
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

if ONLY ~= "crash" then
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

if ONLY ~= "crash" then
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

if ONLY ~= "basic" then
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
  crashes("controller, machine job", "ctl", function() local w = world() mixer(w) return w end,
    function(w) startJob(w, "brass", "Brass Ingot", 12) press(w, " Start ") end,
    function(w)
      if metal(w) ~= 40 then return "metal lost: " .. metal(w) end
      if w:total("create:brass_ingot") < 12 then return "only " .. w:total("create:brass_ingot") .. " brass" end
      if w:total("create:brass_ingot") > 20 then return "far too much brass" end
      if next(w.blocks["minecraft:chest_5"].slots) or next(w.blocks["minecraft:chest_6"].slots) then return "items left in machine" end
    end, 1)
end
if ONLY ~= "basic" then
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
