-- Setting up and changing machines on screen, with mouse, touch or keyboard.
-- Used inside the controller (and its terminals), and by "csn-machine" on its own.
local U = require("csn.util")
local K = require("csn.kinds")
local W = {}
W.__index = W

local ITEMS, FLUIDS = "inventory", "fluid_storage"
local STATIONS = {
  { m = "create:deploying", name = "Deployer", tool = "deployer$", depot = "Which depot is below it?" },
  { m = "create:pressing", name = "Press", depot = "Which depot is below the press?" },
  { m = "create:filling", name = "Spout", tool = "spout$", depot = "Which depot is below it?" },
  { m = "create:cutting", name = "Saw", tool = "saw$", depot = "Onto which depot does it drop its result?" },
}
local PAGES = { block = true, below = true, burners = true, engines = true, gauges = true, relay = true } -- answered by directRows
local HEATS = { "none", "heated", "superheated" }
local MODES = { "DISTIL_FLASH", "DISTIL_ATMOSPHERIC", "DISTIL_VACUUM" }
local SIDES = { "none", "left", "right", "front", "back", "top", "bottom" }

function W.kindName(cfg)
  if cfg.stations then return "depot bench" end
  if cfg.boiler then return "boiler given water" end
  if cfg.supply then return "supplied with " .. U.pretty(cfg.feed or "?") end
  local m = cfg.m or {}
  local k = cfg.direct and K.of(cfg)
  return k and k.name or #m > 0 and table.concat(m, ", "):gsub("create:", "") or "not set up yet"
end

local function listOf(v) return type(v) == "table" and v or v and { v } or {} end
local function copy(v)
  if type(v) ~= "table" then return v end
  local o = {}
  for k, x in pairs(v) do o[k] = copy(x) end
  return o
end
W.copy = copy

--- host: blocks() -> { { name=, types={}, used= other worker or nil } }, call(block, method, ...),
---   run(fn) in the background, save(cfg, by) -> true or nil, reason, close(),
---   computers() -> names of machine computers (controller only), known(item) -> bool or nil.
--- cfg: settings to change, or nil for a new machine. by: the computer that runs it now.
function W.new(host, cfg, by)
  local self = setmetatable({ host = host, cfg = copy(cfg or {}), by = by, page = "kind", query = "", cur = 0,
    seen = {}, wide = 3, high = 3 }, W)
  self.kind = K.of(self.cfg)
  if self.kind then self.page = "review" end
  if self.cfg.grid then self.wide, self.high = #self.cfg.grid[1], #self.cfg.grid end
  return self
end

function W:pages()
  local k = self.kind
  if not k then return { "kind" } end
  if k.bench then return { "kind", "stations", "options", "review" } end
  if k.supply then return { "kind", "engines", "options", "review" } end
  if k.direct then return k.direct.below and { "kind", "block", "below", "options", "review" } or { "kind", "block", "options", "review" } end
  if k.grid then return { "kind", "grid", "output", "options", "review" } end
  return { "kind", "input", "fluidIn", "output", "fluidOut", "options", "review" }
end

function W:go(page) self.page, self.query, self.cur, self.fresh, self.field, self.tested = page, "", 0, true, nil, nil end
function W:move(d)
  if self.page == "burners" or self.page == "gauges" or self.page == "relay" then return self:go("options") end
  if self.adding then self.adding = nil return self:go("stations") end
  local pages = self:pages()
  for i, p in ipairs(pages) do
    if p == self.page then
      local to = pages[i + d]
      if to then self:go(to) elseif d < 0 then self.host.close() end
      return
    end
  end
end

-- ------------------------------------------------------------- checking

--- What is wrong with these settings: errors stop saving, warnings do not.
function W:check()
  local c, errors, warnings, used = self.cfg, {}, {}, {}
  local function bad(s) errors[#errors + 1] = s end
  local here = {}
  for _, b in ipairs(self.host.blocks()) do here[b.name] = b end
  local function block(n)
    if not here[n] then warnings[#warnings + 1] = n .. " is not on the cable right now"
    elseif here[n].used then bad(n .. " is already used by " .. here[n].used) end
  end
  for _, n in ipairs(U.owned(c)) do block(n) end
  if not self.kind then bad("Choose what kind of machine it is") return errors, warnings end
  if self.kind.bench then
    if #(c.stations or {}) == 0 then bad("Add at least one deployer, press, spout or saw") end
    for _, s in ipairs(c.stations or {}) do
      for _, n in ipairs({ s.depot, s.tool }) do
        if used[n] then bad(n .. " is used twice; every tool has its own depot") end
        used[n] = true
      end
      if s.m == "create:cutting" then warnings[#warnings + 1] = "Saws on a bench are new; try one item first" end
    end
  elseif self.kind.supply then
    if not c.input then bad(c.boiler and "Choose the boiler" or "Choose the engines, turbines or tanks to keep filled") end
    if c.demand and not c.gauges then bad("To run it only when needed, choose the gauge that shows its power") end
    if c.demand and not c.relay and not c.boiler then warnings[#warnings + 1] = "Without a relay it runs on until its tank is empty" end
    if not (c.feed or ""):match("^~[%w_.-]+:[%w_./-]+$") then bad("Say which fluid, like petrochem:diesel") end
  elseif self.kind.direct then
    local d = self.kind.direct
    if not c.input then bad(d.ask)
    elseif here[c.input] and not here[c.input].types[1]:find(d.block) then bad(c.input .. " is not the right kind of block") end
    if d.below and not (c.output or c.fluidOut) then bad(d.below[2]) end
    if self.sizes and d.size and self.sizes[c.input or ""] and self.sizes[c.input] ~= d.size then
      bad("It has " .. self.sizes[c.input] .. " slots instead of " .. d.size .. ", so this version of " .. c.input .. " is unknown to CSN")
    end
    if self.kind.mode and not c.mode then bad("Choose the mode set on the machine") end
    if c.heat == "superheated" and not c.burners then warnings[#warnings + 1] = "Superheating needs blaze cakes; a deployer can feed them" end
  else
    if not (c.input or c.fluidIn or c.grid) then bad("Choose where items or fluids go in") end
    if not (c.output or c.fluidOut) then bad("Choose where products come out") end
    if self.kind.grid and self.host.computers and not self.by then bad("Crafters need redstone: choose the computer that runs them") end
    if c.grid and not c.side then bad("Choose the redstone side that starts the crafters") end
    if self.kind.only and not c.only then bad("Say which item this line makes") end
    if self.kind.mode and not c.mode then bad("Choose the distillation mode") end
  end
  if c.only then
    if not c.only:match("^[%w_.-]+:[%w_./-]+$") then bad("'" .. c.only .. "' is not an item ID like create:shaft")
    elseif self.host.known and self.host.known(c.only) == false then warnings[#warnings + 1] = "No recipe is known for " .. c.only end
  end
  if c.side and self.host.computers and not self.by then bad("Redstone needs a machine computer: choose one, or no redstone") end
  return errors, warnings
end

-- Try every block of the machine; moves nothing.
function W:test()
  if self.testing then return end
  self.testing, self.tested = true, {}
  self.host.run(function()
    local out = {}
    self:measure()
    for _, n in ipairs(U.owned(self.cfg)) do
      local what = self:peek(n)
      out[#out + 1] = { n, what or "NO ANSWER", what ~= nil }
    end
    self.testing, self.tested = nil, out
    os.queueEvent("csn_draw")
  end)
end

-- A direct machine is only worked when its slots are laid out as expected.
function W:measure()
  if not self.cfg.direct or not self.cfg.input then return end
  self.sizes = self.sizes or {}
  self.sizes[self.cfg.input] = tonumber((self.host.call(self.cfg.input, "size")))
end

-- What a block holds, in a few words. nil when it does not answer.
function W:peek(name)
  local list, tanks = self.host.call(name, "list"), self.host.call(name, "tanks")
  if type(list) ~= "table" and type(tanks) ~= "table" then
    local signal = self.host.call(name, "getOutput", "top")
    if type(signal) == "boolean" then return signal and "signal on" or "signal off" end
    local _, text = K.gauge(self.host.call, name)
    return text
  end
  local first, n
  for _, s in pairs(type(list) == "table" and list or {}) do first, n = first or U.pretty(s.name), (n or 0) + s.count end
  for _, t in pairs(type(tanks) == "table" and tanks or {}) do
    if t.name and (t.amount or 0) > 0 then first, n = first or U.pretty(t.name), (n or 0) + t.amount end
  end
  return first and U.count(n) .. " " .. first or "empty"
end

-- Keep looking inside the blocks on screen: putting an item in one shows which is which.
function W:watch(names)
  self.watching = names
  if self.looking then return end
  self.looking = true
  self.host.run(function()
    local all = self.watching
    for i = 1, #all, 16 do
      local fns = {}
      for j = i, math.min(i + 15, #all) do fns[#fns + 1] = function() self.seen[all[j]] = self:peek(all[j]) or "no answer" end end
      parallel.waitForAll(table.unpack(fns))
    end
    self.looking = nil
    if self.page == "grid" and self.finding then self:found(all) end
    os.queueEvent("csn_draw")
  end)
end

-- ------------------------------------------------------------- pages

local function matches(text, query)
  text = text:lower()
  for w in query:lower():gmatch("%S+") do if not text:find(w, 1, true) then return false end end
  return true
end

function W:kindRows()
  local rows, more, blocks = {}, {}, self.host.blocks()
  local function choose(k)
    return function()
      if self.kind ~= k then
        local old = self.cfg
        self.kind = k
        self.cfg = { supply = k.supply and true or nil, boiler = k.boiler, feed = k.boiler and "~minecraft:water" or nil, m = k.m and { k.m } or {}, label = old.label, side = old.side, invert = old.invert, stations = k.bench and (old.stations or {}) or nil }
        if k.bench and #self.cfg.stations == 0 then self:suggest(blocks) end
        -- With one free block that fits there is nothing to ask.
        if k.direct then
          local d = k.direct
          local only, under = self:single(blocks, d.block), d.below and self:single(blocks, d.below[1])
          if only and d.below and d.below[3] == "fluid" then
            -- Usually all outputs on the cable belong to the only tower: chosen, but shown first.
            local list = {}
            for _, b in ipairs(blocks) do if not b.used and b.types[1]:find(d.below[1]) then list[#list + 1] = b.name end end
            self:place(only, #list > 1 and list or list[1])
            return self:go("below")
          end
          if only then self:place(only, under) end
          if only and (under or not d.below) then return self:go("review") end
          if only then return self:go("below") end
        end
      end
      self:move(1)
    end
  end
  local known = {}
  for _, k in ipairs(K.list) do
    known[k.m or ""] = true
    local found
    for _, b in ipairs(blocks) do
      for _, p in ipairs(k.look or { k.direct and k.direct.block }) do if not b.used and b.types[1]:find(p) then found = b.name end end
    end
    if matches(k.name .. " " .. (k.m or "") .. " " .. (k.words or ""), self.query) then
      local list = found and rows or more
      list[#list + 1] = { (self.kind == k and "* " or "  ") .. k.name, found and "found on cable" or k.m and k.m:gsub("^create:", "") or "", choose(k), found and colours.lime or nil }
    end
  end
  for _, r in ipairs(more) do rows[#rows + 1] = r end
  -- Machines of other mods: their recipe type can be typed in full.
  if self.query:match("^[%w_.-]+:[%w_./-]+$") and not known[self.query] then
    rows[#rows + 1] = { "  Use recipe type " .. self.query, "", choose({ m = self.query, name = self.query, heat = true }), colours.lightBlue }
  end
  if #rows == 0 then rows[1] = { "Nothing matches" } end
  return rows
end

-- The only free block of this type, if there is just one.
function W:single(blocks, pattern)
  local found
  for _, b in ipairs(blocks) do
    if not b.used and b.types[1]:find(pattern) then
      if found then return nil end
      found = b.name
    end
  end
  return found
end

function W:place(block, out)
  local old = self.cfg
  self.cfg = K.settings(self.kind, block, out or self.kind.direct.below and (old.output or old.fluidOut) or nil)
  for _, f in ipairs({ "label", "side", "invert", "heat", "mode", "only", "batch", "quiet", "burners", "gauges", "nomake" }) do self.cfg[f] = old[f] end
  if old.input then self.cfg.fuel = old.fuel end
end

--- Begin with a machine that was found: only what cannot be known is left to ask.
function W:preset(kind, block)
  self.kind, self.cfg = kind, { m = kind.m and { kind.m } or {}, stations = kind.bench and {} or nil }
  if kind.bench then self:suggest(self.host.blocks()) return self:go("stations") end
  self:place(block)
  self:go(kind.direct.below and "below" or "options")
end

-- With exactly one free deployer and one free depot there is nothing to choose.
function W:suggest(blocks)
  local tools, depots = {}, {}
  for _, b in ipairs(blocks) do
    if not b.used and b.types[1]:find("deployer$") then tools[#tools + 1] = b.name end
    if not b.used and b.types[1]:find("depot$") then depots[#depots + 1] = b.name end
  end
  if #tools == 1 and #depots == 1 then self.cfg.stations = { { m = "create:deploying", tool = tools[1], depot = depots[1] } } end
end

-- Blocks to choose from: likely ones first.
function W:blockRows(kind, like, picked, choose)
  local first, rest, names = {}, {}, {}
  for _, b in ipairs(self.host.blocks()) do
    local fits = false
    for _, t in ipairs(b.types) do if t == kind or type(kind) == "table" and kind[t] then fits = true end end
    if fits and matches(b.name .. " " .. (self.seen[b.name] or ""), self.query) then
      local likely = like and b.types[1]:find(like)
      local list = (picked[b.name] or likely) and first or rest
      list[#list + 1] = { (picked[b.name] and "* " or "  ") .. b.name, b.used and "used by " .. b.used or self.seen[b.name] or "",
        not b.used and function() choose(b.name) end or nil, b.used and colours.grey or picked[b.name] and colours.lime or nil }
      if #names < 48 then names[#names + 1] = b.name end
    end
  end
  self:watch(names)
  -- For a bench only the right kind of block makes sense.
  if self.adding or like and PAGES[self.page] and self.page ~= "engines" then rest = {} end
  for _, r in ipairs(rest) do first[#first + 1] = r end
  if #first == 0 then first[1] = { "None on the cable. Is its modem switched on (red)?", nil, nil, colours.orange } end
  return first
end

function W:addStation(kind)
  self:go("stations")
  self.adding = { kind = kind, s = { m = kind.m } }
end

function W:stationRows()
  local a = self.adding
  if a then
    if a.kind.tool and not a.s.tool then
      return self:blockRows(a.kind.m == "create:filling" and FLUIDS or ITEMS, a.kind.tool, {}, function(n) a.s.tool = n self.query, self.cur, self.fresh = "", 0, true end),
        "Which " .. a.kind.name:lower() .. "?"
    end
    return self:blockRows(ITEMS, "depot$", {}, function(n)
      a.s.depot = n
      table.insert(self.cfg.stations, a.s)
      self.adding = nil
      self:go("stations")
    end), a.kind.depot
  end
  local rows = {}
  for i, s in ipairs(self.cfg.stations) do
    local name = "Station"
    for _, k in ipairs(STATIONS) do if k.m == s.m then name = k.name end end
    rows[#rows + 1] = { name .. " " .. (s.tool or ""):gsub("^.*:", ""), "remove", function() table.remove(self.cfg.stations, i) end, colours.lime }
    rows[#rows + 1] = { (s.m == "create:cutting" and "  drops on " or "  above ") .. s.depot, nil, nil, colours.lightGrey }
  end
  for _, k in ipairs(STATIONS) do rows[#rows + 1] = { "+ Add a " .. k.name:lower(), "", function() self:addStation(k) end, colours.lightBlue } end
  return rows, "Tools two blocks above a depot, air between"
end

function W:gridRows()
  local c = self.cfg
  if self.finding then
    local f = self.finding
    if #f.free < self.wide * self.high then
      return { { "Only " .. #f.free .. " free crafters are on the cable,", nil, nil, colours.red },
        { "but " .. self.wide * self.high .. " are needed. Each needs its own modem.", nil, nil, colours.red } }, "Find the crafters"
    end
    self:watch(f.free)
    return { { "Stop the rotation. Then put ONE item into:" },
      { "row " .. f.y .. " from the top,", nil, nil, colours.yellow }, { "number " .. f.x .. " from the left (seen from the front)", nil, nil, colours.yellow },
      { "" }, { "Cancel", nil, function() self.finding = nil end, colours.orange } }, "Find the crafters"
  end
  local rows = { { "Crafters wide", "-  " .. self.wide .. "  +", function(x, w) self.wide = math.max(1, math.min(9, self.wide + (x and x < w - 3 and -1 or 1))) end },
    { "Crafters high", "-  " .. self.high .. "  +", function(x, w) self.high = math.max(1, math.min(9, self.high + (x and x < w - 3 and -1 or 1))) end },
    { "Find each crafter", "start", function()
      self.finding = { x = 1, y = 1, used = {}, grid = {}, free = {} }
      for _, b in ipairs(self.host.blocks()) do if b.types[1] == "create:mechanical_crafter" and not b.used then table.insert(self.finding.free, b.name) end end
    end, colours.lightBlue } }
  if c.grid then rows[#rows + 1] = { "Known: " .. #c.grid[1] .. " wide, " .. #c.grid .. " high", nil, nil, colours.lime } end
  return rows, "The wall of crafters"
end

-- An item appeared in a crafter: that is the one we asked for.
function W:found(names)
  local f = self.finding
  for _, n in ipairs(names) do
    if not f.used[n] and self.seen[n] ~= "empty" and self.seen[n] ~= "no answer" then
      f.used[n] = true
      f.grid[f.y] = f.grid[f.y] or {}
      f.grid[f.y][f.x] = n
      f.x = f.x + 1
      if f.x > self.wide then f.x, f.y = 1, f.y + 1 end
      if f.y > self.high then self.cfg.grid, self.finding = f.grid, nil end
      return
    end
  end
end

function W:directRows()
  local d, c, page = self.kind.direct, self.cfg, self.page
  local function several(field, n, picked)
    local list = {}
    for _, x in ipairs(listOf(c[field])) do if x ~= n then list[#list + 1] = x end end
    if not picked[n] then list[#list + 1] = n end
    c[field] = #list > 1 and list or list[1]
  end
  local function chosen(v) local t = {} for _, n in ipairs(listOf(v)) do t[n] = true end return t end
  if page == "block" then
    return self:blockRows(d.size and ITEMS or FLUIDS, d.block, chosen(c.input), function(n) self:place(n) self:move(1) end), d.ask
  elseif page == "below" then
    local fluid = d.below[3] == "fluid"
    local field = fluid and "fluidOut" or "output"
    local picked = chosen(c[field])
    return self:blockRows(fluid and FLUIDS or ITEMS, d.below[1], picked, function(n)
      if fluid then return several(field, n, picked) end
      c[field] = n
      self:move(1)
    end), d.below[2]
  end
  if page == "engines" then
    local picked = chosen(c.input)
    return self:blockRows(FLUIDS, self.kind.boiler and "fluid_tank$" or "engine$", picked, function(n)
      several("input", n, picked)
      for _, b in ipairs(self.host.blocks()) do
        for p, burns in pairs(self.kind.supply) do if b.name == n and b.types[1]:find(p) then c.feed = c.feed or "~" .. burns[1] end end
      end
    end), self.kind.boiler and "Which tank is the boiler?" or "What to keep filled (one or more)"
  elseif page == "relay" then
    return self:blockRows("redstone_relay", nil, { [c.relay or ""] = true }, function(n) c.relay = c.relay ~= n and n or nil end),
      "Redstone Relay touching the engine or clutch"
  elseif page == "gauges" then
    local picked = chosen(c.gauges)
    return self:blockRows(K.GAUGES, nil, picked, function(n) several("gauges", n, picked) c.gauges = c.gauges and listOf(c.gauges) end),
      c.supply and "Which gauge shows its power?" or "Work only while these show power"
  end
  local picked = chosen(c.burners)
  return self:blockRows(ITEMS, "deployer$", picked, function(n)
    several("burners", n, picked)
    c.burners = c.burners and listOf(c.burners)
    if c.burners and self.kind.heat then c.heat = c.heat or "heated" end
    c.fuel = c.burners and (c.fuel or K.FUELS[1]) or d and d.fuel and c.fuel or nil
  end), "Deployers that point at a blaze burner"
end

local PLACES = {
  input = { "Where do ITEMS go in?", ITEMS }, fluidIn = { "Where do FLUIDS go in?", FLUIDS },
  output = { "Where do ITEMS come out?", ITEMS, true }, fluidOut = { "Where do FLUIDS come out?", FLUIDS, true },
}
function W:placeRows()
  local p, c = PLACES[self.page], self.cfg
  local picked = {}
  for _, n in ipairs(listOf(c[self.page])) do picked[n] = true end
  local rows = self:blockRows(p[2], nil, picked, function(n)
    if not p[3] then
      c[self.page] = c[self.page] ~= n and n or nil
      if c[self.page] then self:move(1) end
      return
    end
    local list = {}
    for _, x in ipairs(listOf(c[self.page])) do if x ~= n then list[#list + 1] = x end end
    if not picked[n] then list[#list + 1] = n end
    c[self.page] = #list > 1 and list or list[1]
  end)
  return rows, p[1] .. (p[3] and " (one or more)" or "")
end

local function after(list, now)
  for i, v in ipairs(list) do if v == now then return list[i % #list + 1] end end
  return list[1]
end

function W:optionRows()
  local c, k, rows = self.cfg, self.kind, {}
  local function text(label, field, number)
    local on = self.field and self.field.name == field
    local now = tostring(c[field] or ""):gsub("^~", "")
    rows[#rows + 1] = { label, on and (self.field.text .. "_") or now ~= "" and now or "-", function()
      self:finishField()
      self.field = { name = field, number = number, text = now }
    end, on and colours.yellow or nil }
  end
  text("Name on screen", "label")
  if self.host.computers then
    rows[#rows + 1] = { "Run by", self.by or "this controller", function()
      local list = { false }
      for _, n in ipairs(self.host.computers()) do list[#list + 1] = n end
      self.by = after(list, self.by or false) or nil
    end }
  end
  if self.by or not self.host.computers then
    rows[#rows + 1] = { k.grid and "Redstone pulse on side" or "Redstone side", c.side or "none", function()
      c.side = after(SIDES, c.side or "none")
      if c.side == "none" then c.side, c.invert = nil, nil end
    end }
    if c.side and not k.grid then
      rows[#rows + 1] = { "Redstone", c.invert and "STOPS it (clutch)" or "runs it", function() c.invert = not c.invert or nil end }
    end
  end
  if k.heat then
    rows[#rows + 1] = { "Heat", c.heat or "none", function() c.heat = after(HEATS, c.heat or "none") if c.heat == "none" then c.heat = nil end end }
  end
  if k.heat or k.direct and k.direct.burner then
    rows[#rows + 1] = { "Burners fed by", c.burners and #c.burners .. " deployer(s)" or "nobody", function() self:go("burners") end }
  end
  if c.burners or k.direct and k.direct.fuel then
    rows[#rows + 1] = { "Fuel", c.fuel and U.pretty(c.fuel) or "I fill it myself", function()
      local list = { false }
      for _, f in ipairs(K.FUELS) do list[#list + 1] = f end
      c.fuel = after(list, c.fuel or false) or nil
    end }
    text("Other fuel (item ID)", "fuel")
  end
  if k.supply then
    rows[#rows + 1] = { "Fluid", c.feed and U.pretty(c.feed) or "-", function()
      local list, types = {}, {}
      for _, b in ipairs(self.host.blocks()) do types[b.name] = b.types[1] end
      for _, n in ipairs(listOf(c.input)) do for p, burns in pairs(k.supply) do
        if (types[n] or ""):find(p) then for _, f in ipairs(burns) do list[#list + 1] = "~" .. f end end
      end end
      if #list > 0 then c.feed = after(list, c.feed) end
    end }
    text("Other fluid (ID)", "feed")
    if k.boiler then text("Boiler level (1 to 18)", "level", true)
    else text("Keep filled to (mB)", "keep", true) end
    rows[#rows + 1] = { "Runs", c.demand and "when needed" or "always", function() c.demand = not c.demand or nil end }
    rows[#rows + 1] = { "Its power shown by", c.gauges and #c.gauges .. " gauge(s)" or "nothing", function() self:go("gauges") end }
    if not k.boiler then
      rows[#rows + 1] = { "Switched by relay", c.relay or "none", function() self:go("relay") end }
      if c.relay then rows[#rows + 1] = { "Redstone signal", c.starts and "starts it" or "stops it", function() c.starts = not c.starts or nil end } end
    end
  end
  if k.supply or k.direct and (k.direct.fuel or k.direct.aux) or c.burners then
    rows[#rows + 1] = { "Make more when it runs out", c.nomake and "no" or "yes", function() c.nomake = not c.nomake or nil end }
  end
  if not k.supply then
    rows[#rows + 1] = { "Power shown by", c.gauges and #c.gauges .. " gauge(s)" or "nothing", function() self:go("gauges") end }
  end
  if k.mode then
    rows[#rows + 1] = { "Mode set on the machine", c.mode and c.mode:gsub("DISTIL_", ""):lower() or "-", function() c.mode = after(MODES, c.mode) end }
  end
  if not k.supply then text("Only makes this item", "only") end
  if not k.grid and not k.bench and not k.supply then text("Most recipes at once", "batch", true) end
  if not k.bench and not k.supply then text("Done after seconds of silence", "quiet", true) end
  return rows, "Options"
end

function W:finishField()
  local f = self.field
  self.field = nil
  if not f then return end
  local v = f.text:gsub("^%s+", ""):gsub("%s+$", "")
  if f.number then v = tonumber(v) v = v and v >= 1 and math.min(f.name == "keep" and 64000 or f.name == "level" and 18 or 3600, math.floor(v)) or nil end
  if f.name == "feed" and v ~= "" then v = "~" .. v:gsub("^~", "") end
  self.cfg[f.name] = v ~= "" and v or nil
end

function W:reviewRows()
  local c, rows = self.cfg, {}
  local errors, warnings = self:check()
  -- Long messages go over several lines: they matter most on small screens.
  local function tell(mark, s, colour)
    local line = mark
    for word in s:gmatch("%S+") do
      if #line + #word + 2 > (self.w or 50) and #line > 2 then rows[#rows + 1] = { line, nil, nil, colour } line = " " end
      line = line .. " " .. word
    end
    rows[#rows + 1] = { line, nil, nil, colour }
  end
  for _, e in ipairs(errors) do tell("!", e, colours.red) end
  for _, e in ipairs(warnings) do tell("?", e, colours.orange) end
  if #errors == 0 then rows[#rows + 1] = { "[ Save ]", self.saving and "saving..." or "", function() self:save() end, colours.lime } end
  rows[#rows + 1] = { "[ Test the connections ]", self.testing and "testing..." or "", function() self:test() end, colours.lightBlue }
  for _, t in ipairs(self.tested or {}) do rows[#rows + 1] = { "  " .. t[1], t[2], nil, t[3] and colours.lime or colours.red } end
  rows[#rows + 1] = { "Kind", self.kind and self.kind.name or "-", function() self:go("kind") end }
  for _, s in ipairs(c.stations or {}) do
    rows[#rows + 1] = { "  " .. s.m:gsub("^create:", ""), (s.tool and s.tool:gsub("^.*:", "") .. " > " or "") .. s.depot:gsub("^.*:", ""), function() self:go("stations") end }
  end
  if c.grid then rows[#rows + 1] = { "Crafters", #c.grid[1] .. " x " .. #c.grid, function() self:go("grid") end } end
  for _, p in ipairs({ { "input", "Items in" }, { "fluidIn", "Fluids in" }, { "output", "Items out" }, { "fluidOut", "Fluids out" } }) do
    if not c.stations and not c.direct and not c.supply and not (c.grid and p[1]:find("[iI]n")) then
      local l = listOf(c[p[1]])
      rows[#rows + 1] = { p[2], #l > 1 and #l .. " blocks" or l[1] or "-", function() self:go(p[1]) end }
    end
  end
  if c.direct then
    rows[#rows + 1] = { "Block", c.input, function() self:go("block") end }
    for _, n in ipairs(self.kind.direct.below and listOf(c.output or c.fluidOut) or {}) do rows[#rows + 1] = { "Products from", n, function() self:go("below") end } end
  end
  for _, n in ipairs(c.supply and listOf(c.input) or {}) do rows[#rows + 1] = { c.boiler and "Gives water to" or "Keeps filled", n, function() self:go("engines") end } end
  if c.feed then rows[#rows + 1] = { "With", U.pretty(c.feed) .. ", " .. (c.keep or 1000) .. " mB", function() self:go("options") end } end
  for _, n in ipairs(c.gauges or {}) do rows[#rows + 1] = { "Power shown by", n, function() self:go("options") end } end
  for _, n in ipairs(c.burners or {}) do rows[#rows + 1] = { "Burner fed by", n, function() self:go("options") end } end
  if c.fuel then rows[#rows + 1] = { "Fuel", U.pretty(c.fuel), function() self:go("options") end } end
  for _, p in ipairs({ { "label", "Name" }, { "heat", "Heat" }, { "mode", "Mode" }, { "only", "Only makes" }, { "batch", "At once" }, { "side", "Redstone" } }) do
    if c[p[1]] then rows[#rows + 1] = { p[2], tostring(c[p[1]]), function() self:go("options") end } end
  end
  if self.host.computers then rows[#rows + 1] = { "Run by", self.by or "this controller", function() self:go("options") end } end
  return rows, "Check and save"
end

function W:save()
  if self.saving or #self:check() > 0 then return end
  self.saving, self.problem = true, nil
  self.host.run(function()
    self:measure()
    if #self:check() > 0 then self.saving = nil os.queueEvent("csn_draw") return end
    local ok, err = self.host.save(copy(self.cfg), self.by)
    self.saving = nil
    if ok then self.host.close() else self.problem = tostring(err) end
    os.queueEvent("csn_draw")
  end)
end

-- ------------------------------------------------------------- screen and keys

function W:rows()
  if self.page == "kind" then return self:kindRows(), "What is this machine?" end
  if self.page == "stations" then return self:stationRows() end
  if PAGES[self.page] then return self:directRows() end
  if self.page == "grid" then return self:gridRows() end
  if self.page == "options" then return self:optionRows() end
  if self.page == "review" then return self:reviewRows() end
  return self:placeRows()
end
function W:searchable() return self.page == "kind" or PLACES[self.page] or PAGES[self.page] or self.page == "stations" and self.adding end

function W:draw(ui, top, bottom)
  if self.fresh then ui.scroll, self.fresh = 0, nil end
  self.w = ui.w
  local rows, title = self:rows()
  self.shown = rows
  local pages, at = self:pages(), 1
  for i, p in ipairs(pages) do if p == self.page then at = i end end
  ui:text(1, top, (at .. "/" .. #pages .. " " .. title):sub(1, ui.w), colours.yellow)
  local list = { { " Cancel ", function() self.host.close() end, colours.red }, { " Back ", function() self:move(-1) end, colours.grey } }
  if at < #pages and not self.adding then list[3] = { " Next ", function() self:finishField() self:move(1) end, colours.green }
  elseif self.page == "review" and #self:check() == 0 then list[3] = { " Save ", function() self:save() end, colours.green } end
  local y = ui:buttons(top + 1, list) + 1
  if self:searchable() or self.field then
    ui:row(y, self.field and "Type, then press Enter" or "Find: " .. self.query .. "_", self.query ~= "" and "[x]" or "", function(x)
      if x > ui.w - 3 then self.query = "" else ui.typing = not ui.typing end
    end, colours.yellow)
    y = y + 1
  end
  if self.problem then ui:text(1, y, self.problem:sub(1, ui.w), colours.red) y = y + 1 end
  local shown = {}
  for i, r in ipairs(rows) do
    shown[i] = { (i == self.cur and ">" or " ") .. r[1], r[2], r[3] and function(x)
      if not self.field or self.page ~= "options" then self.field = nil end
      self.cur = i
      r[3](x, ui.w)
      if self.field and ui.name then ui.typing = true end
    end, r[4] }
  end
  -- Keep the row chosen with the arrow keys in sight.
  local page = bottom - y + 1
  if self.follow then
    ui.scroll = math.max(self.cur - page, math.min(ui.scroll, self.cur - 1))
    self.follow = nil
  end
  ui:list(y, bottom, shown)
end

function W:type(ch)
  if self.field then self.field.text = (self.field.text .. ch):sub(1, 64)
  elseif self:searchable() then self.query, self.cur, self.fresh = (self.query .. ch):sub(1, 40), 0, true end
end
function W:erase()
  if self.field then self.field.text = self.field.text:sub(1, -2)
  elseif self:searchable() then self.query, self.fresh = self.query:sub(1, -2), true end
end

--- Arrow keys choose a row, Enter uses it, Tab goes on. Returns true when the key was used.
function W:key(k)
  local rows = self.shown or {}
  local function step(d)
    local i = self.cur
    repeat i = i + d until i < 1 or i > #rows or rows[i][3]
    if rows[i] then self.cur, self.follow = i, true end
  end
  if k == keys.down then step(1)
  elseif k == keys.up then step(-1)
  elseif k == keys.enter then
    if self.field then return self:finishField() or true end
    if self.cur == 0 then step(1) end
    if rows[self.cur] and rows[self.cur][3] then rows[self.cur][3](nil, 0) end
  elseif k == keys.tab then
    self:finishField()
    if self.page ~= "review" then self:move(1) end
  else return false end
  return true
end

return W
