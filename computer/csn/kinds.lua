-- What CSN knows about each kind of machine, as plain data. The set-up screen, the job engine and
-- the tests all read this list, so a new machine is one more entry here (or in /csn/state/kinds,
-- a file with a list of entries in the same form) and no change to the controller.
--
-- m      recipe type it carries out            name, words   shown and searched on the set-up screen
-- look   block types that suggest it           heat, mode, grid, only   extra questions
-- direct the machine's own block, worked straight through a wired modem:
--   block   its block type                     size    slots it must have; anything else is refused
--   ask     how the set-up screen asks for it  slot    where items go in (nil = it sorts them itself)
--   outs    { first, last } slot of products   tankOuts  the same for its tanks
--   tank    mB one fluid may take              kinds, fluids   how many different ones fit at once
--   locked  what is put in cannot be taken out again
--   once    takes one push of items, and only while it is empty
--   topup   leftovers below one recipe stay inside and are used by the next one
--   below   { type, question, "fluid" }: products come out of other blocks
--   fuel    slot for burnable items            burner  can be heated by deployers holding fuel
--   hot     { [mode] = true } when it needs heat though its recipes do not say so
--   aux     { [mode] = { fluid, keep } } needed besides the recipe    skip  tanks to ignore
--   batch   recipes at once                    hint    what to check when nothing happens
-- supply = { [block type] = { fluids it burns } }: no recipes, only kept filled.
-- boiler: gets water all the time instead (see power.lua).
--
-- Every number was read from the mods Warzone 1.5.4 uses (Create 6.0.10, Petrochem 1.3.3, Minecraft 1.21.1).
local U = require("csn.util")
local K = {}

local BASIN = { block = "basin$", ask = "Which basin?", size = 18, outs = { 10, 18 }, tankOuts = { 1, 2 },
  tank = 1000, kinds = 9, fluids = 2, burner = true, batch = 8 }
local function basin(hint) local b = {} for k, v in pairs(BASIN) do b[k] = v end b.hint = hint return b end
local function furnace(block, batch) return { block = block, ask = "Which one?", size = 3, slot = 1, outs = { 3, 3 }, fuel = 2, batch = batch,
  hint = "Is there fuel in it?" } end

K.list = {
  { bench = true, name = "Depot bench, worked directly", words = "deployer press spout saw sequenced assembly precision mechanism direct", look = { "deployer$" } },
  { m = "create:mixing", name = "Mixer over a basin", heat = true, direct = basin("Is the mixer turning?") },
  { m = "create:compacting", name = "Press over a basin", heat = true, direct = basin("Is the press turning?") },
  { m = "create:pressing", name = "Press over a depot", direct = { block = "depot$", ask = "Which depot is below the press?", size = 9, slot = 1, once = true, batch = 32,
    hint = "Is the press turning?" } },
  { m = "create:milling", name = "Millstone", direct = { block = "millstone$", ask = "Which millstone?", size = 10, slot = 1, outs = { 2, 10 }, locked = true, batch = 16,
    hint = "Is it turning?" } },
  { m = "create:crushing", name = "Crushing wheels", words = "direct", direct = { block = "crushing_wheel_controller$",
    ask = "Full-block modem touching the gap between the wheels", size = 32, slot = 1, once = true, locked = true, batch = 64,
    below = { "depot$", "Which depot is right below the wheels?" }, hint = "Are both wheels turning, and is the depot below?" } },
  { m = "smelting", name = "Furnace", direct = furnace("^minecraft:furnace$", 16) },
  { m = "blasting", name = "Blast furnace", direct = furnace("blast_furnace$", 16) },
  { m = "smoking", name = "Smoker", direct = furnace("smoker$", 16) },
  { m = "petrochem:electrolyzing", name = "Electrolyzer over a basin", heat = true, direct = basin("Does the electrolyzer have power?") },
  { m = "petrochem:distilling", name = "Distillation tower", words = "refinery oil", mode = true, direct = { block = "distillation_controller$",
    ask = "Which distillation controller?", tank = 4000, fluids = 1, kinds = 0, locked = true, topup = true, batch = 2, burner = true,
    skip = { 3, 3 }, aux = { DISTIL_FLASH = { "~petrochem:steam", 2000 } }, hot = { DISTIL_ATMOSPHERIC = true, DISTIL_VACUUM = true },
    below = { "distillation_output$", "Choose ALL its distillation outputs", "fluid" },
    hint = "Is this the mode set on it? Atmospheric and vacuum need two burning blaze burners, vacuum also a pump for the air" } },
  { supply = { ["small_engine$"] = { "petrochem:gasoline", "petrochem:kerosene" }, ["medium_engine$"] = { "petrochem:diesel", "petrochem:fuel_oil", "petrochem:petroleum" },
    ["turbine$"] = { "petrochem:lpg", "petrochem:steam" } }, name = "Engine or turbine, kept fuelled", words = "fuel power generator diesel gasoline tank supply", look = { "petrochem:.*engine$", "petrochem:turbine$" } },
  { supply = { ["fluid_tank$"] = { "minecraft:water" } }, boiler = true, name = "Steam engine boiler, given water", words = "power tank generator" },
  { m = "create:mechanical_crafting", name = "Wall of mechanical crafters", look = { "mechanical_crafter$" }, grid = true },
  -- Machines reached through chests, belts or funnels: any layout works.
  { m = "create:mixing", name = "Mixer, fed by chests", heat = true },
  { m = "create:compacting", name = "Press on a basin, fed by chests", heat = true },
  { m = "create:pressing", name = "Press, fed by chests" },
  { m = "create:milling", name = "Millstone, fed by chests" },
  { m = "create:crushing", name = "Crushing wheels, fed by chests" },
  { m = "create:cutting", name = "Saw, fed by chests" },
  { m = "create:deploying", name = "Deployer, fed by chests" },
  { m = "create:item_application", name = "Deployer on placed blocks" },
  { m = "create:filling", name = "Spout, fed by chests" },
  { m = "create:emptying", name = "Item drain, fed by chests" },
  { m = "create:splashing", name = "Fan with water (washing)" },
  { m = "create:haunting", name = "Fan with soul fire (haunting)" },
  { m = "create:sequenced_assembly", name = "Assembly line, fed by chests", only = true },
  { m = "smelting", name = "Furnaces, fed by chests" },
  { m = "blasting", name = "Blast furnaces, fed by chests" },
  { m = "smoking", name = "Smokers, fed by chests" },
  { m = "petrochem:distilling", name = "Distillation tower, other layout", mode = true, heat = true },
  { m = "petrochem:electrolyzing", name = "Electrolyzer, fed by chests", heat = true },
}
K.FUELS = { "minecraft:charcoal", "minecraft:coal", "minecraft:coal_block", "minecraft:dried_kelp_block", "minecraft:blaze_rod" }
K.CAKE = "create:blaze_cake"
-- Seconds a burner is sure to stay hot after it took one: every fuel above burns 80 s or more; a
-- blaze cake superheats for 160 s and then burns on normally for 250 s.
K.HOT = { heated = 80, superheated = 160, afterCake = 410 }

--- Read one gauge with the methods Create and ComputerCraft give it. Returns whether there is
--- power, what it says, why there is none, how much of it is used or left (0 to 1), and whether
--- it is a battery. nil = it does not answer.
K.GAUGES = { Create_Speedometer = true, Create_Stressometer = true, energy_storage = true }
function K.gauge(call, name)
  local speed = call(name, "getSpeed")
  if type(speed) == "number" then return speed ~= 0, math.floor(math.abs(speed) + 0.5) .. " RPM", speed == 0 and "is standing still" end
  local used, all = call(name, "getStress"), call(name, "getStressCapacity")
  if type(used) == "number" and type(all) == "number" then
    return all > 0 and used <= all, U.count(used) .. " / " .. U.count(all) .. " SU", all <= 0 and "has no rotation" or used > all and "is overstressed", all > 0 and used / all or 1
  end
  local fe, most = call(name, "getEnergy"), call(name, "getEnergyCapacity")
  if type(fe) == "number" then return fe > 0, U.count(fe) .. " / " .. U.count(tonumber(most) or 0) .. " FE", fe <= 0 and "is out of energy", (tonumber(most) or 0) > 0 and fe / most or 1, true end
end

-- Extra kinds for other mods, without touching any program.
local extra = U.load("/csn/state/kinds")
for _, k in ipairs(extra or {}) do
  if type(k) == "table" and type(k.m) == "string" and type(k.name) == "string" then K.list[#K.list + 1] = k end
end

--- The kind a machine's settings describe.
function K.of(cfg)
  for _, k in ipairs(K.list) do
    if cfg.stations then if k.bench then return k end
    elseif cfg.supply then if k.supply and (k.boiler or false) == (cfg.boiler or false) then return k end
    elseif k.m and k.m == (cfg.m or {})[1] and (cfg.direct or false) == (k.direct ~= nil) then return k end
  end
  if (cfg.m or {})[1] then return { m = cfg.m[1], name = cfg.m[1], heat = true } end
end

--- How to work its block directly, or nil for machines fed in another way.
function K.direct(cfg)
  if not cfg.direct then return nil end
  local k = K.of(cfg)
  return k and k.direct
end

--- Settings for one block (and the blocks its products come out of).
function K.settings(k, block, out)
  local d, c = k.direct, { m = { k.m }, direct = true }
  c.input, c.fluidIn = block, block
  if d.below then c[d.below[3] == "fluid" and "fluidOut" or "output"] = out
  else c.output, c.fluidOut = block, block end
  if d.fuel then c.fuel = K.FUELS[1] end
  return c
end

-- What a recipe type is done by, in two words.
local SHORT = { crafting = "turtle", ["create:mixing"] = "mixer", ["create:compacting"] = "press on a basin", ["create:pressing"] = "press", ["create:milling"] = "millstone",
  ["create:crushing"] = "crushing wheels", smelting = "furnace", blasting = "blast furnace", smoking = "smoker", ["petrochem:electrolyzing"] = "electrolyzer",
  ["petrochem:distilling"] = "distillation tower", ["create:mechanical_crafting"] = "mechanical crafters", ["create:cutting"] = "saw", ["create:deploying"] = "deployer",
  ["create:sandpaper_polishing"] = "deployer with sand paper on a depot bench", ["create:item_application"] = "deployer", ["create:filling"] = "spout", ["create:emptying"] = "item drain",
  ["create:splashing"] = "fan with water", ["create:haunting"] = "fan with soul fire", ["create:sequenced_assembly"] = "depot bench or assembly line", stonecutting = "stonecutter" }
function K.short(m) return SHORT[m] or (m:gsub("^create:", ""):gsub("_", " ")) end

local function key(i) return i.k or i.f and "~" .. i.f or i.i or "?" end

--- How many runs of a recipe fit in the machine at once. 0 = it can never do this one.
--- ins = { { k=, n= } }; stack(k) -> stack size, or nil when not known yet.
function K.room(d, ins, stack)
  local need, items, fluids, runs = {}, 0, 0, math.huge
  for _, i in ipairs(ins) do
    local k = key(i)
    if not need[k] then if k:sub(1, 1) == "~" then fluids = fluids + 1 else items = items + 1 end end
    need[k] = (need[k] or 0) + i.n
  end
  if items > (d.kinds or 1) or fluids > (d.fluids or 0) then return 0 end
  for k, n in pairs(need) do
    -- A basin takes an item in one slot only, so one stack is the most.
    runs = math.min(runs, math.floor((k:sub(1, 1) == "~" and d.tank or stack and stack(k) or 64) / n))
  end
  return runs
end

--- May this slot (or tank) be emptied into storage? all = also what went in.
function K.mayTake(d, i, fluid, all)
  if not d then return true end
  if fluid then
    if d.skip and i >= d.skip[1] and i <= d.skip[2] then return false end
  elseif i == d.fuel then return false end
  if all and not d.locked then return true end
  local range = d.outs
  if fluid then range = d.tankOuts end
  if not range then return not d.locked end
  return i >= range[1] and i <= range[2]
end

--- What must be kept filled besides the recipe itself, as { to=, slot=, key=, low=, keep= }.
--- step = the recipe step it is working on, or nil when idle.
function K.feeds(cfg, step)
  local out, d = {}, K.direct(cfg)
  if cfg.boiler then return out end
  if cfg.supply then
    for _, n in ipairs(type(cfg.input) == "table" and cfg.input or { cfg.input }) do
      out[#out + 1] = { to = n, key = cfg.feed, low = cfg.keep or 1000, keep = cfg.keep or 1000 }
    end
    return out
  end
  if d and d.fuel and cfg.fuel and step then out[1] = { to = cfg.input, slot = d.fuel, key = cfg.fuel, low = 1, keep = 4 } end
  -- A blaze burner has no inventory, but a deployer aimed at it feeds it from its hand, and only
  -- when it is nearly burnt out. Without work the hand is emptied again, so nothing burns for nothing.
  for _, n in ipairs(cfg.burners or {}) do
    local hot = step and (step.heat or d and d.hot and d.hot[cfg.mode or ""])
    out[#out + 1] = { to = n, slot = 1, burner = true, key = hot and (step.heat == "superheated" and K.CAKE or cfg.fuel or K.FUELS[1]) or nil, low = 1, keep = 2 }
  end
  local aux = step and d and d.aux and d.aux[cfg.mode or ""]
  if aux then out[#out + 1] = { to = cfg.input, key = aux[1], low = aux[2], keep = aux[2] } end
  return out
end

return K
