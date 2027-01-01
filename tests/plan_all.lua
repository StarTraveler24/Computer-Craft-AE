-- Plans every single thing of a recipe pack with the real planner and one of every machine CSN knows.
-- MODE = pack name. With a list of item names in ../raw.txt only those are in stock, otherwise everything else is. Prints one line for each: id <tab> ok | what is missing | why not. See tools/audit_pack.py.
local real = {}
for k, v in pairs(_G) do real[k] = v end
local pack = MODE or "warzone"
local files = {}
local env = setmetatable({}, { __index = real })
env._G, env._ENV = env, env
local function text(p) return files[p] or hostRead((p:gsub("^/csn/", "computer/csn/"))) end
env.fs = { exists = function(p) return p:sub(1, 4) == "rom/" and hostRead(ROM .. "/" .. p) ~= nil end, open = function(p) local s = hostRead(ROM .. "/" .. p) return s and { readAll = function() return s end, close = function() end } end,
  getFreeSpace = function() return 1e9 end, makeDir = function() end, delete = function() end, move = function() end, getDir = function() return "" end, isDir = function() return false end }
local function fsWrite() return { write = function() end, close = function() end } end
local open = env.fs.open
env.fs.open = function(p, m) if m and m:sub(1, 1) ~= "r" then return fsWrite() end return open(p) end
env.os = { epoch = function() return 1 end, clock = function() return 1 end, queueEvent = function() end, pullEvent = function() end }
env.load = function(s, n, m, e) return real.load(s, n, m or "t", e or env) end
env.loadfile = function(p, _, e) return real.load(hostRead(ROM .. "/" .. p:gsub("^/", "")), "@" .. p, "t", e or env) end
env.dofile = function(p) return env.loadfile(p)() end
env.colours, env.colors, env.keys, env.term, env.window = {}, {}, {}, {}, {}
env.settings = { get = function(_, d) return d end }
env.textutils = setmetatable({}, { __index = env })
assert(real.load(hostRead(ROM .. "/rom/apis/textutils.lua"), "@textutils", "t", env.textutils))()
env.http = { get = function(o) local s = hostRead(o.url:match("/Computer%-Craft%-AE/main/(.+)$")) return s and { readAll = function() return s end, close = function() end } end }
local loaded = {}
function env.require(n) if not loaded[n] then loaded[n] = assert(real.load(hostRead("computer/" .. n:gsub("%.", "/") .. ".lua"), "@" .. n, "t", env))(n) end return loaded[n] end
local recipes = assert(env.require("csn.recipes").open({ pack = pack }))
recipes.offline = false
-- Everything stays in memory here.
for n = 1, #recipes.manifest.files do assert(recipes:load(n)) recipes.recent = {} end

local workers = { turtle_1 = { role = "turtle" } }
local function machine(cfg) cfg.input, cfg.output = cfg.input or "in", cfg.output or "out" workers["m" .. tostring(cfg):sub(-8)] = { role = "machine", here = true, cfg = cfg } end
local K = env.require("csn.kinds")
for _, k in ipairs(K.list) do
  if k.m and not k.direct and k.m ~= "create:sequenced_assembly" then
    local grid
    if k.grid then grid = {} for y = 1, 16 do grid[y] = {} for x = 1, 16 do grid[y][x] = "c" .. y .. "_" .. x end end end
    for _, mode in ipairs(k.mode and { "DISTIL_ATMOSPHERIC", "DISTIL_VACUUM", "DISTIL_FLASH" } or { false }) do
      machine({ m = { k.m }, heat = k.heat and "superheated" or nil, grid = grid, mode = mode or nil })
    end
  end
end
machine({ m = {}, stations = { { m = "create:deploying", depot = "d1", tool = "t1" }, { m = "create:filling", depot = "d2", tool = "t2" }, { m = "create:pressing", depot = "d3" }, { m = "create:cutting", depot = "d4", tool = "t4" } } })

local raw = {}
for id in (hostRead("../raw.txt") or ""):gmatch("%S+") do raw[id] = true end
local store = { cfg = { rules = {}, stock = {} }, live = {}, stacks = {}, lent = {} }
function store:count(k) return raw[k] and 1e9 or 0 end
function store:usesLeft() return 1 end
local jobs = env.require("csn.jobs").new(store, {}, recipes, workers)
local deep = next(raw) ~= nil
local all = {}
for _, kind in ipairs({ "items", "fluids" }) do for ns, paths in pairs(recipes.manifest[kind]) do for path in pairs(paths) do all[#all + 1] = (kind == "fluids" and "~" or "") .. ns .. ":" .. path end end end
table.sort(all)
for _, k in ipairs(all) do
  if not k:find("@", 1, true) and not (deep and raw[k]) then
    if not deep then store.count = function(_, x) return x ~= k and 1e9 or 0 end end
    local p, err = jobs:plan(k, 1)
    if not p then error(err) end
    local miss = {}
    for m in pairs(p.missing) do miss[#miss + 1] = m end
    table.sort(miss)
    local state = #miss == 0 and p.craftable and "ok" or p.tooBig and "toobig" or "no"
    hostPrint(table.concat({ k, state, tostring(#p.steps), table.concat(miss, ","), table.concat((p.why or {})[k] or {}, " | ") }, "\t"))
  end
end
