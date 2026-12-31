-- Several cables on one controller. CC:Tweaked keeps cables apart by itself: a computer reaches only
-- what is on a cable its own modem touches, and pushItems works only within one cable. So whoever gets
-- at one cable gets at that cable and nothing else, as long as the cables do not touch anywhere.
-- What each modem is for is written down and never guessed again: a cable outside with many blocks on
-- it must not be taken for the storage.
--   main    storage, machines, turtles: the private cable
--   work    machines and gauges kept apart (refinery, power). Goods cross only through a link: a
--           chest or tank with a modem of each cable on it
--   public  terminals for other people. Nothing on it is ever used, only spoken to
--   off     not used; also every modem nobody has decided about yet
local U = require("csn.util")
local N = {}
N.__index = N
N.USES = { main = "storage and machines", work = "machines apart", public = "terminals only", off = "not used" }

local function wired()
  local out = {}
  for _, n in ipairs(peripheral.getNames()) do
    if peripheral.hasType(n, "modem") and not peripheral.call(n, "isWireless") then out[#out + 1] = n end
  end
  return out
end

--- Returns the cables, or nil and what is wrong.
function N.new(cfg, save)
  cfg.nets = cfg.nets or {}
  local c = cfg.nets
  c.use, c.links = c.use or {}, c.links or {}
  local self = setmetatable({ cfg = c, save = save, list = {}, at = {} }, N)
  local sides = wired()
  if #sides == 0 then return nil, "Place a wired modem next to this computer and connect your chests" end
  local here = {}
  for _, s in ipairs(sides) do here[s] = true end
  if not c.main then
    c.main = select(2, U.wiredModem())
    save()
  elseif not here[c.main] then
    -- With one modem and nothing decided, it was simply moved to another side.
    if #sides == 1 and not next(c.use) then c.main = sides[1] save()
    else self.missing = c.main end
  end
  for _, s in ipairs(sides) do
    local use = s == c.main and "main" or c.use[s] or "off"
    self.list[#self.list + 1] = { side = s, modem = peripheral.wrap(s), use = use, new = use == "off" and not c.use[s] or nil }
    if use == "work" then self.many = true end
  end
  self.main = self:side(c.main)
  if not self.main then
    -- The storage cable is gone, but others are there. None of them may take its place.
    local function none() return nil end
    self.main = { side = c.main, use = "main", gone = true, modem = { getNamesRemote = function() return {} end, getTypeRemote = none, hasTypeRemote = none,
      isPresentRemote = function() return false end, getNameLocal = none, isWireless = function() return false end,
      callRemote = function() error("the storage modem is missing", 0) end, open = none, close = none, transmit = none } }
    table.insert(self.list, 1, self.main)
  end
  self.modem = self.many and self:joint() or self.main.modem
  return self
end

function N:side(side) for _, n in ipairs(self.list) do if n.side == side then return n end end end
--- Cables with computers on them that CSN talks to.
function N:spoken()
  local out = {}
  for _, n in ipairs(self.list) do if n.use ~= "off" then out[#out + 1] = n end end
  return out
end

-- The storage cable and the work cables, used like one modem. Each name belongs to one cable.
function N:joint()
  local parts, at = { self.main }, self.at
  for _, n in ipairs(self.list) do if n.use == "work" then parts[#parts + 1] = n end end
  local function find(name)
    local n = at[name]
    if n and n.modem.isPresentRemote(name) then return n.modem end
    for _, p in ipairs(parts) do if p.modem.isPresentRemote(name) then at[name] = p return p.modem end end
  end
  local m = {}
  function m.getNamesRemote()
    local out, seen = {}, {}
    for _, p in ipairs(parts) do
      for _, name in ipairs(p.modem.getNamesRemote()) do
        if not seen[name] then seen[name], at[name] = true, p out[#out + 1] = name end
      end
    end
    return out
  end
  function m.isPresentRemote(name) return find(name) ~= nil end
  function m.getTypeRemote(name) local x = find(name) if x then return x.getTypeRemote(name) end end
  function m.hasTypeRemote(name, t) local x = find(name) if x then return x.hasTypeRemote(name, t) end end
  function m.callRemote(name, ...) local x = find(name) if not x then error("No such peripheral", 0) end return x.callRemote(name, ...) end
  return m
end

--- The side of the cable a block is on, also while it is unloaded.
function N:of(name)
  if not self.many then return self.main.side end
  if not self.at[name] then self.modem.isPresentRemote(name) end
  for _, l in ipairs(self.cfg.links) do if l.b == name then return l.net end end
  return self.at[name] and self.at[name].side or self.main.side
end
--- Is this block on a cable the storage is not on?
function N:far(name) return self.many and self:of(name) ~= self.main.side or false end

--- Chests and tanks that touch the storage cable (a) and this work cable (b).
function N:links(side)
  local out = {}
  for _, l in ipairs(self.cfg.links) do if l.net == side then out[#out + 1] = l end end
  return out
end

--- Everything this computer may use: what is on a public cable is not.
function N:peripherals()
  local no, out = {}, {}
  for _, n in ipairs(self.list) do
    if n.use == "public" or n.use == "off" then for _, x in ipairs(n.modem.getNamesRemote()) do no[x] = true end end
  end
  for _, x in ipairs(self.main.modem.getNamesRemote()) do no[x] = nil end
  for _, x in ipairs(peripheral.getNames()) do if not no[x] then out[#out + 1] = x end end
  return out
end

--- Two cables that should be apart have been connected somewhere. heard: links.lua received its own
--- words from another cable.
function N:joined(heard)
  local out, of = {}, {}
  for _, n in ipairs(self.list) do
    if n.use ~= "off" and not n.gone then
      for _, name in ipairs(n.modem.getNamesRemote()) do
        local o = of[name]
        if o and o ~= n then out[o.side .. " and " .. n.side] = { o, n } end
        of[name] = of[name] or n
      end
    end
  end
  for pair, two in pairs(heard or {}) do
    if os.clock() - two.at < 60 then out[pair] = { self:side(two[1]), self:side(two[2]) } end
  end
  return out
end

--- What is wrong with the cables, worst first: { text, serious }
function N:problems(heard)
  local out = {}
  if self.missing then out[#out + 1] = { "The storage modem on the " .. self.missing .. " side is gone. Put it back, or choose another: Security, Networks", true } end
  for _, pair in ipairs(U.sorted(self:joined(heard))) do
    out[#out + 1] = { "The cables on " .. pair .. " are CONNECTED somewhere. They must not touch: see Security, Networks", true }
  end
  for _, n in ipairs(self.list) do
    if n.use == "public" and n.modem.getNameLocal() then
      out[#out + 1] = { "Right-click the modem on the " .. n.side .. " side until it is dark: while it is red, anybody on that cable can switch this controller off", true }
    end
    if n.new then out[#out + 1] = { "There is another wired modem on the " .. n.side .. " side. Say what it is for: Security, Networks" } end
  end
  return out
end

return N
