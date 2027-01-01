-- What CSN is for: storage that is right, crafting that finishes, a terminal that is quick to use,
-- and an installation that needs nothing but chests and one turtle. All in the simulated world.
local T = ...
local W, check, json, only = T.W, T.check, T.json, T.only
local world, click, press, typeIn, screen, jobsLeft, start, startJob = T.world, T.click, T.press, T.typeIn, T.screen, T.jobsLeft, T.start, T.startJob
local function part(name) return only == nil or only == "core" or only == "core-" .. name end
local function settings(w, fn) local c = json.unserialise(w.ctl.files["csn/state/config"]) fn(c) w.ctl.files["csn/state/config"] = json.serialise(c) w:kill(w.ctl) w:boot(w.ctl) end
local function inside(b, name) local n = 0 for _, s in pairs(b.slots) do if s.name == name then n = n + s.count end end return n end
local function done(w, s) return w:run(s or 300, function() return jobsLeft(w) == 0 end) end
local EMPTY = { ["minecraft:milk_bucket"] = "minecraft:bucket", ["minecraft:honey_bottle"] = "minecraft:glass_bottle" }

-- Recipes as they are in the Warzone pack.
local ROSE = {
  { id = "create:sandpaper_polishing/rose_quartz", m = "create:sandpaper_polishing", ["in"] = { { i = "create:rose_quartz", n = 1 } }, o = { { i = "create:polished_rose_quartz", n = 1 } } },
  { id = "create:crafting/materials/sand_paper", m = "crafting", turtle = true, ["in"] = { { i = "minecraft:paper", n = 1 }, { i = "minecraft:sand", n = 1 } }, o = { { i = "create:sand_paper", n = 1 } } },
  { id = "create:crafting/materials/electron_tube", m = "crafting", turtle = true, grid = { "A", "B" }, ["in"] = { { i = "create:polished_rose_quartz", n = 1 }, { i = "create:iron_sheet", n = 1 } }, o = { { i = "create:electron_tube", n = 1 } } },
  { id = "create:deploying/copper_block_from_deoxidising", m = "create:deploying", ["in"] = { { i = "minecraft:exposed_copper", n = 1 }, { g = "axes", n = 1, keep = true } }, o = { { i = "minecraft:copper_block", n = 1 } } },
  { id = "create:mixing/brass_ingot", m = "create:mixing", heat = "heated", ["in"] = { { i = "minecraft:copper_ingot", n = 1 }, { i = "create:zinc_ingot", n = 1 } }, o = { { i = "create:brass_ingot", n = 2 } } },
  { id = "test:brass_thing", m = "crafting", turtle = true, ["in"] = { { i = "create:brass_ingot", n = 2 } }, o = { { i = "test:brass_thing", n = 1 } } },
}
local AXES = { axes = { tag = "minecraft:axes", items = { "minecraft:iron_axe", "minecraft:diamond_axe" } } }
-- A deployer over a depot with sand paper or an axe in its hand, as in Create 6.0.10.
local DEPLOYER, DEPOT = "create:deployer_31", "create:depot_142"
local function sanding(items)
  local w = world()
  w:chest(DEPLOYER, "create:deployer", 1, {}) w:chest(DEPOT, "create:depot", 9, {})
  w:chest("minecraft:barrel_7", "minecraft:barrel", 27, items or { { "create:rose_quartz", 64 }, { "create:iron_sheet", 64 }, { "minecraft:paper", 10 }, { "minecraft:sand", 10 } })
  w.polished = 0
  local t = 0
  w.machines = { function()
    t = t + 1
    local hand, on = w.blocks[DEPLOYER].slots[1], w.blocks[DEPOT].slots[1]
    if t % 20 ~= 0 or not hand or not on or not w.blocks[DEPOT].here then return end
    if hand.name:find("sand_paper") and on.name == "create:rose_quartz" then
      on.name = "create:polished_rose_quartz"
      w.polished = w.polished + 1
      local worn = (tonumber((hand.nbt or ""):match("worn(%d)")) or 0) + 1
      if worn >= 8 then w.blocks[DEPLOYER].slots[1], w.broken = nil, (w.broken or 0) + 1 else hand.nbt = "worn" .. worn end
    elseif hand.name:find("_axe$") and on.name == "minecraft:exposed_copper" then on.name = "minecraft:copper_block" end
  end }
  settings(w, function(c) c.workers = { machine_1 = { role = "machine", here = true, cfg = { m = {}, stations = { { m = "create:deploying", tool = DEPLOYER, depot = DEPOT } } } } } end)
  return w
end
local function clean(w) return not next(w.blocks[DEPLOYER].slots) and not next(w.blocks[DEPOT].slots) and not next(w.blocks.turtle_1.slots) end

if part("tools") then T.swap(ROSE, AXES, function()
  local w = sanding() w:run(14)
  startJob(w, "electron", "Electron Tube", 12)
  check(screen(w, "Sand Paper") and screen(w, "deployer with") and screen(w, " Start "), "electron tubes are planned down to the sand paper for the deployer", w.ctl)
  press(w, " Start ")
  check(done(w) and w:total("create:electron_tube") == 12 and w.polished == 12 and w:total("create:rose_quartz") == 52 and clean(w) and w.dropped == 0, "a deployer with sand paper polishes them, and a turtle finishes the tubes", w.ctl)
  check(w:total("minecraft:paper") == 8 and w.broken == 1 and w:total("create:sand_paper") == 1, "two pieces were made: one is used up, the other goes back to the storage", w.ctl)
  start(w, "electron", "Electron Tube", 4)
  check(done(w) and w:total("create:electron_tube") == 16 and w:total("minecraft:paper") == 8 and w.broken == 2, "the started piece is used next, without making a new one", w.ctl)

  w = sanding({ { "minecraft:exposed_copper", 5 }, { "minecraft:diamond_axe", 1, "efficiency5" }, { "minecraft:iron_axe", 1 } }) w:run(14)
  start(w, "copper block", "Copper Block", 5)
  check(done(w) and w:total("minecraft:copper_block") == 5 and w:total("minecraft:iron_axe") == 1 and w:total("minecraft:diamond_axe") == 1 and clean(w), "an axe is borrowed and given back, the plain one before the enchanted one", w.ctl)
  w = sanding({ { "minecraft:exposed_copper", 5 } }) w:run(14)
  startJob(w, "copper block", "Copper Block", 1)
  check(screen(w, "Missing") and screen(w, "Iron Axe") and not screen(w, " Start "), "a missing tool is reported like a missing ingredient", w.ctl)

  -- Taken out by hand in the middle of the work.
  w = sanding() w:run(14)
  start(w, "electron", "Electron Tube", 3) w:run(20, function() return w.polished == 1 end)
  check(done(w) and w:total("create:electron_tube") == 3 and clean(w), "the work goes on step by step", w.ctl)

  startJob(w, "brass thing", "Brass Thing", 1)
  check(screen(w, "Brass Ingot") and screen(w, "heated mixer"), "what is missing says which machine is not there", w.ctl)
  check(screen(w, "has to be gathered") == false, "and does not call it something to gather", w.ctl)
  w = sanding({ { "create:iron_sheet", 3 } }) w:run(14)
  startJob(w, "electron", "Electron Tube", 2)
  check(screen(w, "Rose Quartz") and screen(w, "has to be gathered"), "raw material is told apart from a missing machine", w.ctl)
end) end

if part("toolcrash") then T.swap(ROSE, AXES, function()
  T.crashes("controller, deployer with sand paper", "ctl", function() return sanding() end, function(w) start(w, "electron", "Electron Tube", 2) end, function(w)
    if w:total("create:electron_tube") ~= 2 then return "made " .. w:total("create:electron_tube") end
    if w:total("create:rose_quartz") + w:total("create:polished_rose_quartz") + w:total("create:electron_tube") ~= 64 then return "quartz lost" end
    if w:total("minecraft:paper") + w:total("create:sand_paper") ~= 10 then return "paper lost" end
    if not clean(w) then return "something is left in a machine" end
  end, 1)
end) end

local KITCHEN = {
  { id = "minecraft:cake", m = "crafting", turtle = true, grid = { "AAA", "BCB", "DDD" }, ["in"] = { { i = "minecraft:milk_bucket", n = 3 }, { i = "minecraft:sugar", n = 2 }, { i = "minecraft:egg", n = 1 }, { i = "minecraft:wheat", n = 3 } }, o = { { i = "minecraft:cake", n = 1 } } },
  { id = "test:pot", m = "crafting", turtle = true, grid = { "AA", "AA" }, ["in"] = { { i = "minecraft:honey_bottle", n = 4 } }, o = { { i = "test:pot", n = 1 } } },
  { id = "minecraft:bucket", m = "crafting", turtle = true, grid = { "A.A", ".A." }, ["in"] = { { i = "minecraft:iron_ingot", n = 3 } }, o = { { i = "minecraft:bucket", n = 1 } } },
  { id = "test:tray", m = "crafting", turtle = true, ["in"] = { { i = "minecraft:cake", n = 1 }, { i = "minecraft:bucket", n = 3 } }, o = { { i = "test:tray", n = 1 } } },
  { id = "minecraft:chest", m = "crafting", turtle = true, grid = { "AAA", "A.A", "AAA" }, ["in"] = { { g = "planks", n = 8 } }, o = { { i = "minecraft:chest", n = 1 } } },
}
local WOOD = { planks = { tag = "minecraft:planks", items = { "minecraft:oak_planks", "minecraft:birch_planks", "minecraft:spruce_planks" } } }
if part("craft") then T.swap(KITCHEN, WOOD, function()
  local function kitchen(o)
    local w = world(o)
    w.empties = EMPTY
    w.max["minecraft:milk_bucket"], w.max["minecraft:honey_bottle"], w.max["test:pot"], w.max["minecraft:cake"] = 1, 16, 1, 1
    local milk = {} for i = 1, 12 do milk[i] = { "minecraft:milk_bucket", 1 } end
    for i, s in ipairs({ { "minecraft:sugar", 20 }, { "minecraft:egg", 16 }, { "minecraft:wheat", 20 }, { "minecraft:honey_bottle", 16 }, { "minecraft:honey_bottle", 16 }, { "minecraft:honey_bottle", 16 }, { "minecraft:honey_bottle", 16 },
      { "minecraft:oak_planks", 24 }, { "minecraft:birch_planks", 20 } }) do milk[12 + i] = s end
    w:chest("minecraft:barrel_7", "minecraft:barrel", 27, milk)
    w:chest("minecraft:barrel_8", "minecraft:barrel", 27, {})
    w:run(14)
    return w
  end
  local w = kitchen()
  startJob(w, "cake", "Cake", 2)
  w:queue(w.ctl, "key", 267) w:run(0.3)
  check(screen(w, "Also gives:") and screen(w, "Bucket"), "the preview counts the empty buckets", w.ctl)
  press(w, " Start ")
  check(done(w) and w:total("minecraft:cake") == 2 and w:total("minecraft:bucket") == 6 and w:total("minecraft:milk_bucket") == 6 and w.dropped == 0, "buckets come back into the storage", w.ctl)
  start(w, "pot", "Pot", 14)
  check(done(w) and w:total("test:pot") == 14 and w:total("minecraft:glass_bottle") == 56 and w.dropped == 0, "a turtle never makes so many that empty bottles fall on the ground (" .. w.dropped .. ")", w.ctl)
  w = kitchen()
  start(w, "tray", "Tray", 1)
  check(done(w) and w:total("test:tray") == 1 and w:total("minecraft:iron_ingot") == 45 and w:total("minecraft:bucket") == 0, "buckets that come back are used by the next step, not made again", w.ctl)
  start(w, "chest", "Chest", 5)
  check(done(w) and w:total("minecraft:chest") == 5 and w:total("minecraft:oak_planks") + w:total("minecraft:birch_planks") == 4, "one order uses up oak planks and goes on with birch", w.ctl)

  -- Two recipes of the server look alike: the other one wins.
  w = kitchen()
  w.trick = "test:surprise"
  start(w, "chest", "Chest", 1) w:run(60) click(w, " Jobs ")
  check(jobsLeft(w) == 1 and screen(w, "instead") and w:total("test:surprise") == 1 and w:total("minecraft:chest") == 0 and not next(w.blocks.turtle_1.slots), "a craft that gives something else is noticed, and not repeated without end (" .. w:total("test:surprise") .. ")", w.ctl)

  -- How far a job is.
  w = kitchen({ turtles = 1 })
  start(w, "cake", "Cake", 4) w:run(2) click(w, " Jobs ") press(w, "Cake") w:run(0.3)
  check(screen(w, "STEPS OF") and screen(w, "Cake (turtle)"), "a job shows its steps", w.ctl)
  done(w)
end) end

if part("screen") then
  local w = world()
  w:chest("minecraft:barrel_7", "minecraft:barrel", 27, { { "create:cogwheel", 64 }, { "create:cogwheel", 64 }, { "create:shaft", 10 }, { "minecraft:dirt", 64 } })
  w:run(14)
  check(screen(w, "Show: all") and not screen(w, "craft "), "without a search the list shows what is there", w.ctl)
  typeIn(w, "hopper")
  check(screen(w, "Hopper") and screen(w, "craft"), "searching also finds what can be made", w.ctl)
  for _ = 1, 6 do w:queue(w.ctl, "key", 259) end typeIn(w, "@create")
  check(screen(w, "Cogwheel") and screen(w, "Precision Mechanism") and not screen(w, "Dirt") and not screen(w, "Hopper"), "@create shows one mod", w.ctl)
  press(w, "Show: all") check(screen(w, "Cogwheel") and not screen(w, "Precision Mechanism"), "only what is stored", w.ctl)
  press(w, "Show: stored") check(screen(w, "Precision Mechanism"), "only what can be made", w.ctl)
  press(w, "Show: craftable") for _ = 1, 7 do w:queue(w.ctl, "key", 259) end w:run(0.3)
  local function at(text) for y, row in ipairs(w.ctl.screen.rows) do local x = row:find(text, 1, true) if x then return y, x end end end
  check(at("Cogwheel") < at("Dirt") and at("Oak Log") < at("Dirt"), "the most first", w.ctl)
  press(w, "Sort: amount") check(at("Cogwheel") < at("Dirt") and at("Dirt") < at("Oak Log"), "or by name", w.ctl)
  press(w, "Sort: name") check(at("Shaft") < at("Dirt"), "or by mod", w.ctl)
  press(w, "Sort: mod")
  local y, x = at("Cogwheel")
  w:queue(w.ctl, "mouse_click", 2, x, y) w:run(3)
  check(inside(w.blocks["minecraft:chest_3"], "create:cogwheel") == 64 and screen(w, "Show: all"), "a right click sends a stack at once", w.ctl)
  press(w, "Shaft") press(w, " All ") press(w, " Send ") w:run(3)
  check(inside(w.blocks["minecraft:chest_3"], "create:shaft") == 10, "All takes everything that is free", w.ctl)
  check(not screen(w, " Protect ") and not screen(w, " Limit "), "the item page shows only what is used every day", w.ctl)
  press(w, " Options ") check(screen(w, " Protect ") and screen(w, " Limit "), "the rest is one tap away", w.ctl)
  press(w, " Back ") click(w, " More ")
  for _, p in ipairs({ "Storage", "Setup", "Network", "Stats", "Refinery", "Security" }) do check(screen(w, "> " .. p), p .. " is under More", w.ctl) end
end

if part("first") then
  -- Out of the box: one computer, one chest and one vault. Nothing is set up, nobody is registered.
  local w = W.new({ recipes = T.crafts, http = T.http, max = {} })
  w:chest("minecraft:chest_1", "minecraft:chest", 27, { { "minecraft:oak_log", 64 } })
  w:chest("minecraft:chest_2", "minecraft:chest", 27, { { "minecraft:dirt", 1 } })
  w:chest("minecraft:chest_3", "minecraft:chest", 27, {})
  w.ctl = w:computer("computer_0", "csn-controller.lua")
  w:run(3)
  check(screen(w, "Who owns this CSN?"), "a new controller asks for its owner", w.ctl)
  for _, s in ipairs({ "boss", T.SECRET, T.SECRET }) do for ch in s:gmatch(".") do w:queue(w.ctl, "char", ch) end w:queue(w.ctl, "key", 257) end
  w:run(40, function() return screen(w, "recovery code") end)
  press(w, "Done, I noted it") w:run(12)
  check(screen(w, "[x] Storage") and screen(w, "[ ] Deposit chest") and screen(w, "[ ] Crafting turtle"), "then it goes through the basics", w.ctl)
  press(w, "Deposit chest") w:run(0.3)
  check(screen(w, "has Dirt") and screen(w, "has Oak Log"), "chests are told apart by what is in them", w.ctl)
  press(w, "minecraft:chest_2") w:run(3)
  check(screen(w, "[x] Deposit chest") and w:total("minecraft:dirt") == 1 and not next(w.blocks["minecraft:chest_2"].slots), "one tap makes it the deposit chest, which is emptied at once", w.ctl)
  press(w, "Output chest") press(w, "minecraft:chest_3") w:run(0.5)
  local t = w:computer("turtle_1", "csn-turtle.lua", nil, "turtle") w:run(8)
  check(screen(w, "turtle_1: let it join"), "a new turtle shows up by itself", w.ctl)
  press(w, "Crafting turtle") w:run(0.3)
  check(screen(w, "turtle_1"), "and can be let in from there", w.ctl)
  press(w, "make a code") w:run(1)
  local code
  for _, row in ipairs(w.ctl.screen.rows) do code = code or row:match("^(%w%w%w%w%w %w%w%w%w%w %w%w%w%w%w %w%w%w%w%w)") end
  for ch in code:gsub(" ", ""):gmatch(".") do w:queue(t, "char", ch) end w:queue(t, "key", 257) w:run(10)
  click(w, " Setup ") press(w, "> First steps") w:run(0.3)
  check(screen(w, "[x] Crafting turtle") and screen(w, "1 ready"), "after the code it is ready", w.ctl)
  press(w, " Done ") typeIn(w, "chest") press(w, "Chest") typeIn(w, "2") press(w, " Craft ") w:run(3) press(w, " Start ")
  check(w:run(60, function() return w:total("minecraft:chest") == 2 end), "and crafts", w.ctl)

  -- Storage alone, with no chest chosen for anything, is a complete installation.
  w = world()
  settings(w, function(c) c.roles = {} end) w:kill(w.t1)
  w.ctl.files["csn/state/devices"], w.ctl.files["csn/state/devices.new"] = nil, nil
  settings(w, function(c) c.workers = nil end) w:run(40)
  T.login(w)
  check(screen(w, "Oak Log") and not screen(w, "Set a deposit") and w.ctl.screen.rows[19]:match("^%s*Lock"), "chests alone are enough, and nothing nags about extras", w.ctl)
end

if part("big") then
  -- 150 chests. Changes made by hand are seen, and chests where nothing happens are not asked all the time.
  local w = world()
  for i = 20, 169 do w:chest("minecraft:barrel_" .. i, "minecraft:barrel", 27, { { "minecraft:cobblestone", 64 }, { "test:item_" .. i, i } }) end
  w:run(40)
  check(screen(w, "9600"), "150 more chests are added up", w.ctl)
  local calls = w.calls w:run(60) calls = (w.calls - calls) / 60
  check(calls < 32, ("idle it makes %.0f calls a second"):format(calls))
  w.blocks["minecraft:barrel_90"].slots[3] = { name = "minecraft:diamond", count = 7 } w.blocks["minecraft:barrel_91"].slots[1] = nil
  check(w:run(20, function() return screen(w, "9536") end), "a stack taken by hand is noticed within 20 seconds", w.ctl)
  typeIn(w, "diamond") check(w:run(20, function() return screen(w, "Diamond") end), "and so is what was put in", w.ctl)
  W.put(w, w.blocks["minecraft:chest_2"], "minecraft:dirt", nil, 64)
  check(w:run(3, function() return inside(w.blocks["minecraft:chest_2"], "minecraft:dirt") == 0 end), "a deposit is put away within 3 seconds however large the network", w.ctl)
  -- Gone while nobody has looked yet: never more than is really there.
  w.blocks["minecraft:barrel_100"].slots[2] = nil
  for _ = 1, 7 do w:queue(w.ctl, "key", 259) end typeIn(w, "item_100") w:run(0.2)
  if screen(w, "Item 100") then press(w, "Item 100") press(w, " All ") if screen(w, " Send ") then press(w, " Send ") w:run(3) end end
  check(w:total("test:item_100") == 0 and inside(w.blocks["minecraft:chest_3"], "test:item_100") == 0, "a stale count never sends the wrong item", w.ctl)
end

if part("speed") then
  local function measure(what, w, query, label, n)
    start(w, query, label, n)
    local t, c, d, m = w.now, w.calls, w.writes, #(w.wired or {})
    assert(done(w, 3000), W.show(w.ctl))
    hostPrint(("     %-32s %5.0f s  %5d calls  %4d files written  %4d messages"):format(what, (w.now - t) / 20, w.calls - c, w.writes - d, #w.wired - m))
    return (w.now - t) / 20
  end
  local function logs(o) local w = world(o) w:chest("minecraft:barrel_7", "minecraft:barrel", 27, (function() local l = {} for i = 1, 27 do l[i] = { "minecraft:oak_log", 64 } end return l end)()) w:run(14) return w end
  local w = logs({ turtles = 1 })
  local one = measure("500 chests, one turtle", w, "chest", "Chest", 500)
  check(w:total("minecraft:chest") == 500 and w.dropped == 0, "a large order is made exactly")
  local w4 = logs({ turtles = 4 })
  local four = measure("500 chests, four turtles", w4, "chest", "Chest", 500)
  check(four < one, "four turtles are faster than one")
  local c, d, m = w.calls, w.writes, #w.wired
  w:run(60)
  hostPrint(("     idle for a minute: %d calls, %d files written, %d messages"):format(w.calls - c, w.writes - d, #w.wired - m))
end

if part("plan") then
  -- Sixteen colours that are all made from each other: no way out without wool, and a short answer all the same.
  local list, groups, dyes = {}, {}, {}
  local colours = { "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray", "cyan", "purple", "blue", "brown", "green", "red", "black" }
  for _, c in ipairs(colours) do
    local other = {} for _, o in ipairs(colours) do if o ~= c then other[#other + 1] = "minecraft:" .. o .. "_wool" end end
    groups["not_" .. c] = { items = other }
    dyes[#dyes + 1] = { "minecraft:" .. c .. "_dye", 20 }
    for _, kind in ipairs({ "a", "b", "c" }) do
      list[#list + 1] = { id = "test:dye_" .. c .. kind, m = "crafting", turtle = true, ["in"] = { { i = "minecraft:" .. c .. "_dye", n = 1 }, { g = "not_" .. c, n = 1 } }, o = { { i = "minecraft:" .. c .. "_wool", n = 1 } } }
    end
  end
  list[#list + 1] = { id = "test:wool_from_string", m = "crafting", turtle = true, grid = { "AA", "AA" }, ["in"] = { { i = "minecraft:string", n = 4 } }, o = { { i = "minecraft:white_wool", n = 1 } } }
  list[#list + 1] = { id = "test:coat", m = "crafting", turtle = true, ["in"] = { { i = "minecraft:blue_wool", n = 2 }, { i = "minecraft:red_wool", n = 1 } }, o = { { i = "test:coat", n = 1 } } }
  T.swap(list, groups, function()
    local w = world()
    w:chest("minecraft:barrel_7", "minecraft:barrel", 27, dyes) w:run(14)
    startJob(w, "coat", "Coat", 2) w:run(1)
    check(screen(w, "String") and screen(w, "24 more") and not screen(w, "Too complicated"), "things made from each other do not confuse the list of what is missing", w.ctl)
    W.put(w, w.blocks["minecraft:chest_2"], "minecraft:string", nil, 24) w:run(20)
    start(w, "coat", "Coat", 2)
    check(done(w) and w:total("test:coat") == 2 and w:total("minecraft:string") == 0, "and with exactly that it is made", w.ctl)
  end)
end
