-- Small helpers shared by every CSN program.
local U = { VERSION = "0.7.3-alpha" }

-- What U.load found out about sealed files: { [path] = true (as it was left) false (changed) or "none" };
-- and which ones this program has sealed itself.
U.seals, U.sealed = {}, {}
local function hash(text) local C = require("csn.crypt") return C.hex(C.sha256(text)) end

--- Save a table so that a crash at any moment leaves either the old or the new version.
--- seal: add a hash, so that a change made by hand is noticed. It keeps nobody from making one.
function U.save(path, value, seal)
  local text = textutils.serialise(value, { compact = true, allow_repetitions = true })
  if seal then text = text .. "\n--sha256 " .. hash(text) end -- a comment: older versions read it as well
  local tmp = path .. ".new"
  local ok, err = pcall(function()
    fs.makeDir(fs.getDir(path))
    local f = assert(fs.open(tmp, "w"))
    local wrote, why = pcall(f.write, text)
    f.close()
    if not wrote then error(why, 0) end
    if fs.exists(path) then fs.delete(path) end
    fs.move(tmp, path)
  end)
  if ok and seal then U.sealed[path] = true end
  return ok, err
end

local function read(path)
  if not fs.exists(path) then return nil end
  local f = fs.open(path, "r")
  if not f then return nil end
  local text = f.readAll()
  f.close()
  local value = textutils.unserialise(text or "")
  local body, seal = (text or ""):match("^(.*)\n%-%-sha256 (%x+)%s*$")
  U.seals[path] = not seal and "none" or hash(body) == seal
  return type(value) == "table" and value or nil
end

--- Load a table written by U.save. Second result is true when a file existed but was unusable.
function U.load(path)
  local value = read(path) or read(path .. ".new")
  if value then return value end
  return nil, fs.exists(path)
end

--- The wired modem everything is connected through.
function U.wiredModem()
  local best, count
  for _, name in ipairs(peripheral.getNames()) do
    if peripheral.hasType(name, "modem") and not peripheral.call(name, "isWireless") then
      local n = #peripheral.call(name, "getNamesRemote")
      if not best or n > count then best, count = name, n end
    end
  end
  return best and peripheral.wrap(best), best
end

--- All blocks a machine uses. inputs = false leaves only the ones products come out of.
function U.blocks(c, inputs)
  local seen, out = {}, {}
  local function add(v)
    if type(v) == "table" then for _, x in ipairs(v) do add(x) end
    elseif v and not seen[v] then seen[v] = true out[#out + 1] = v end
  end
  add(c.output or false) add(c.fluidOut or false)
  -- A bench is worked on directly: depots and tools are both way in and way out.
  for _, s in ipairs(c.stations or {}) do add(s.depot) add(s.tool or false) end
  if inputs ~= false then add(c.input or false) add(c.fluidIn or false) end
  return out
end

--- Every block that belongs to a machine and to nothing else.
function U.owned(c)
  local out = U.blocks(c)
  for _, list in ipairs({ U.crafters(c), c.burners or {}, { c.relay } }) do for _, n in ipairs(list) do out[#out + 1] = n end end
  return out
end

--- Mechanical crafters: items go in but can never be pulled back out.
function U.crafters(c)
  local out = {}
  for _, row in ipairs(c.grid or {}) do for _, n in ipairs(row) do out[#out + 1] = n end end
  return out
end

function U.copy(v)
  if type(v) ~= "table" then return v end
  local o = {}
  for k, x in pairs(v) do o[k] = U.copy(x) end
  return o
end

-- What a machine's settings may contain. Everything else is left out.
local NAMES, FLAG, NUMBER, TEXT = "names", "boolean", "number", "string"
local KNOWN = { m = "list", input = NAMES, output = NAMES, fluidIn = NAMES, fluidOut = NAMES, heat = TEXT, mode = TEXT, only = TEXT, label = TEXT, side = TEXT,
  fuel = TEXT, feed = TEXT, relay = TEXT, batch = NUMBER, keep = NUMBER, level = NUMBER, direct = FLAG, supply = FLAG, demand = FLAG, invert = FLAG, nomake = FLAG, starts = FLAG,
  boiler = FLAG, quiet = NUMBER, gauges = "list", burners = "list", stations = "stations", grid = "grid" }
local function str(v) return type(v) == "string" and #v > 0 and #v <= 120 and not v:find("%c") end
local function list(v, most)
  if type(v) ~= "table" then return nil end
  local out, n = {}, 0
  for _ in pairs(v) do n = n + 1 end
  if n > most then return nil end
  for i = 1, n do if not str(v[i]) then return nil end out[i] = v[i] end
  return out
end
--- Settings of a machine that came from somewhere else, checked field by field. nil if they are no good.
function U.tidyCfg(c)
  if type(c) ~= "table" then return nil end
  local out = {}
  for k, kind in pairs(KNOWN) do
    local v = c[k]
    if v ~= nil then
      if kind == "list" then v = list(v, 60)
      elseif kind == NAMES then if type(v) == "table" then v = list(v, 60) elseif not str(v) then v = nil end
      elseif kind == TEXT then if not str(v) then v = nil end
      elseif kind == NUMBER then if type(v) ~= "number" or not (v >= 0 and v <= 1e9) then v = nil end
      elseif kind == "grid" then
        local g = type(v) == "table" and #v > 0 and #v <= 16 and {} or nil
        for y, row in ipairs(g and v or {}) do row = list(row, 16) if not row then g = nil break end g[y] = row end
        v = g
      elseif kind == "stations" then
        local s = type(v) == "table" and #v > 0 and #v <= 30 and {} or nil
        for i, x in ipairs(s and v or {}) do
          if type(x) ~= "table" or not str(x.m) or not str(x.depot) or x.tool ~= nil and not str(x.tool) then s = nil break end
          s[i] = { m = x.m, depot = x.depot, tool = x.tool }
        end
        v = s
      elseif type(v) ~= kind then v = nil end
      if v == nil then return nil end
      out[k] = v
    end
  end
  if not out.m then return nil end
  return out
end

function U.sorted(t)
  local names = {}
  for n in pairs(t) do names[#names + 1] = n end
  table.sort(names)
  return names
end

--- "minecraft:oak_log" -> "Oak Log"
function U.pretty(key)
  local name = key:gsub("^~", ""):gsub("#.*$", ""):gsub("^[^:]+:", "")
  return (name:gsub("_", " "):gsub("(%w)([%w']*)", function(a, b) return a:upper() .. b end))
end

function U.count(n)
  if n < 0 then return "-" .. U.count(-n) end
  if n >= 1e6 then return ("%.1fM"):format(n / 1e6) end
  if n >= 1e4 then return ("%.1fk"):format(n / 1e3) end
  return tostring(math.floor(n))
end

return U
