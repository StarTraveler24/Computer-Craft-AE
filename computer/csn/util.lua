-- Small helpers shared by every CSN program.
local U = { VERSION = "0.5.2-alpha" }

--- Save a table so that a crash at any moment leaves either the old or the new version.
function U.save(path, value)
  local text = textutils.serialise(value, { compact = true, allow_repetitions = true })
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
  return ok, err
end

local function read(path)
  if not fs.exists(path) then return nil end
  local f = fs.open(path, "r")
  if not f then return nil end
  local text = f.readAll()
  f.close()
  local value = textutils.unserialise(text or "")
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
