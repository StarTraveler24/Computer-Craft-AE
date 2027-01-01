-- The touch terminal. One copy runs for the computer, one for each advanced monitor and one
-- for each terminal computer on the cable (those only show what is drawn here).
local U = require("csn.util")
local recipeLib = require("csn.recipes")
local Wizard = require("csn.wizard")
local Kinds = require("csn.kinds")
local Stats = require("csn.stats")
local C = require("csn.crypt")
local paint = require("csn.client").paint
local UI = {}
UI.__index = UI

-- What is used every day is a tab; everything else is behind "More".
local TABS = { "Items", "Jobs", "Stock", "Machines", "More" }
local PAGES = { { "Storage", "what each chest and tank is for" }, { "Setup", "first steps, recipes, restart" }, { "Network", "problems and what happened" },
  { "Stats", "what was made and used" }, { "Refinery", "fuels, towers, engines" }, { "Security", "people, devices, limits, backups" } }
local UNDER = {}
for _, p in ipairs(PAGES) do UNDER[p[1]] = true end
local SHOW = { all = "stored", stored = "craftable", craftable = "all" }
local SORT = { amount = "name", name = "mod", mod = "amount" }
local sorted = U.sorted
local KEYS = { "1234567890", "qwertyuiop", "asdfghjkl_", "zxcvbnm :" }

--- core: { store, jobs, recipes, workers, run(fn), status() }
--- place: where this screen is, see guard.lua. Every change goes through core.guard:act.
function UI.new(core, screen, name, place)
  -- A machine computer uses only the set-up pages and has nobody to log in.
  if place and not UI.welcome then require("csn.secui")(UI) end
  if name and screen.setTextScale then screen.setTextScale(core.store.cfg.scale or 0.5) end
  return setmetatable({ core = core, screen = screen, name = name, place = place, tab = "Items", query = "", scroll = 0, amount = 1, view = "all", sort = "amount" }, UI)
end

function UI:text(x, y, text, fg, bg)
  if y < 1 or y > self.h then return end
  self.win.setCursorPos(x, y)
  self.win.setTextColour(fg or colours.white)
  self.win.setBackgroundColour(bg or colours.black)
  self.win.write(text)
end

function UI:button(x, y, text, fn, fg, bg)
  self:text(x, y, text, fg or colours.white, bg or colours.blue)
  self.hits[#self.hits + 1] = { x1 = x, x2 = x + #text - 1, y = y, fn = fn }
  return x + #text + 1
end

--- A row of buttons that wraps on narrow screens: { text, fn, colour }. Returns the last line used.
function UI:buttons(y, list)
  local x = 1
  for _, b in ipairs(list) do
    if x > 1 and x + #b[1] - 1 > self.w then x, y = 1, y + 1 end
    x = self:button(x, y, b[1], b[2], nil, b[3])
  end
  return y
end

local function clip(s, n) return #s > n and s:sub(1, math.max(0, n - 1)) .. "~" or s end

-- A row of the list: label on the left, value on the right, the whole width clickable.
function UI:row(y, left, right, fn, fg)
  local w = self.w
  right = right or ""
  left = clip(left, w - #right - 1)
  local line = left .. (" "):rep(w - #left - #right) .. right
  self:text(1, y, line, fg)
  if fn then self.hits[#self.hits + 1] = { x1 = 1, x2 = w, y = y, fn = fn } end
end

--- count: how many rows there are, when only those on the screen have been made.
function UI:list(top, bottom, rows, count)
  count = count or #rows
  self.page = bottom - top + 1
  self.scroll = math.max(0, math.min(self.scroll, count - self.page))
  for i = 1, self.page do
    local r = rows[i + self.scroll]
    if r then self:row(top + i - 1, r[1], r[2], r[3], r[4]) end
  end
  if count > self.page then
    self.more = ("%d-%d of %d"):format(self.scroll + 1, math.min(count, self.scroll + self.page), count)
  end
end

local names = {}
local function nameOf(k)
  if not names[k] then names[k] = U.pretty(k) end
  return names[k]
end
-- Every word must be in the name or the ID; "@create" means the mod.
local function wordsMatch(k, query)
  if query == "" then return true end
  local text = k .. " " .. nameOf(k):lower()
  for w in query:lower():gmatch("%S+") do
    if w:sub(1, 1) == "@" then
      if not k:match("^~?([^:]*)"):find(w:sub(2), 1, true) then return false end
    elseif not text:find(w, 1, true) then return false end
  end
  return true
end

function UI:open(key) self.sel, self.amount, self.plan, self.how, self.typing, self.from, self.scroll, self.options = key, 1, nil, nil, false, self.scroll, 0, false end

function UI:say(text) self.message, self.messageAt = text, os.clock() end

-- Slow work runs outside the screen loop so the terminal never freezes.
function UI:work(text, fn)
  if self.working then return end
  self.working = true
  self:say(text)
  self.core.run(function()
    local ok, err = pcall(fn)
    self.working = false
    if not ok then self:say(tostring(err)) end
    os.queueEvent("csn_draw")
  end)
end

-- Everything that can be made, by ID. The list is long, so all screens share one.
local function craftables(recipes)
  if recipes.allFor ~= recipes.manifest then
    local all = {}
    for _, h in ipairs(recipes:search("")) do
      if not h.id:find("@", 1, true) then all[#all + 1] = (h.kind == "fluid" and "~" or "") .. h.id end
    end
    recipes.all, recipes.allFor = all, recipes.manifest
  end
  return recipes.all
end

-- What is in stock and what can be made, in one list. Worked out again only when something changed.
function UI:entries()
  local store, recipes = self.core.store, self.core.recipes
  local locked = self:may("restricted")
  local key = table.concat({ store.rev, self.query, self.view, self.sort, tostring(recipes.manifest), tostring(locked) }, "|")
  if self.listFor == key then return self.entry end
  local list, seen = {}, {}
  local known = recipes.manifest and (self.view == "craftable" or self.view == "all" and #self.query >= 2) and craftables(recipes)
  local function add(k, n, extra) if wordsMatch(k, self.query) then list[#list + 1] = { k, n, extra } end seen[k] = true end
  if self.view == "craftable" then
    for _, k in ipairs(known or {}) do add(k, store:count(k)) end
  else
    for k, n in pairs(store.live) do add(k, n) end
    for k in pairs(store.away) do if not seen[k] then add(k, 0) end end
  end
  local by = self.sort
  table.sort(list, function(a, b)
    if by == "amount" and a[2] ~= b[2] then return a[2] > b[2] end
    local x, y = by == "mod" and a[1]:gsub("^~", "") or nameOf(a[1]), by == "mod" and b[1]:gsub("^~", "") or nameOf(b[1])
    if x ~= y then return x < y end
    return a[1] < b[1]
  end)
  if self.view == "all" then
    -- Not in stock, but there is a recipe: the closest names first.
    for _, k in ipairs(known or {}) do if not seen[k] then add(k, 0, "make") end end
  end
  if locked and self.view ~= "craftable" then
    for _, k in ipairs(sorted(store.vault)) do if wordsMatch(k, self.query) then list[#list + 1] = { k, store.vault[k], "vault" } end end
  end
  self.entry, self.listFor = list, key
  return list
end

function UI:items(top, bottom)
  local store, jobs, recipes = self.core.store, self.core.jobs, self.core.recipes
  local list = self:entries()
  self:buttons(top, {
    { " Show: " .. self.view .. " ", function() self.view, self.scroll = SHOW[self.view], 0 end, colours.grey },
    { " Sort: " .. self.sort .. " ", function() self.sort, self.scroll = SORT[self.sort], 0 end, colours.grey } })
  if self.w > 44 then self:text(self.w - 11, top, ("%12s"):format(#list .. " kinds"), colours.grey) end
  local rows = {}
  -- Only the rows on the screen are made.
  local page = bottom - top
  local from = math.max(0, math.min(self.scroll, #list - page))
  for i = from + 1, math.min(#list, from + page) do
    local k, n, extra = list[i][1], list[i][2], list[i][3]
    local fluid = k:sub(1, 1) == "~"
    local value = fluid and U.count(n) .. " mB" or U.count(n)
    if store.away[k] and extra ~= "vault" then value = "(+" .. U.count(store.away[k]) .. " offline) " .. value end
    if n == 0 and (extra == "make" or self.view == "craftable") then value = "craft" end
    rows[i] = { nameOf(k) .. (k:find("#", 1, true) and " *" or "") .. (extra == "vault" and " (restricted)" or ""), value, function(_, _, right)
      self:open(k)
      if right and n > 0 and extra ~= "vault" then self:sendNow(k, fluid and 1000 or store.stacks[k] or 64) end
    end, extra == "vault" and colours.red or n == 0 and colours.lightGrey or fluid and colours.lightBlue or jobs.held[k] and colours.yellow or nil }
  end
  if #list == 0 then
    self:text(1, top + 1, store.scans == 0 and "Looking at the storage..." or "Nothing found")
    if not recipes.manifest then self:text(1, top + 2, clip("No recipes: " .. tostring(recipes.problem), self.w), colours.orange) end
  end
  self:list(top + 1, bottom, rows, #list)
end

--- Send at once, without opening the page first (right click).
function UI:sendNow(k, n)
  self.sel = nil
  self.scroll = self.from or 0
  self:work("Sending...", function() self:act(function(text) self:say(text) end, "send", k, math.min(n, self.core.jobs:free(k)), self.to) end)
end

function UI:jobsTab(top, bottom)
  local rows, jobs = {}, self.core.jobs
  for _, j in ipairs(jobs.state.jobs) do
    local left = (j.prio or 10) ~= 10 and "p" .. j.prio .. " " .. j.made .. "/" .. j.count or j.made .. "/" .. j.count
    rows[#rows + 1] = { "#" .. j.id .. " " .. U.pretty(j.key), left, function() self.job, self.order = j, nil end,
      j.state == "paused" and colours.red or colours.white }
    rows[#rows + 1] = { "   " .. (j.by and j.by .. ": " or "") .. (j.cancel and "cancelling" or j.note or (#j.tasks > 0 and #j.tasks .. " working" or "starting")), nil,
      function() self.job, self.order = j, nil end, colours.lightGrey }
  end
  local guard, orders = self.core.guard, {}
  for _, o in ipairs(jobs:orders()) do if o.by == self.session.user or self:may("cancel") then orders[#orders + 1] = o end end
  if #rows == 0 and #orders == 0 then rows[1] = { "No jobs." } end
  if #orders > 0 then rows[#rows + 1] = { "READY TO COLLECT (tap one)", nil, nil, colours.yellow } end
  for _, o in ipairs(orders) do
    local mine = o.by == self.session.user
    rows[#rows + 1] = { "#" .. o.id .. " " .. U.pretty(o.key) .. (mine and "" or " for " .. tostring(o.by)) .. (o.unsure and " (from a backup)" or ""), U.count(o.n), function() self.order, self.job = o.id, nil end,
      self.order == o.id and colours.lime or mine and colours.white or colours.lightGrey }
  end
  if jobs.lastDone and not self.job then rows[#rows + 1] = { "Last: " .. jobs.lastDone, nil, nil, colours.lime } end
  local o = self.order and jobs:order(self.order)
  if o then
    -- Nothing is put out before somebody says that they are there.
    local list = { { " Give back ", function() self:act(function() self.order = nil self:say("Back in stock") end, "give back", o.id) end, colours.red } }
    if o.unsure then
      if self:may("cancel") then list[2] = { " It was NOT collected ", function() self:act(nil, "confirm order", o.id) end, colours.orange } end
    elseif o.by == self.session.user then
      local function to(place, text)
        list[#list + 1] = { " " .. text .. " ", function()
          self:act(function(at) self.order = nil self:say("On its way: " .. at) end, "collect", o.id, place)
        end, colours.green }
      end
      local places = guard:stations(guard:who(self.session), o.key)
      for i = 1, math.min(4, #places) do to(places[i], #places == 1 and "Collect now" or clip(guard:nameOf(places[i]), 14)) end
      if #places == 0 then to("", "To the output chest") end
    end
    local x, lines = 1, 1
    for _, b in ipairs(list) do if x > 1 and x + #b[1] - 1 > self.w then x, lines = 1, lines + 1 end x = x + #b[1] + 1 end
    self:buttons(bottom - lines + 1, list)
    bottom = bottom - lines
  elseif self.job and not self.job.gone then
    local job = self.job
    local function raise(d) return function() self:act(nil, "reorder job", job.id, d) end end
    local x = self:button(1, bottom, " Resume #" .. job.id .. " ", function() self:act(nil, "resume job", job.id) end, nil, colours.green)
    x = self:button(x, bottom, job.cancel and " Stop now " or " Cancel ", function()
      self:act(function() if job.gone then self.job = nil end end, "cancel job", job.id)
    end, nil, colours.red)
    if self.small then bottom, x = bottom - 1, 1 end
    x = self:button(x, bottom, " Later ", raise(-1), nil, colours.grey)
    x = self:button(x, bottom, " Sooner ", raise(1), nil, colours.grey)
    bottom = bottom - 1
    -- How far every step is.
    rows[#rows + 1] = { "STEPS OF #" .. job.id, nil, nil, colours.yellow }
    local doing = {}
    for _, t in ipairs(job.tasks) do doing[t.step] = (doing[t.step] or 0) + t.runs end
    for i, s in ipairs(job.steps) do
      rows[#rows + 1] = { "  " .. nameOf(s.main) .. " (" .. Kinds.short(s.m) .. ")" .. (doing[i] and ", " .. doing[i] .. " being made" or ""), s.done .. "/" .. s.runs, nil,
        s.done >= s.runs and colours.lime or doing[i] and colours.white or colours.lightGrey }
    end
    if #job.steps == 0 then rows[#rows + 1] = { "  only has to be handed over" } end
  end
  self:list(top, bottom, rows)
end

-- Set up a new machine, or change one (name).
function UI:setupMachine(name)
  if not self:may("machines") then return self:say("You may not set up machines") end
  local w = name and self.core.workers[name]
  self.pick, self.scroll = nil, 0
  local wizard
  local host = setmetatable({ close = function() if self.wizard == wizard then self.wizard, self.scroll, self.typing = nil, 0, false end end,
    save = function(new, by) return self.core.guard:act(self.session, "set up machine", name, new, by) end }, { __index = self.core.machineHost(name) })
  wizard = Wizard.new(host, w and w.cfg, w and not w.here and name or nil)
  self.wizard = wizard
end
function UI:inWizard() return self.wizard and self.tab == "Machines" and not self.sel and self.wizard end

-- What every worker is making, and a word on how each is doing.
function UI:doing()
  local out = {}
  for _, j in ipairs(self.core.jobs.state.jobs) do
    for _, t in ipairs(j.tasks) do out[t.w] = t.runs .. "x " .. U.pretty(j.steps[t.step].main) end
  end
  return out
end
function UI:state(n, doing)
  local m = self.core.workers[n]
  return not self.core.jobs:online(n) and "offline" or m.conflict and "conflict" or m.off and "no power" or m.lack and "needs supplies"
    or doing[n] or m.ready == false and "not turning" or m.cfg and m.cfg.supply and (m.running == false and "off" or m.cfg.demand and "running" or "supplied") or m.resting and "engine off" or "idle"
end

function UI:machines(top, bottom)
  if self.wizard then return self.wizard:draw(self, top, bottom) end
  local core, w = self.core, self.pick and self.core.workers[self.pick]
  if w then
    local on, c = core.jobs:online(self.pick), w.cfg or {}
    self:text(1, top, clip(self.pick, self.w), colours.yellow)
    local list = { { " Back ", function() self.pick = nil end, colours.grey } }
    if w.role == "machine" and on then list[2] = { " Edit ", function() self:setupMachine(self.pick) end } end
    if not on or w.here then
      list[#list + 1] = { w.here and " Remove " or " Forget ", function()
        self:act(function() self.pick = nil end, "remove machine", self.pick)
      end, colours.red }
    end
    if w.changed then list[#list + 1] = { " Accept new settings ", function() self:act(nil, "accept machine settings", self.pick) end, colours.green } end
    local y = self:buttons(top + 1, list) + 2
    if w.changed then c = w.changed end
    local rows = { { "Status", on and "online" or "offline", nil, not on and colours.red or colours.lime },
      { "Version", w.here and "run by this controller" or w.v or "?" }, { "Does", w.role == "turtle" and "crafting" or Wizard.kindName(c) } }
    if c.label then table.insert(rows, 1, { "Name", c.label }) end
    if w.conflict then rows[#rows + 1] = { w.conflict, nil, nil, colours.red } end
    if w.role == "machine" then
      if c.only then rows[#rows + 1] = { "Only makes", c.only } end
      if c.heat then rows[#rows + 1] = { "Heat", c.heat } end
      if c.mode then rows[#rows + 1] = { "Mode", c.mode } end
      -- Only a speedometer can tell, so say nothing unless it is known to stand still.
      if w.ready == false then rows[#rows + 1] = { "Turning", "NO", nil, colours.red } end
      for _, s in ipairs(c.stations or {}) do
        rows[#rows + 1] = { "Station", s.m:gsub("^create:", "") }
        if s.tool then rows[#rows + 1] = { "  Tool", s.tool } end
        rows[#rows + 1] = { "  Depot", s.depot }
      end
      if c.grid then rows[#rows + 1] = { "Crafters", #c.grid[1] .. " x " .. #c.grid } end
      for _, n in ipairs(c.burners or {}) do rows[#rows + 1] = { "Burner fed by", n } end
      if c.fuel then rows[#rows + 1] = { "Fuel", U.pretty(c.fuel) } end
      for _, n in ipairs(c.gauges or {}) do
        local g = core.jobs.gauges[n] or {}
        rows[#rows + 1] = { "Power: " .. n, g.text or "?", nil, not g.on and colours.red or colours.lime }
      end
      if c.supply then
        rows[#rows + 1] = { "Runs", c.demand and "when needed" or "always" }
        if c.relay then rows[#rows + 1] = { "Switched by", c.relay } end
        if c.boiler then rows[#rows + 1] = { "Boiler level", tostring(c.level or 4) } end
        rows[#rows + 1] = { "Now", w.running == false and "off" or "on" }
      end
      if w.resting then rows[#rows + 1] = { w.resting, nil, nil, colours.lightGrey } end
      if w.lack or w.stuck then rows[#rows + 1] = { w.lack or w.stuck, nil, nil, colours.orange } end
      for _, n in ipairs(U.blocks({ input = c.input, fluidIn = c.fluidIn })) do rows[#rows + 1] = { "In", n } end
      for _, n in ipairs(U.blocks({ output = c.output, fluidOut = c.fluidOut }, false)) do rows[#rows + 1] = { "Out", n } end
    end
    return self:list(y, bottom, rows)
  end
  if self.found then return self:finder(top, bottom) end
  local rows, doing = {}, self:doing()
  for _, n in ipairs(sorted(core.workers)) do
    local m, on = core.workers[n], core.jobs:online(n)
    local what = m.role == "turtle" and "crafting" or Wizard.kindName(m.cfg)
    rows[#rows + 1] = { (m.cfg and m.cfg.label or n) .. "  " .. what, self:state(n, doing),
      function() self.pick = n end, (not on or m.conflict) and colours.red or doing[n] and colours.lime or nil }
  end
  if #rows == 0 then rows[1] = { "No turtles or machines yet." } end
  local y = self:buttons(top, { { " + Add a machine ", function() self:setupMachine() end, colours.green },
    { " Find machines ", function() self:find() end, colours.blue } })
  self:list(y + 1, bottom, rows)
end

--- Machines on the cable that nobody has set up yet.
function UI:find()
  if not self:may("machines") then return self:say("You may not set up machines") end
  self.found, self.scroll = { list = {}, others = {}, busy = true }, 0
  self.core.discover(function(list, others) if self.found then self.found = { list = list, others = others } end end)
end
function UI:finder(top, bottom)
  local core, f, rows, sure = self.core, self.found, {}, {}
  local function add(cfgs)
    core.run(function()
      local n, bad = 0, nil
      for _, c in ipairs(cfgs) do
        -- A block may have been taken since the list was made.
        local host, free = core.machineHost(), {}
        for _, b in ipairs(host.blocks()) do free[b.name] = not b.used end
        local ok, err = true, nil
        for _, b in ipairs(U.owned(c)) do if not free[b] then ok, err = nil, b .. " is not free any more" end end
        if ok then ok, err = core.guard:act(self.session, "set up machine", nil, c) end
        if ok then n = n + 1 else bad = err end
      end
      self:say(bad or n == 1 and "Added" or "Added " .. n)
      self:find()
    end)
  end
  for _, x in ipairs(f.list) do
    if x.sure then
      sure[#sure + 1] = x.sure
      rows[#rows + 1] = { x.block, "add", function() add({ x.sure }) end, colours.lime }
      rows[#rows + 1] = { "  " .. x.text, nil, nil, colours.lightGrey }
    else
      rows[#rows + 1] = { x.block, x.ask and "choose:" or "set up", x.kind and not x.ask and function()
        self.found = nil
        self:setupMachine()
        self.wizard:preset(x.kind, x.block)
      end or nil, colours.yellow }
      for _, a in ipairs(x.ask or {}) do rows[#rows + 1] = { "  " .. a[1], "add", function() add({ a[2] }) end } end
      if not x.ask then rows[#rows + 1] = { "  " .. x.kind.name, nil, nil, colours.lightGrey } end
    end
  end
  if f.busy then rows[1] = { "Looking..." }
  elseif #rows == 0 then rows[1] = { "Nothing new. Is the modem of each machine on (red)?" } end
  if #f.others > 0 then rows[#rows + 1] = { "ALSO ON THE CABLE (chosen in a machine's options)", nil, nil, colours.yellow } end
  for _, n in ipairs(f.others) do rows[#rows + 1] = { "  " .. n } end
  local list = { { " Back ", function() self.found, self.scroll = nil, 0 end, colours.grey } }
  if #sure > 1 then list[2] = { " Add all " .. #sure .. " sure ones ", function() add(sure) end, colours.green } end
  self:list(self:buttons(top, list) + 1, bottom, rows)
end

function UI:storage(top, bottom)
  local core, store = self.core, self.core.store
  local inv = self.pick and store.invs[self.pick]
  if inv then
    local n, now = inv.name, store.cfg.roles[inv.name] or "auto"
    self:text(1, top, clip(n, self.w), colours.yellow)
    local y, list = top + 1, { { " Back ", function() self.pick = nil end, colours.grey } }
    if inv.role ~= "machine" then
      for _, r in ipairs(store.ROLES) do
        list[#list + 1] = { " " .. r .. " ", function() self:act(nil, "storage block", n, "role", r) end, r == now and colours.blue or colours.grey }
      end
      y = self:buttons(y, list) + 1
      local p = store.cfg.prio[n] or 0
      y = self:buttons(y, { { " - ", function() self:act(nil, "storage block", n, "prio", p - 1) end }, { " + ", function() self:act(nil, "storage block", n, "prio", p + 1) end } })
      self:text(9, y, "Priority " .. p .. (self.small and "" or " (higher fills first)"))
      if inv.fluids and not inv.items then
        local cap = store.cfg.caps[n]
        local function size(d) return function()
          local v = math.max(0, (cap or 0) + d)
          self:act(nil, "storage block", n, "size", v > 0 and v or nil)
        end end
        y = self:buttons(y + 1, { { " -64 ", size(-64000) }, { " -8 ", size(-8000) }, { " +8 ", size(8000) }, { " +64 ", size(64000) } })
        self:text(1, y + 1, clip("Holds " .. (cap and cap / 1000 .. " buckets" or "? (seen when it is full)"), self.w))
        y = y + 1
      end
      if inv.role == "station" and self:may("storage") then
        y = self:buttons(y + 1, { { " Whose collection point? ", function() self.tab, self.pick = "Security", nil self:go("station", n) end, colours.green } })
      end
      if inv.role == "storage" then
        local closed = store.cfg.vault[n]
        y = self:buttons(y + 1, { { closed and " Restricted [x] " or " Restrict ", function() self:act(nil, "storage block", n, "restricted", not closed or nil) end, closed and colours.red or colours.grey } })
        self:text(18, y, clip(closed and "Used by nothing; only sent by hand" or "", self.w - 17))
      end
    else
      y = self:buttons(y, list)
      self:text(9, y, "Reserved by a machine controller")
    end
    local rows = { { "Used as", inv.role .. (inv.online == false and " (offline)" or "") } }
    if inv.size then
      local full = 0
      for i in pairs(inv.slots) do if type(i) == "number" then full = full + 1 end end
      rows[2] = { "Slots used", full .. " of " .. inv.size }
    end
    local sum = {}
    for _, s in pairs(inv.slots) do sum[s.k] = (sum[s.k] or 0) + s.n end
    for _, k in ipairs(sorted(sum)) do rows[#rows + 1] = { "  " .. U.pretty(k), U.count(sum[k]) } end
    return self:list(y + 2, bottom, rows)
  end
  local rows = {}
  for _, n in ipairs(sorted(store.invs)) do
    local i, alias = store.invs[n], store:aliasOf(store.invs[n])
    local p = store.cfg.prio[n]
    rows[#rows + 1] = { n, (p and "p" .. p .. " " or "") .. (alias and "same as " .. alias or (store.cfg.vault[n] and "restricted " or "") .. i.role .. (i.online == false and " (offline)" or "")),
      function() self.pick = n end, i.online == false and colours.red or (i.role == "unused" and colours.lightGrey or nil) }
  end
  if #rows == 0 then rows[1] = { "Nothing on the cable. Are the modems red?" } end
  self:list(top, bottom, rows)
end

-- Long text over as many rows as it needs.
function UI:wrap(rows, mark, text, colour)
  local line = mark
  for word in text:gmatch("%S+") do
    if #line + #word + 1 > self.w - 1 and #line > 2 then
      rows[#rows + 1] = { line, nil, nil, colour }
      line = " "
    end
    line = line .. " " .. word
  end
  rows[#rows + 1] = { line, nil, nil, colour }
end

local LEVEL = { good = colours.lime, bad = colours.orange }
function UI:events(rows, most)
  local list = {}
  for _, e in ipairs(self.core.stats.events) do if not e.private or self:may("records") then list[#list + 1] = e end end
  for i = #list, math.max(1, #list - most + 1), -1 do
    self:wrap(rows, "", Stats.ago(list[i].at) .. ": " .. list[i].text, LEVEL[list[i].level])
  end
  if #list == 0 then rows[#rows + 1] = { "  nothing yet" } end
end

-- "+120 -80" per minute; nothing when nothing moves.
local function rates(stats, k)
  local made, used = stats:rate("made", k) + stats:rate("put", k), stats:rate("used", k) + stats:rate("sent", k)
  return (made >= 0.5 and "+" .. U.count(made) or "") .. (used >= 0.5 and " -" .. U.count(used) or ""), made, used
end

--- Everything about oil on one page: fuels, other fluids, towers, engines and what holds things up.
function UI:refinery(top, bottom)
  local core, store, stats, rows = self.core, self.core.store, self.core.stats, {}
  local fuel, seen = {}, {}
  for _, k in ipairs(Kinds.list) do for _, burns in pairs(not k.boiler and k.supply or {}) do for _, f in ipairs(burns) do fuel["~" .. f] = true end end end
  for _, t in ipairs({ store.live, store.away, store.cfg.stock, store.cfg.rules, fuel }) do
    for k in pairs(t) do if k:sub(1, 1) == "~" then seen[k] = true end end
  end
  local function show(k)
    local have, room, size, sure = store:count(k), store:fluidRoom(k)
    local flow = rates(stats, k)
    local part = size > 0 and sure and (" %d%%"):format(have / size * 100) or ""
    local right = U.count(have) .. (self.small and part or (size > 0 and sure and "/" .. U.count(size) or "") .. part) .. (flow ~= "" and "  " .. flow or "")
    rows[#rows + 1] = { "  " .. U.pretty(k), right, function() self:open(k) end,
      core.notes[k] and colours.orange or have == 0 and colours.lightGrey or size > 0 and sure and have >= size * 0.98 and colours.red or colours.lightBlue }
    local change = stats:change(k, have)
    local minutes = change and (change < -1 and have / -change or change > 1 and sure and room / change)
    if minutes and minutes < 600 and minutes > 0 then
      rows[#rows + 1] = { "    " .. (change < 0 and "empty" or "full") .. " in " .. math.ceil(minutes) .. " min", nil, nil, colours.lightGrey }
    end
  end
  local held = core.bottlenecks()
  if #held > 0 then rows[1] = { "WHAT HOLDS IT UP", nil, nil, colours.yellow } end
  for _, b in ipairs(held) do self:wrap(rows, " -", b, colours.orange) end
  rows[#rows + 1] = { "FUELS", self.small and "mB" or "mB, change per minute", nil, colours.yellow }
  local others = {}
  for _, k in ipairs(sorted(seen)) do if fuel[k] then show(k) else others[#others + 1] = k end end
  rows[#rows + 1] = { "OTHER FLUIDS", nil, nil, colours.yellow }
  for _, k in ipairs(others) do show(k) end
  if #others == 0 then rows[#rows + 1] = { "  none" } end
  rows[#rows + 1] = { "TOWERS AND ENGINES", nil, nil, colours.yellow }
  local before = #rows
  local doing = self:doing()
  for _, n in ipairs(sorted(core.workers)) do
    local w = core.workers[n]
    local c = w.cfg or {}
    if c.supply or ((c.m or {})[1] or ""):find("^petrochem:") then
      rows[#rows + 1] = { "  " .. (c.label or Wizard.kindName(c)) .. (c.mode and " " .. c.mode:gsub("DISTIL_", ""):lower() or ""),
        self:state(n, doing), function() self.tab, self.pick = "Machines", n end, (w.lack or w.off) and colours.orange or doing[n] and colours.lime or nil }
    end
  end
  if #rows == before then rows[#rows + 1] = { "  none set up" } end
  self:list(top, bottom, rows)
end

local SPANS = { { "Hour", "minutes", 60 }, { "Day", "hours", 24 }, { "Month", "days", 30 } }
function UI:stats(top, bottom)
  local stats, rows, span, list = self.core.stats, {}, SPANS[self.span or 1], {}
  for i, s in ipairs(SPANS) do
    list[i] = { " " .. s[1] .. " ", function() self.span, self.scroll = i, 0 end, i == (self.span or 1) and colours.blue or colours.grey }
  end
  self:buttons(top, list)
  local function part(title, kind)
    local sums, order = stats:sums(kind, span[2], span[3]), {}
    for k, n in pairs(sums) do if n > 0 then order[#order + 1] = k end end
    table.sort(order, function(a, b) if sums[a] ~= sums[b] then return sums[a] > sums[b] end return a < b end)
    if #order == 0 then return end
    rows[#rows + 1] = { title, nil, nil, colours.yellow }
    for i = 1, math.min(#order, 25) do
      local k = order[i]
      rows[#rows + 1] = { "  " .. (k == "*" and "everything else" or U.pretty(k)), U.count(sums[k]) .. (k:sub(1, 1) == "~" and " mB" or ""),
        k ~= "*" and function() self:open(k) end or nil, nil }
    end
  end
  part("MADE", "made") part("USED", "used") part("PUT IN", "put") part("TAKEN OUT", "sent")
  local busy = stats:sums("busy", span[2], span[3])
  if next(busy) then
    rows[#rows + 1] = { "WORKING TIME", nil, nil, colours.yellow }
    for _, n in ipairs(sorted(busy)) do
      local w = self.core.workers[n]
      rows[#rows + 1] = { "  " .. (w and w.cfg and w.cfg.label or n), math.floor(busy[n] / 60 + 0.5) .. " min" }
    end
  end
  if #rows == 0 then rows[1] = { "Nothing has been counted yet." } end
  if stats.problem then rows[#rows + 1] = { stats.problem, nil, nil, colours.orange } end
  self:list(top + 1, bottom, rows)
end

function UI:network(top, bottom)
  local core, store = self.core, self.core.store
  local on, off, workers = 0, 0, 0
  for _, i in pairs(store.invs) do if i.online then on = on + 1 elseif i.online == false then off = off + 1 end end
  for n in pairs(core.workers) do if core.jobs:online(n) then workers = workers + 1 end end
  local r = core.recipes
  local rows = { { "PROBLEMS", nil, nil, colours.yellow } }
  for _, p in ipairs(core.problems()) do self:wrap(rows, "-", p, colours.orange) end
  if #rows == 1 then rows[2] = { "  none", nil, nil, colours.lime } end
  rows[#rows + 1] = { "WHAT HOLDS WORK UP", nil, nil, colours.yellow }
  local held = core.bottlenecks()
  for _, b in ipairs(held) do self:wrap(rows, "-", b, colours.orange) end
  if #held == 0 then rows[#rows + 1] = { "  nothing", nil, nil, colours.lime } end
  rows[#rows + 1] = { "WHAT HAPPENED", nil, nil, colours.yellow }
  self:events(rows, 12)
  local slots, left = store:slotsLeft()
  if next(core.jobs.gauges) then rows[#rows + 1] = { "POWER", nil, nil, colours.yellow } end
  for _, n in ipairs(sorted(core.jobs.gauges)) do
    local g = core.jobs.gauges[n]
    rows[#rows + 1] = { "  " .. n, g.text .. (core.jobs.rest[n] == "off" and ", engines off" or ""), nil, not g.on and (core.jobs.rest[n] and colours.lightGrey or colours.red) or nil }
  end
  for _, x in ipairs({
    { "NETWORK", nil, nil, colours.yellow },
    { "  Blocks answering", tostring(on) }, { "  Blocks offline", tostring(off), nil, off > 0 and colours.red or nil },
    { "  Workers online", tostring(workers) }, { "  Terminals", tostring(core.terminals():count()) },
    { "  Chest slots free", U.count(left) .. " of " .. U.count(slots), nil, slots > 0 and left < slots * 0.05 and colours.red or nil },
    { "  Last look took", ("%.1f s"):format(store.took or 0) },
    { "RECIPES", nil, nil, colours.yellow },
    { "  Pack", r.manifest and r.manifest.name or "not loaded" },
    { "  Saved here", r.saved or "as needed" },
    { "  Source", r.manifest and (r.stale and "saved copy: " .. tostring(r.stale) or r.signed and "GitHub, signed" or "GitHub, NOT signed") or tostring(r.problem) },
    { "COMPUTER", nil, nil, colours.yellow },
    { "  CSN version", U.VERSION }, { "  Computer id", tostring(os.getComputerID()) },
    { "  Free disk", U.count(fs.getFreeSpace("/")) .. " bytes" },
  }) do rows[#rows + 1] = x end
  self:list(top, bottom, rows)
end

function UI:stock(top, bottom)
  local core, cfg = self.core, self.core.store.cfg
  local rows = { { "KEEP IN STOCK", "there / wanted", nil, colours.yellow } }
  local all = {}
  for k in pairs(cfg.stock) do all[k] = true end
  for k, r in pairs(cfg.rules) do if r.max or r.prio then all[k] = true end end
  for _, k in ipairs(sorted(all)) do
    local min, r = cfg.stock[k], cfg.rules[k] or {}
    rows[#rows + 1] = { "  " .. U.pretty(k) .. ": " .. (min and (core.notes[k] or "ok") or "limit only"),
      U.count(core.store:count(k)) .. "/" .. (min and U.count(min) or "") .. (r.max and "-" .. U.count(r.max) or "") .. (r.prio and " p" .. r.prio or ""),
      function() self:open(k) end, core.notes[k] and colours.orange or colours.lime }
  end
  if #rows == 1 then rows[2] = { "  Nothing. Open an item, set an amount, Options, Keep." } end
  self:list(top, bottom, rows)
end

function UI:setup(top, bottom)
  if self.guide then return self:firstSteps(top, bottom) end
  local core, cfg = self.core, self.core.store.cfg
  local rows = { { "> First steps", "chests, turtle", function() self.guide, self.scroll = {}, 0 end, colours.lightBlue } }
  rows[#rows + 1] = { "RECIPE PACK", nil, nil, colours.yellow }
  if self.packs then
    for _, name in ipairs(sorted(self.packs)) do
      rows[#rows + 1] = { "  " .. self.packs[name].name, name == core.recipes.name and "in use" or "tap to use", function()
        if name ~= core.recipes.name then self:act(nil, "recipe pack", name) end
      end }
    end
  else
    rows[#rows + 1] = { "  " .. (core.recipes.manifest and core.recipes.manifest.name or "not loaded"), "tap to change", function()
      self:work("Looking for packs...", function()
        local index, err = recipeLib.packs()
        if index then self.packs, self.message = index.packs, nil else self:say(err) end
      end)
    end }
  end
  rows[#rows + 1] = { "OTHER", nil, nil, colours.yellow }
  rows[#rows + 1] = { "  Look at the storage every", (cfg.scan or 3) .. " s (tap)", function()
    local s = cfg.scan or 3
    self:act(nil, "scan interval", s < 5 and 5 or s < 10 and 10 or s < 30 and 30 or 3)
  end }
  rows[#rows + 1] = { "  Monitor text size", (cfg.scale or 0.5) .. " (tap, then restart)", function()
    self:act(nil, "monitor size", (cfg.scale or 0.5) % 2 + 0.5)
  end }
  rows[#rows + 1] = { "  Restart CSN", "tap", function() self:act(function() self:say("Restarting...") end, "restart") end }
  rows[#rows + 1] = { "  Deposit chests", cfg.shut and "CLOSED (tap to open)" or "open (tap to close)", function() self:act(nil, "deposit chests", cfg.shut ~= nil) end, cfg.shut and colours.red or nil }
  self:list(top, bottom, rows)
end

function UI:recipeRows(list)
  local rows = {}
  for _, r in ipairs(list) do
    local ok, why = self.core.jobs:can(r)
    rows[#rows + 1] = { r.m .. (r.heat and " (" .. r.heat .. ")" or ""), ok and "ready" or "", nil, colours.yellow }
    if not ok then rows[#rows + 1] = { "  Not automatic: " .. why, nil, nil, colours.orange } end
    for _, o in ipairs(r.o) do
      rows[#rows + 1] = { "  gives " .. recipeLib.describe(r, o), (o.f and o.n .. " mB" or o.n .. "x") ..
        (o.c and (" %.0f%%"):format(o.c * 100) or ""), nil, colours.lime }
    end
    for _, i in ipairs(r["in"]) do
      rows[#rows + 1] = { "  uses " .. recipeLib.describe(r, i) .. (i.keep and " (kept)" or ""), i.f and i.n .. " mB" or i.n .. "x" }
    end
    for y, row in ipairs(r.grid or {}) do rows[#rows + 1] = { (y == 1 and "  layout  " or "          ") .. row, nil, nil, colours.lightGrey } end
  end
  if #rows == 0 then rows[1] = { "This pack has no recipe for it" } end
  return rows
end

--- Why this cannot be made here.
function UI:reasons(rows, p, k)
  local list = (p.why or {})[k]
  if list then
    for _, x in ipairs(list) do self:wrap(rows, "    -", x, colours.lightGrey) end
  else
    local m = self.core.recipes.manifest
    local ns, path = k:match("^~?([^:]+):(.+)$")
    local known = m and ns and (k:sub(1, 1) == "~" and m.fluids or m.items)[ns]
    if m and not (known and known[path]) then rows[#rows + 1] = { "    - no recipe makes it: has to be gathered", nil, nil, colours.lightGrey } end
  end
end

function UI:detail(top, bottom)
  local core, k = self.core, self.sel
  local fluid = k:sub(1, 1) == "~"
  local have, free = core.store:count(k), core.jobs:free(k)
  self:text(1, top, clip(U.pretty(k), self.w), colours.yellow)
  self:text(1, top + 1, clip(k:gsub("^~", ""), self.w), colours.grey)
  self:text(1, top + 2, "In storage " .. U.count(have) .. (have > free and "  (" .. U.count(have - free) .. " reserved)" or ""))
  local unit = fluid and { 100, 1000 } or { 1, 64 }
  local function change(d) return function()
    self.amount = math.max(1, (self.amount == 1 and d > 1) and d or self.amount + d)
    self.plan = nil
  end end
  local cfg = core.store.cfg
  local min, rule = cfg.stock[k], cfg.rules[k] or {}
  if min or rule.max or rule.prio then
    self:text(1, top + 3, clip((min and "Keep " .. U.count(min) .. (rule.max and " up to " .. U.count(rule.max) or "") or "At most " .. U.count(rule.max or 0)) ..
      ", priority " .. (rule.prio or 0) .. (core.notes[k] and ": " .. core.notes[k] or ""), self.w), core.notes[k] and colours.orange or colours.lime)
  end
  local x = self:button(1, top + 4, " -" .. unit[2] .. " ", change(-unit[2]))
  x = self:button(x, top + 4, " -" .. unit[1] .. " ", change(-unit[1]))
  self:text(x, top + 4, tostring(self.amount), colours.yellow)
  x = x + #tostring(self.amount) + 1
  x = self:button(x, top + 4, " +" .. unit[1] .. " ", change(unit[1]))
  self:button(x, top + 4, " +" .. unit[2] .. " ", change(unit[2]))
  if free > 1 then self:button(x + #(" +" .. unit[2] .. " ") + 1, top + 4, " All ", function() self.amount, self.plan = free, nil end, nil, colours.grey) end
  local list = { { " Back ", function() self.sel, self.plan, self.how, self.scroll = nil, nil, nil, self.from or 0 end, colours.grey } }
  -- Where it goes: a collection point of one's own, or the shared output chest.
  local guard = core.guard
  local places = guard:stations(guard:who(self.session), k)
  if self.to and self.to ~= "" and not guard:mayCollect(guard:who(self.session), self.to) then self.to = nil end
  local to = self.to
  if #places > 0 then
    self:row(top + 5, "To: " .. (to == "" and "the shared output" or guard:nameOf(to or places[1])), "tap to change", function()
      local at = 1
      for i, n in ipairs(places) do if n == to then at = i end end
      if to == "" then self.to = places[1] elseif places[at + 1] then self.to = places[at + 1] else self.to = "" end
    end, colours.lightBlue)
  end
  local d = self.place.kind == "air" and core.links.devices[self.place.id]
  if free > 0 and not fluid and not k:find("#",1,true) and d and d.possession and d.possession.buffer and self:may("items") then
    list[#list + 1] = {" To inventory ",function()
      self:work("Delivering...",function()
        self:act(function(msg) self:say(msg) end,"receive inventory",k,math.min(self.amount,core.jobs:free(k),64))
      end)
    end,colours.green}
  end
  if free > 0 then
    list[#list + 1] = { " Send ", function()
      local want = math.min(self.amount, core.jobs:free(k))
      self:work("Sending...", function()
        self:act(function(text) self:say(text) end, "send", k, want, to)
      end)
    end, colours.green }
  end
  if core.recipes.manifest then
    list[#list + 1] = { " Craft ", function()
      self:work("Working it out...", function()
        local p, err = core.jobs:plan(k, self.amount, nil, { key = k, by = self.session.user, open = self:may("restricted") or nil })
        if self.sel ~= k then return end
        if not p then self:say("Could not get recipes: " .. err) return end
        self.plan, self.how, self.message = p, nil, nil
        self.warn = core.jobs:overflow(p)
      end)
    end, nil }
    -- For whoever is on the way home: what is there and what must be made first, all in the output chest.
    list[#list + 1] = { " Fetch ", function()
      self:work("Working it out...", function()
        local ok, _, p = self:act(function(job)
          self.sel, self.plan, self.tab = nil, nil, "Jobs"
          self:say("Job #" .. job.id .. (job.hold and " will keep them ready for you" or " will put them in the " .. (job.station and "collection point" or "output chest")))
        end, "fetch", k, self.amount, to)
        if not ok then self.plan, self.how = p, nil end
      end)
    end, nil }
    list[#list + 1] = { " Recipe ", function()
      self:work("Fetching...", function()
        local how, err = core.recipes:make((k:gsub("^~", "")), fluid and "fluid" or "item", true)
        if self.sel ~= k then return end
        if not how then self:say("Could not get recipes: " .. err) return end
        self.how, self.plan, self.message, self.scroll = how, nil, nil, 0
      end)
    end, nil }
    local keep = cfg.stock[k]
    local function set(field, v, text) self:act(function() self:say(text) end, "keep in stock", k, field, v) end
    list[#list + 1] = { keep and " Keep: " .. keep .. " [x] " or " Keep ", function()
      set("min", not keep and self.amount or nil, keep and "No longer kept in stock" or "Will keep at least " .. self.amount .. " in stock")
    end, keep and colours.green or colours.blue }
    if self.options then list[#list + 1] = { rule.max and " Limit: " .. rule.max .. " [x] " or " Limit ", function()
      set("max", not rule.max and self.amount or nil, rule.max and "No limit any more" or "Filled up to " .. self.amount .. "; nothing that adds more is started by itself")
    end, rule.max and colours.green or colours.blue } end
    if keep and self.options then
      list[#list + 1] = { " Priority " .. (rule.prio or 0) .. " ", function() set("prio", ((rule.prio or 0) + 1) % 10, "Changed") end }
    end
  end
  local locked = core.store.vault[k]
  if locked and self.options and self:may("restricted") then
    list[#list + 1] = { " Send of " .. U.count(locked) .. " restricted ", function()
      self:work("Sending...", function() self:act(function(text) self:say(text) end, "vault", k, math.min(self.amount, locked)) end)
    end, colours.red }
  end
  if self.options and self:may("storage") then list[#list + 1] = { (rule.guard or rule.daily or rule.floor) and " Protected " or " Protect ", function() self:openProtect(k) end, (rule.guard or rule.daily or rule.floor) and colours.red or colours.grey } end
  list[#list + 1] = { self.options and " Less " or " Options ", function() self.options = not self.options end, colours.grey }
  local p = self.plan
  if p and p.craftable and not next(p.missing) then
    list[#list + 1] = { " Start ", function()
      self:work("Starting...", function()
        if not self:act(function(job)
          self.sel, self.plan, self.tab = nil, nil, "Jobs"
          self:say("Started job #" .. job.id)
        end, "craft", k, self.amount) then self.plan = nil end
      end)
    end, colours.green }
  end
  local y = self:buttons(top + 6, list) + 2
  if self.how then return self:list(y, bottom, self:recipeRows(self.how)) end
  if not p then return end
  local rows = {}
  if not p.craftable then
    rows[1] = { "No worker here can make this", nil, nil, colours.red }
    self:reasons(rows, p, k)
  elseif next(p.missing) then
    rows[1] = { p.tooBig and "Too complicated to plan fully. Missing:" or "Missing:", nil, nil, colours.red }
    for _, m in ipairs(sorted(p.missing)) do
      rows[#rows + 1] = { "  " .. nameOf(m), U.count(p.missing[m]) .. " more", function() self:open(m) end, colours.red }
      self:reasons(rows, p, m)
    end
    if next(p.use) then rows[#rows + 1] = { "There already:", nil, nil, colours.lime } end
    for _, m in ipairs(sorted(p.use)) do rows[#rows + 1] = { "  " .. nameOf(m), U.count(p.use[m]) } end
  else
    rows[1] = { "Uses:", nil, nil, colours.lime }
    for _, m in ipairs(sorted(p.use)) do rows[#rows + 1] = { "  " .. nameOf(m), U.count(p.use[m]) } end
    for _, x in ipairs(self.warn or {}) do rows[#rows + 1] = { x, nil, nil, colours.orange } end
  end
  if #p.steps > 0 then rows[#rows + 1] = { "Steps:", nil, nil, colours.lime } end
  for _, s in ipairs(p.steps) do
    rows[#rows + 1] = { "  " .. nameOf(s.outs[1].k) .. " (" .. Kinds.short(s.m) .. ")", (s.luck and "about " or "") .. U.count(s.outs[1].n * s.runs * (s.luck and s.chance or 1)) }
  end
  -- What else there will be: by-products, empty buckets, and things that only turn up sometimes.
  local more, maybe = {}, {}
  for _, s in ipairs(p.steps) do
    for i, o in ipairs(s.outs) do if i > 1 then more[o.k] = (more[o.k] or 0) + o.n * s.runs end end
    for _, m in ipairs(s.maybe or {}) do maybe[m] = true end
  end
  if next(more) or next(maybe) then rows[#rows + 1] = { "Also gives:", nil, nil, colours.lime } end
  for _, m in ipairs(sorted(more)) do rows[#rows + 1] = { "  " .. nameOf(m), U.count(more[m]) } end
  for _, m in ipairs(sorted(maybe)) do if not more[m] then rows[#rows + 1] = { "  " .. nameOf(m), "maybe" } end end
  self:list(y, bottom, rows)
end

function UI:draw()
  local guard = self.core.guard
  if self.session and not guard:who(self.session) then self:logout() self:say("Logged out") end
  if not self.session and not self.form then self:welcome()
  elseif self.session and guard:who(self.session).must and not self.form then self:ownPassword(true) end
  self:frame(self.form and self.drawForm or self.drawTabs)
end

--- Start a clean page, let body(self) fill it, and show it in one go.
function UI:frame(body)
  local w, h = self.screen.getSize()
  if not self.win or w ~= self.w or h ~= self.h then
    self.win, self.w, self.h = window.create(self.screen, 1, 1, w, h, false), w, h
    paint(self.win)
  end
  self.win.setVisible(false)
  self.win.setBackgroundColour(colours.black)
  self.win.clear()
  self.hits, self.more = {}, nil
  body(self, w, h)
  if self.message and os.clock() - self.messageAt > 8 and not self.working then self.message = nil end
  -- Somebody who has not logged in learns nothing about the storage.
  local warning = self.core.guard and not self.session and (self.core.guard:problems()[1] or "") or self.core.status()
  local room = (self.more and w - 8 or w) - (self.session and 7 or 0)
  if self.session then self:button(room + 2, h, " Lock ", function() self:logout("locked") end, nil, colours.grey) end
  self:text(1, h, clip(self.message or warning or "", room), (not self.message and warning) and colours.orange or colours.lime)
  if self.more then
    self:button(w - 6, h, " ^ ", function() self.scroll = self.scroll - self.page end)
    self:button(w - 2, h, " v ", function() self.scroll = self.scroll + self.page end)
  end
  self.win.setVisible(true)
end

-- For monitors, which have no keyboard. Returns the last line above it.
function UI:keyboard(h, capitals)
  for i, row in ipairs(KEYS) do
    local y = h - #KEYS - 1 + i
    for c = 1, #row do
      local ch = capitals and self.caps and row:sub(c, c):upper() or row:sub(c, c)
      self:button(c * 2 - 1, y, ch, function() self:type(ch) end, nil, colours.grey)
    end
  end
  self:button(22, h - 1, "<-", function() self:erase() end, nil, colours.red)
  if capitals then self:button(25, h - 1, "Aa", function() self.caps = not self.caps end, nil, self.caps and colours.blue or colours.grey)
  else self:button(25, h - 1, "ok", function() self.typing = false end, nil, colours.green) end
  return h - #KEYS - 1
end

function UI:turn(t)
  self.tab, self.sel, self.plan, self.how, self.scroll, self.job, self.pick, self.packs = t, nil, nil, nil, 0, nil, nil, nil
  self.query, self.typing, self.menu, self.found, self.sec, self.order, self.guide = "", false, false, nil, nil, nil, nil
end
-- The pages that are not needed every day.
function UI:pages(top, bottom)
  local core, rows = self.core, {}
  local n = #core.problems()
  local note = { Network = n > 0 and n .. (n == 1 and " problem" or " problems") or nil }
  local waiting = #core.guard.state.requests + #core.guard.state.proposals
  note.Security = waiting > 0 and waiting .. " to approve" or nil
  for _, p in ipairs(PAGES) do
    rows[#rows + 1] = { "> " .. p[1] .. " ", note[p[1]] or self.w > 40 and p[2] or "", function() self:turn(p[1]) end, note[p[1]] and colours.orange or colours.lightBlue }
  end
  self:list(top, bottom, rows)
end

-- Setting up the basics: all on one page, in any order, and nothing of it is a must but the chests.
function UI:firstSteps(top, bottom)
  local core, store, guide = self.core, self.core.store, self.guide
  if guide.pick then
    local role, list, rows = guide.pick, {}, {}
    for _, n in ipairs(sorted(store.invs)) do
      local i = store.invs[n]
      if i.items and i.online and (i.role == "storage" or i.role == role or i.role == "unused") and (i.type:find("chest") or i.type:find("barrel")) then list[#list + 1] = i end
    end
    self:text(1, top, clip("Which chest is the " .. role .. " chest?", self.w), colours.yellow)
    for _, i in ipairs(list) do
      local _, first = next(i.slots)
      rows[#rows + 1] = { i.name, i.role == role and "chosen" or first and "has " .. U.pretty(first.k) or "empty", function()
        self:act(function() guide.pick, self.scroll = nil, 0 end, "storage block", i.name, "role", i.role == role and "auto" or role)
      end, i.role == role and colours.lime or nil }
    end
    if #rows == 0 then rows[1] = { "No chest or barrel on the cable yet" } end
    rows[#rows + 1] = { "Not sure which one it is? Put one item in it.", nil, nil, colours.lightGrey }
    return self:list(self:buttons(top + 1, { { " Back ", function() guide.pick, self.scroll = nil, 0 end, colours.grey } }) + 1, bottom, rows)
  end
  local rows = {}
  local function step(done, text, value, fn, hint)
    rows[#rows + 1] = { (done and "[x] " or "[ ] ") .. text, value, fn, done and colours.lime or fn and colours.lightBlue or colours.orange }
    if hint then self:wrap(rows, "   ", hint, colours.lightGrey) end
  end
  local blocks, tanks = 0, 0
  for _, i in pairs(store.invs) do if i.role == "storage" and i.online then if i.items then blocks = blocks + 1 else tanks = tanks + 1 end end end
  local slots = store:slotsLeft()
  step(blocks > 0, "Storage", blocks .. " chests, " .. tanks .. " tanks", nil, blocks == 0 and "Put a wired modem on each chest or vault, join them with cable, and right-click every modem until it is red. They appear here after ten seconds."
    or U.count(slots) .. " slots. Every chest, barrel, vault, drawer and tank on the cable is used.")
  for _, r in ipairs({ { "deposit", "what you put in goes into the storage" }, { "output", "what you take out arrives here" } }) do
    local has = store:withRole(r[1])
    step(#has > 0, (r[1] == "deposit" and "Deposit" or "Output") .. " chest", has[1] and (#has > 1 and #has .. " chosen" or has[1].name) or "choose", function() guide.pick, self.scroll = r[1], 0 end, r[2] .. (#has == 0 and ". Recommended, not needed" or ""))
  end
  local here, old, new = 0, 0, nil
  for n, w in pairs(core.workers) do if w.role == "turtle" then if core.jobs:online(n) then here = here + 1 else old = old + 1 end end end
  for _, x in ipairs(core.links:strangers()) do if x.kind == "turtle" and not x.old then new = new or x end end
  step(here > 0, "Crafting turtle", here > 0 and here .. " ready" or old > 0 and "does not answer" or new and new.block .. ": let it join" or "none yet", new and function()
    if not self:may("pair") then return self:say("Not allowed") end
    self:turn("Security") self:go("enroll", new)
  end or nil, here == 0 and not new and "Only for automatic crafting. A turtle with a crafting table and a wired modem; install it with the turtle command from the guide, then it shows up here." or nil)
  step(core.recipes.manifest ~= nil, "Recipes", core.recipes.manifest and core.recipes.manifest.name or tostring(core.recipes.problem))
  rows[#rows + 1] = { "" }
  self:wrap(rows, "", "That is all. Machines, monitors, pocket computers and limits are extras: see Machines and More.", colours.lightGrey)
  self:list(self:buttons(top, { { " Done ", function() self:turn("Items") end, colours.green } }) + 1, bottom, rows)
end

function UI:drawTabs(w, h)
  local stopped, tabs = self.core.store.cfg.stopped, {}
  self.small = w < 34
  for _, t in ipairs(TABS) do
    tabs[#tabs + 1] = { " " .. t .. " ", function() self:turn(t) end, (self.tab == t or t == "More" and UNDER[self.tab]) and colours.blue or colours.grey }
  end
  tabs[#tabs + 1] = { stopped and " RESUME ALL " or " STOP ", function() self:act(nil, "stop", not stopped) end, stopped and colours.green or colours.red }
  if self.small then
    -- One line instead of four: the tabs are behind a button.
    if self.menu then
      for i, t in ipairs(tabs) do self:button(1, i, t[1] .. (" "):rep(math.max(0, w - #t[1])), t[2], nil, t[3]) end
      return
    end
    local x = self:button(1, 1, " Menu ", function() self.menu = true end, nil, colours.grey)
    self:text(x, 1, self.tab .. (stopped and " STOPPED" or ""), stopped and colours.red or colours.yellow)
  end
  local head = self.small and 1 or self:buttons(1, tabs)
  local top, bottom = head + 2, h - 1
  if self.typing and self.name then bottom = self:keyboard(h) end
  if self.sel then self:detail(top - 1, bottom)
  else
    if self.tab == "Items" then
      self:row(head + 1, "Find: " .. self.query .. "_", self.query ~= "" and "[x]" or "", function(cx)
        if cx > w - 3 and self.query ~= "" then self.query, self.scroll = "", 0 else self.typing = not self.typing end
      end, colours.yellow)
    end
    if self.tab == "Items" then self:items(top, bottom)
    elseif self.tab == "More" then self:pages(top - 1, bottom)
    elseif self.tab == "Stock" then self:stock(top - 1, bottom)
    elseif self.tab == "Jobs" then self:jobsTab(top - 1, bottom)
    elseif self.tab == "Machines" then self:machines(top - 1, bottom)
    elseif self.tab == "Refinery" then self:refinery(top - 1, bottom)
    elseif self.tab == "Stats" then self:stats(top - 1, bottom)
    elseif self.tab == "Storage" then self:storage(top - 1, bottom)
    elseif self.tab == "Network" then self:network(top - 1, bottom)
    elseif self.tab == "Security" then self:security(top - 1, bottom)
    else self:setup(top - 1, bottom) end
  end
end

function UI:type(ch)
  if self.form then return self:formType(ch) end
  if self:inWizard() then return self.wizard:type(ch) end
  if self.tab == "Security" and not self.sel then return self:secType(ch) end
  if self.sel then
    if ch:match("%d") then
      self.amount = tonumber((self.typed or "") .. ch) or 1
      self.typed = tostring(self.amount)
      if self.amount > 1000000 then self.amount, self.typed = 1000000, "1000000" end
      self.amount, self.plan = math.max(1, self.amount), nil
    end
    return
  end
  if self.tab == "Items" then self.query, self.scroll = self.query .. ch:lower(), 0 end
end

function UI:erase()
  if self.form then return self:formErase() end
  if self:inWizard() then return self.wizard:erase() end
  if self.tab == "Security" and not self.sel then return self:secErase() end
  if self.sel then self.typed, self.amount, self.plan = nil, 1, nil
  else self.query, self.scroll = self.query:sub(1, -2), 0 end
end

function UI:click(x, y, right)
  for i = #self.hits, 1, -1 do
    local b = self.hits[i]
    if y == b.y and x >= b.x1 and x <= b.x2 then
      self.typed = nil
      return b.fn(x, y, right)
    end
  end
end

--- Deal with one event. Returns true when the screen should be redrawn.
function UI:handle(e, a, b, c)
  if e ~= "timer" and not e:find("^csn_") then C.stir(e, a, b, c) end
  local mine = not self.name or self.remote
  -- Somebody is there: only then does the session go on.
  if self.session and (mine and (e == "mouse_click" or e == "char" or e == "key" or e == "mouse_scroll") or e == "monitor_touch" and a == self.name) then self.core.guard:touch(self.session) end
  if e == "csn_draw" or e == "term_resize" or e == "monitor_resize" then return true
  elseif self.name and e == "monitor_touch" and a == self.name then self:click(b, c)
  elseif mine and e == "mouse_click" then self:click(b, c, a == 2)
  elseif mine and e == "mouse_scroll" then self.scroll = self.scroll + a * 3
  elseif mine and e == "char" then self:type(a)
  elseif mine and e == "key" and self.form and self:formKey(a) then return true
  elseif mine and e == "key" and not self.form and self:inWizard() and self.wizard:key(a) then return true
  elseif mine and e == "key" and a == keys.backspace then self:erase()
  elseif mine and e == "key" and a == keys.pageDown then self.scroll = self.scroll + (self.page or 5)
  elseif mine and e == "key" and a == keys.pageUp then self.scroll = self.scroll - (self.page or 5)
  else return false end
  return true
end

function UI:run()
  self:draw()
  local timer = os.startTimer(1)
  while true do
    local e, a, b, c = os.pullEvent()
    if e == "timer" and a == timer then timer = os.startTimer(1) self:draw()
    elseif self:handle(e, a, b, c) then self:draw() end
  end
end

return UI
