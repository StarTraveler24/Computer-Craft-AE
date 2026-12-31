-- Run from the repository root through RunLua. Uses the real packs/warzone files.
local BASE = "https://example.test/repo"
local files, online, diskFull, truncate, requests = {}, true, false, false, 0
local remote = {} -- overrides for files served by the fake GitHub

fs = {}
local function norm(p) return (p:gsub("^/+", ""):gsub("//+", "/")) end
function fs.combine(...) return norm(table.concat({ ... }, "/")) end
function fs.exists(p) p = norm(p) return files[p] ~= nil or fs.isDir(p) or (p:sub(1, 4) == "rom/" and hostRead(ROM .. "/" .. p) ~= nil) end
function fs.isDir(p)
  p = norm(p) .. "/"
  for k in pairs(files) do if k:sub(1, #p) == p then return true end end
  return false
end
function fs.getDir(p) return norm(p):match("^(.*)/[^/]*$") or "" end
function fs.makeDir() end
local disk = 1e8
local function used() local n = 0 for _, s in pairs(files) do n = n + #s end return n end
function fs.getFreeSpace() return diskFull and 0 or disk - used() end
function fs.list(p)
  p = norm(p) .. "/"
  local out = {}
  for k in pairs(files) do if k:sub(1, #p) == p then out[#out + 1] = k:sub(#p + 1) end end
  return out
end
function fs.delete(p) p = norm(p) files[p] = nil for k in pairs(files) do if k:sub(1, #p + 1) == p .. "/" then files[k] = nil end end end
os = setmetatable({ queueEvent = function() end, pullEvent = function() end }, { __index = os or { epoch = function() return 1 end, clock = function() return 1 end } })
package = package or { path = "" }
function fs.move(a, b) a, b = norm(a), norm(b) assert(files[a] and not files[b]) files[b], files[a] = files[a], nil end
function fs.open(p, mode)
  p = norm(p)
  if mode:sub(1, 1) == "r" then
    local s = files[p] or hostRead(ROM .. "/" .. p)
    return s and { readAll = function() return s end, close = function() end }
  end
  files[p] = ""
  return { write = function(s) if diskFull then error("Out of space") end files[p] = files[p] .. s end, close = function() end }
end

http = {}
function http.get(o)
  requests = requests + 1
  if not online then return nil, "Could not connect" end
  assert(o.url:sub(1, #BASE) == BASE, o.url)
  local path = o.url:sub(#BASE + 2)
  local s = remote[path]
  if s == nil then s = hostRead(path) end
  if not s then return nil, "Not Found", { getResponseCode = function() return 404 end, close = function() end } end
  if truncate then s = s:sub(1, #s - 5) end
  return { readAll = function() return s end, close = function() end }
end

local stored, printed = {}, {}
settings = { get = function(k, d) if stored[k] == nil then return d end return stored[k] end,
  set = function(k, v) stored[k] = v end, save = function() end }
print = function(s) printed[#printed + 1] = tostring(s or "") end
printError = print
term = { getCursorPos = function() return 1, 1 end, setCursorPos = function() end, clearLine = function() end, write = function() end }
colors, colours, keys, window = {}, {}, {}, {}
function loadfile(p, mode, env)
  local f = fs.open(p, "r")
  if not f then return nil, "File not found" end
  return load(f.readAll(), "@" .. p, "t", env or _ENV)
end
function dofile(p) return assert(load(assert(fs.open(p, "r"), p).readAll(), "@" .. p, "t", _ENV))() end
textutils = setmetatable({}, { __index = _ENV })
assert(load(fs.open("rom/apis/textutils.lua", "r").readAll(), "@textutils", "t", textutils))()
textutils.pagedPrint = print

local lib = assert(load(hostRead("computer/csn/recipes.lua"), "@recipes.lua", "t", _ENV))()
function require(n)
  if n == "csn.recipes" then return lib end
  return assert(load(hostRead("computer/" .. n:gsub("%.", "/") .. ".lua"), "@" .. n, "t", _ENV))()
end
local function csn(...)
  printed = {}
  assert(load(hostRead("computer/csn.lua"), "@csn.lua", "t", _ENV))(...)
  return table.concat(printed, "\n")
end
local passed = 0
local function check(ok, what) if not ok then error("not ok: " .. what .. "\n" .. table.concat(printed, "\n"), 0) end passed = passed + 1 hostPrint("ok   " .. what) end
local function open(o) o = o or {} o.base = o.base or BASE return lib.open(o) end

stored["csn.base"] = BASE
local p = assert(open())
check(p.manifest.recipes > 1000 and requests == 1, "opening a pack downloads only its index")
local list = assert(p:make("create:shaft"))
check(#list >= 1 and list[1].o[1].i == "create:shaft" and requests == 2, "one lookup downloads one recipe file")
p:make("create:shaft")
check(requests == 2, "a repeated lookup uses memory")
assert(open()):make("create:shaft")
check(requests == 3, "after a restart the saved recipe file is used")
check(#p:make("create:shaft", "item", true) > #list, "lucky extras are listed only on request")
check(#p:make("minecraft:jungle_door") == 0, "the jungle door is gone")
check(#p:make("piston") > 0, "'piston' means minecraft:piston")
check(#p:make("petrochem:diesel", "fluid") > 0, "fluids can be looked up")
check(#p:make("tacz:modern_kinetic_gun@suffuse:m203") == 1, "each gun has its own entry")
local bad = 0
for kind, tbl in pairs({ item = p.manifest.items, fluid = p.manifest.fluids }) do
  for ns, paths in pairs(tbl) do for path, at in pairs(paths) do
    if math.abs(at[1]) % 7 == 0 and #p:make(ns .. ":" .. path, kind) == 0 then bad = bad + 1 end
  end end
end
check(bad == 0, "indexed entries lead to a recipe")
local chest = p:make("minecraft:chest")[1]
check(#lib.options(chest, chest["in"][1]) > 1, "an 'any planks' ingredient lists its choices")

online = false
local off = assert(open())
check(off.stale and #off:make("create:shaft") > 0, "saved recipes work without internet")
files = {}
local none, err = open()
check(not none and err:find("Could not connect"), "no internet and nothing saved gives a clear error")
online = true

p = assert(open()); truncate = true
local r, e = p:make("create:shaft")
check(r == nil and e ~= nil, "a cut-off download is reported, not treated as 'no recipe'")
truncate = false
check(#p:make("create:shaft") > 0, "and works on the next try")

files = {}; diskFull = true
p = assert(open())
check(#p:make("create:shaft") > 0, "a full disk does not stop lookups")
check(p:sync() == nil, "sync reports a full disk")
diskFull = false

-- The pack is replaced on GitHub while a program is running: old files disappear.
files = {}
p = assert(open())
local m = textutils.unserialiseJSON(hostRead("packs/warzone/pack.json"))
local at
for _, n in ipairs(m.items.create.shaft) do if n > 0 then at = n end end
local old = m.files[at][1]
remote["packs/warzone/recipes/" .. old] = false
remote["packs/warzone/recipes/new.json"] = hostRead("packs/warzone/recipes/" .. old)
m.files[at][1], m.rev = "new.json", "changed"
remote["packs/warzone/pack.json"] = textutils.serialiseJSON(m)
check(#(p:make("create:shaft") or {}) > 0, "an update on GitHub is picked up while running")
remote = {}

files = {}
p = assert(open()); assert(p:sync()); online = false
local before = requests
local all = 0
for n = 1, #p.manifest.files do all = all + #assert(p:load(n)).recipes end
check(all == p.manifest.recipes and requests == before, "sync saves every recipe for offline use")
online = true

-- The crafting planner on the real pack.
os = { queueEvent = function() end, pullEvent = function() end }
local planner = assert(load(hostRead("computer/csn/plan.lua"), "@plan.lua", "t", _ENV))()
p = assert(open())
local function plan(key, count, stock)
  local r = assert(planner.plan({ make = function(n, f) return p:make(n, f and "fluid" or "item") end,
    free = function(k) return stock[k] or 0 end,
    can = function(x) return not x.steps and (x.m == "crafting" and x.turtle or x.m == "create:mixing") end }, key, count))
  -- Replay the steps: nothing may be used before it exists.
  local have = {}
  for k, n in pairs(r.use) do assert(n <= (stock[k] or 0), k) have[k] = n end
  if not next(r.missing) then
    for _, s in ipairs(r.steps) do
      for _, i in ipairs(s.ins) do have[i.k] = (have[i.k] or 0) - i.n * s.runs assert(have[i.k] >= 0, "used too early: " .. i.k) end
      for _, o in ipairs(s.outs) do have[o.k] = (have[o.k] or 0) + o.n * s.runs end
    end
    assert((have[key] or 0) >= count)
  end
  return r
end
local r1 = plan("minecraft:chest", 4, { ["minecraft:birch_log"] = 8 })
check(not next(r1.missing) and r1.use["minecraft:birch_log"] == 8, "chests can be planned from birch logs alone")
r1 = plan("minecraft:chest", 4, { ["minecraft:birch_planks"] = 20, ["minecraft:oak_log"] = 9 })
check(not next(r1.missing), "or from a mix of planks and other logs")
r1 = plan("minecraft:chest", 1, {})
local k1 = next(r1.missing)
check(k1 and k1:find("^minecraft:.*log$"), "with nothing in stock an ordinary log is reported missing: " .. tostring(k1))
r1 = plan("minecraft:hopper", 2, { ["minecraft:iron_block"] = 2, ["minecraft:birch_log"] = 4 })
check(not next(r1.missing), "blocks are unpacked when ingots are needed")
r1 = plan("minecraft:iron_block", 1, { ["minecraft:iron_ingot"] = 5 })
check(next(r1.missing) and not r1.tooBig, "ingot <-> block loops end")
r1 = plan("petrochem:distillation_controller", 1, {})
check(next(r1.missing) and not r1.tooBig, "deep recipes with nothing in stock stay manageable")

-- A default computer: 1 MB of disk, smaller than the pack.
files, disk = {}, 1000000
p = assert(open())
local most = 0
for n = 1, #p.manifest.files do assert(p:load(n)) most = math.max(most, used()) end
check(most <= disk - lib.RESERVE and most > 400000, "on a 1 MB computer the saved recipes leave room for the controller")
check(select(2, p:sync()) == "not enough disk space", "sync says when the pack does not fit")
disk = 1e8

-- The installer.
for _, part in ipairs({ "controller", "terminal", "turtle", "machine" }) do
  files = {}
  local get = http.get
  http.get = function(url)
    url = type(url) == "table" and url.url or url
    local s = assert(hostRead(url:match("/Computer%-Craft%-AE/[^/]+/(.+)$")), url)
    if url:find("%.lua$") or url:find("/release%.") then s = s:gsub("\r\n", "\n") end
    return { readAll = function() return s end, close = function() end }
  end
  assert(load(hostRead("computer/install.lua"), "@install", "t", _ENV))(part)
  http.get = get
  assert(files["csn-" .. part .. ".lua"] and load(files["startup/csn.lua"]) and files["startup/csn.lua"]:find("/csn/boot.lua", 1, true))
  assert(files["csn/part"] == part)
  for path, text in pairs(files) do
    assert(not path:find("%.lua$") or load(text, "@" .. path), path)
    if path:find("^csn/new") or path == "csn/switch" then error("left behind: " .. path) end
    for need in text:gmatch('require%("csn%.(%w+)"%)') do
      -- Only a controller has accounts, and only there are these two reached.
      assert(files["csn/" .. need .. ".lua"] or part ~= "controller" and (path == "csn/boot.lua" and need == "accounts" or path == "csn/ui.lua" and need == "secui"), part .. " lacks " .. need) end
  end
end
check(true, "the installer checks the signature of this release and fetches everything each part needs")

-- The recipe pack belongs to the release: what is not in the signed list is not used.
files = { ["csn/release"] = hostRead("release.json") }
local get, bent = http.get, nil
http.get = function(o)
  local path = o.url:match("/Computer%-Craft%-AE/(.+)$")
  local ref, rest = path:match("^([^/]+)/(.+)$")
  assert(ref == "v" .. textutils.unserialiseJSON(files["csn/release"]).version, "not from the release: " .. path)
  local s = assert(hostRead(rest), rest)
  if bent and rest:find(bent, 1, true) then s = s:gsub("1", "2", 1) end
  return { readAll = function() return s end, close = function() end }
end
stored["csn.base"] = nil
local signed = assert(lib.open())
check(signed.signed and #signed:make("create:shaft") > 0, "recipes are taken from the release that is installed, and checked")
files = { ["csn/release"] = files["csn/release"] }
bent = "/recipes/"
local list2, why2 = assert(lib.open()):make("create:shaft")
check((not list2 or #list2 == 0) and tostring(why2):find("signed", 1, true), "a changed recipe file is refused: " .. tostring(why2))
files = { ["csn/release"] = files["csn/release"] }
bent = "pack.json"
local no, why3 = lib.open()
check(not no or not no.manifest, "and so is a changed list: " .. tostring(why3))
http.get, stored["csn.base"] = get, BASE
files = {}

-- A second server.
remote["packs/other/pack.json"] = '{"format":1,"name":"Other","recipes":1,"rev":"x","files":[["a.json",82]],"items":{"minecraft":{"stick":[1]}},"fluids":{}}'
remote["packs/other/recipes/a.json"] = '{"groups":{},"recipes":[{"id":"t","m":"crafting","in":[],"o":[{"i":"minecraft:stick","n":4}]}]}'
remote["packs/other/pack.json"] = remote["packs/other/pack.json"]:gsub("82", tostring(#remote["packs/other/recipes/a.json"]))
check(csn("use", "other"):find("Now using Other"), "csn use switches server")
check(csn("recipe", "stick"):find("4x minecraft:stick") and #lib.open():make("create:shaft") == 0, "and only that server's recipes are used")
check(csn("use", "missing"):find("404") and stored["csn.pack"] == "other", "a wrong pack name keeps the current one")
csn("use", "warzone")
check(csn("find", "brass", "ingot"):find("create:brass_ingot"), "csn find")
check(csn("packs"):find("* warzone", 1, true), "csn packs")
local out = csn("recipe", "create:precision_mechanism"); hostPrint(out)
check(out:find("repeat 5 times") and out:find("80%%"), "csn recipe shows assembly steps and chance")
hostPrint(csn("recipe", "minecraft:chest"))
hostPrint(passed .. " checks passed")
