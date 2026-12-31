-- The touch terminal. One copy runs for the computer, one for each advanced monitor and one
-- for each terminal computer on the cable (those only show what is drawn here).
local U = require("csn.util")
local recipeLib = require("csn.recipes")
local Wizard = require("csn.wizard")
local UI = {}
UI.__index = UI

local TABS = { "Items", "Craft", "Jobs", "Machines", "Storage", "Network", "Setup" }
-- Dark steel and brass.
UI.THEME = { [colours.black] = 0x15181c, [colours.grey] = 0x3a4048, [colours.lightGrey] = 0x8d949c,
  [colours.white] = 0xe8e4da, [colours.blue] = 0x9a6a2c, [colours.yellow] = 0xe0b354, [colours.orange] = 0xe8853a,
  [colours.green] = 0x4a7d3c, [colours.lime] = 0x9ccf6a, [colours.red] = 0xb8392e, [colours.lightBlue] = 0x7cc4d8 }
function UI.paint(t) for c, rgb in pairs(UI.THEME) do t.setPaletteColour(c, rgb) end end
local KEYS = { "1234567890", "qwertyuiop", "asdfghjkl_", "zxcvbnm :" }

--- core: { store, jobs, recipes, workers, run(fn), status() }
function UI.new(core, screen, name)
  if name and screen.setTextScale then screen.setTextScale(core.store.cfg.scale or 0.5) end
  return setmetatable({ core = core, screen = screen, name = name, tab = "Items", query = "", scroll = 0, amount = 1 }, UI)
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

function UI:list(top, bottom, rows)
  self.page = bottom - top + 1
  self.scroll = math.max(0, math.min(self.scroll, #rows - self.page))
  for i = 1, self.page do
    local r = rows[i + self.scroll]
    if r then self:row(top + i - 1, r[1], r[2], r[3], r[4]) end
  end
  if #rows > self.page then
    self.more = ("%d-%d of %d"):format(self.scroll + 1, math.min(#rows, self.scroll + self.page), #rows)
  end
end

local function wordsMatch(text, query)
  for w in query:lower():gmatch("%S+") do if not text:find(w, 1, true) then return false end end
  return true
end

function UI:open(key) self.sel, self.amount, self.plan, self.how, self.typing, self.scroll = key, 1, nil, nil, false, 0 end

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

function UI:items(top, bottom)
  local rows, store, jobs = {}, self.core.store, self.core.jobs
  local sort = {}
  for k, n in pairs(store.live) do sort[#sort + 1] = { k, n } end
  for k in pairs(store.away) do if not store.live[k] then sort[#sort + 1] = { k, 0 } end end
  table.sort(sort, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  for _, e in ipairs(sort) do
    local k, n = e[1], e[2]
    if wordsMatch(k .. " " .. U.pretty(k):lower(), self.query) then
      local value = k:sub(1, 1) == "~" and U.count(n) .. " mB" or U.count(n)
      if store.away[k] then value = "(+" .. U.count(store.away[k]) .. " offline) " .. value end
      rows[#rows + 1] = { U.pretty(k), value, function() self:open(k) end,
        k:sub(1, 1) == "~" and colours.lightBlue or (jobs.held[k] and colours.yellow or nil) }
    end
  end
  if #rows == 0 then rows[1] = { store.scans == 0 and "Looking at the storage..." or "Nothing found" } end
  self:list(top, bottom, rows)
end

function UI:craft(top, bottom)
  local rows, recipes = {}, self.core.recipes
  if not recipes.manifest then rows[1] = { "No recipes: " .. tostring(recipes.problem) }
  elseif #self.query < 2 then rows[1] = { "Type what you want to make" }
  else
    if self.foundFor ~= self.query then self.found, self.foundFor = recipes:search(self.query, 200), self.query end
    for _, h in ipairs(self.found) do
      local k = (h.kind == "fluid" and "~" or "") .. h.id
      if not h.id:find("@", 1, true) then
        rows[#rows + 1] = { U.pretty(k), U.count(self.core.store:count(k)), function() self:open(k) end }
      end
    end
    if #rows == 0 then rows[1] = { "No recipe matches" } end
  end
  self:list(top, bottom, rows)
end

function UI:jobsTab(top, bottom)
  local rows, jobs = {}, self.core.jobs
  for _, j in ipairs(jobs.state.jobs) do
    local left = j.made .. "/" .. j.count
    rows[#rows + 1] = { "#" .. j.id .. " " .. U.pretty(j.key), left, function() self.job = j end,
      j.state == "paused" and colours.red or colours.white }
    rows[#rows + 1] = { "   " .. (j.cancel and "cancelling" or j.note or (#j.tasks > 0 and #j.tasks .. " working" or "starting")), nil,
      function() self.job = j end, colours.lightGrey }
  end
  if #rows == 0 then rows[1] = { "No jobs. " .. (jobs.lastDone and "Last: " .. jobs.lastDone or "") } end
  if self.job and not self.job.gone then
    local x = self:button(1, bottom, " Resume #" .. self.job.id .. " ", function() jobs:resume(self.job) end, nil, colours.green)
    self:button(x, bottom, self.job.cancel and " Stop now " or " Cancel ", function()
      local j = self.job
      if j.cancel or #j.tasks == 0 then self.job = nil end
      jobs:cancel(j)
    end, nil, colours.red)
    bottom = bottom - 1
  end
  self:list(top, bottom, rows)
end

local function sorted(t)
  local names = {}
  for n in pairs(t) do names[#names + 1] = n end
  table.sort(names)
  return names
end

-- Set up a new machine, or change one (name).
function UI:setupMachine(name)
  local w = name and self.core.workers[name]
  self.pick, self.scroll = nil, 0
  local wizard
  local host = setmetatable({ close = function() if self.wizard == wizard then self.wizard, self.scroll, self.typing = nil, 0, false end end }, { __index = self.core.machineHost(name) })
  wizard = Wizard.new(host, w and w.cfg, w and not w.here and name or nil)
  self.wizard = wizard
end
function UI:inWizard() return self.wizard and self.tab == "Machines" and not self.sel and self.wizard end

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
        local ok, err = core.forget(self.pick)
        if ok then self.pick = nil else self:say(err) end
      end, colours.red }
    end
    local y = self:buttons(top + 1, list) + 2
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
      if w.lack or w.stuck then rows[#rows + 1] = { w.lack or w.stuck, nil, nil, colours.orange } end
      for _, n in ipairs(U.blocks({ input = c.input, fluidIn = c.fluidIn })) do rows[#rows + 1] = { "In", n } end
      for _, n in ipairs(U.blocks({ output = c.output, fluidOut = c.fluidOut }, false)) do rows[#rows + 1] = { "Out", n } end
    end
    return self:list(y, bottom, rows)
  end
  local rows, doing = {}, {}
  for _, j in ipairs(core.jobs.state.jobs) do
    for _, t in ipairs(j.tasks) do doing[t.w] = t.runs .. "x " .. U.pretty(j.steps[t.step].main) end
  end
  for _, n in ipairs(sorted(core.workers)) do
    local m, on = core.workers[n], core.jobs:online(n)
    local what = m.role == "turtle" and "crafting" or Wizard.kindName(m.cfg)
    rows[#rows + 1] = { (m.cfg and m.cfg.label or n) .. "  " .. what, not on and "offline" or m.conflict and "conflict" or m.off and "no power" or m.lack and "needs supplies" or doing[n] or m.ready == false and "not turning" or "idle",
      function() self.pick = n end, (not on or m.conflict) and colours.red or doing[n] and colours.lime or nil }
  end
  if #rows == 0 then rows[1] = { "No turtles or machines yet." } end
  self:buttons(top, { { " + Add a machine ", function() self:setupMachine() end, colours.green } })
  self:list(top + 1, bottom, rows)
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
        list[#list + 1] = { " " .. r .. " ", function() store:setRole(n, r) end, r == now and colours.blue or colours.grey }
      end
      y = self:buttons(y, list) + 1
      local p = store.cfg.prio[n] or 0
      y = self:buttons(y, { { " - ", function() store:setPriority(n, p - 1) end }, { " + ", function() store:setPriority(n, p + 1) end } })
      self:text(9, y, "Priority " .. p .. " (higher fills first)")
    else
      y = self:buttons(y, list)
      self:text(9, y, "Reserved by a machine controller")
    end
    local rows = { { "Used as", inv.role .. (inv.online == false and " (offline)" or "") } }
    local sum = {}
    for _, s in pairs(inv.slots) do sum[s.k] = (sum[s.k] or 0) + s.n end
    for _, k in ipairs(sorted(sum)) do rows[#rows + 1] = { "  " .. U.pretty(k), U.count(sum[k]) } end
    return self:list(y + 2, bottom, rows)
  end
  local rows = {}
  for _, n in ipairs(sorted(store.invs)) do
    local i, alias = store.invs[n], store:aliasOf(store.invs[n])
    local p = store.cfg.prio[n]
    rows[#rows + 1] = { n, (p and "p" .. p .. " " or "") .. (alias and "same as " .. alias or i.role .. (i.online == false and " (offline)" or "")),
      function() self.pick = n end, i.online == false and colours.red or (i.role == "unused" and colours.lightGrey or nil) }
  end
  if #rows == 0 then rows[1] = { "Nothing on the cable. Are the modems red?" } end
  self:list(top, bottom, rows)
end

function UI:network(top, bottom)
  local core, store = self.core, self.core.store
  local on, off, workers = 0, 0, 0
  for _, i in pairs(store.invs) do if i.online then on = on + 1 elseif i.online == false then off = off + 1 end end
  for n in pairs(core.workers) do if core.jobs:online(n) then workers = workers + 1 end end
  local r = core.recipes
  local rows = { { "PROBLEMS", nil, nil, colours.yellow } }
  for _, p in ipairs(core.problems()) do
    local line = "-"
    for word in p:gmatch("%S+") do
      if #line + #word + 1 > self.w - 1 and #line > 2 then
        rows[#rows + 1] = { line, nil, nil, colours.orange }
        line = " "
      end
      line = line .. " " .. word
    end
    rows[#rows + 1] = { line, nil, nil, colours.orange }
  end
  if #rows == 1 then rows[2] = { "  none", nil, nil, colours.lime } end
  if next(core.jobs.gauges) then rows[#rows + 1] = { "POWER", nil, nil, colours.yellow } end
  for _, n in ipairs(sorted(core.jobs.gauges)) do
    local g = core.jobs.gauges[n]
    rows[#rows + 1] = { "  " .. n, g.text, nil, not g.on and colours.red or nil }
  end
  for _, x in ipairs({
    { "NETWORK", nil, nil, colours.yellow },
    { "  Blocks answering", tostring(on) }, { "  Blocks offline", tostring(off), nil, off > 0 and colours.red or nil },
    { "  Workers online", tostring(workers) }, { "  Terminals", tostring(core.terminals()) },
    { "  Last look took", ("%.1f s"):format(store.took or 0) },
    { "RECIPES", nil, nil, colours.yellow },
    { "  Pack", r.manifest and r.manifest.name or "not loaded" },
    { "  Saved here", r.saved or "as needed" },
    { "  Source", r.manifest and (r.stale and "saved copy: " .. tostring(r.stale) or "GitHub") or tostring(r.problem) },
    { "COMPUTER", nil, nil, colours.yellow },
    { "  CSN version", U.VERSION }, { "  Computer id", tostring(os.getComputerID()) },
    { "  Free disk", U.count(fs.getFreeSpace("/")) .. " bytes" },
  }) do rows[#rows + 1] = x end
  self:list(top, bottom, rows)
end

function UI:setup(top, bottom)
  local core, cfg = self.core, self.core.store.cfg
  local rows = { { "KEEP IN STOCK", nil, nil, colours.yellow } }
  for _, k in ipairs(sorted(cfg.stock)) do
    rows[#rows + 1] = { "  " .. U.pretty(k) .. ": " .. (core.notes[k] or "ok"), U.count(core.store:count(k)) .. "/" .. U.count(cfg.stock[k]),
      function() self:open(k) end, core.notes[k] and colours.orange or colours.lime }
  end
  if #rows == 1 then rows[2] = { "  Nothing. Open an item, set an amount, tap Keep." } end
  rows[#rows + 1] = { "RECIPE PACK", nil, nil, colours.yellow }
  if self.packs then
    for _, name in ipairs(sorted(self.packs)) do
      rows[#rows + 1] = { "  " .. self.packs[name].name, name == core.recipes.name and "in use" or "tap to use", function()
        if name == core.recipes.name then return end
        if #core.jobs.state.jobs > 0 then return self:say("Finish or cancel all jobs first") end
        settings.set("csn.pack", name) settings.save() os.reboot()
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
    cfg.scan = s < 5 and 5 or s < 10 and 10 or s < 30 and 30 or 3
    core.save()
  end }
  rows[#rows + 1] = { "  Monitor text size", (cfg.scale or 0.5) .. " (tap, then restart)", function()
    cfg.scale = (cfg.scale or 0.5) % 2 + 0.5
    core.save()
  end }
  rows[#rows + 1] = { "  Restart CSN", "tap", function() os.reboot() end }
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
  local x = self:button(1, top + 4, " -" .. unit[2] .. " ", change(-unit[2]))
  x = self:button(x, top + 4, " -" .. unit[1] .. " ", change(-unit[1]))
  self:text(x, top + 4, tostring(self.amount), colours.yellow)
  x = x + #tostring(self.amount) + 1
  x = self:button(x, top + 4, " +" .. unit[1] .. " ", change(unit[1]))
  self:button(x, top + 4, " +" .. unit[2] .. " ", change(unit[2]))
  local cfg, list = core.store.cfg, { { " Back ", function() self.sel, self.plan, self.how = nil, nil, nil end, colours.grey } }
  if free > 0 then
    list[#list + 1] = { " Send ", function()
      local want = math.min(self.amount, core.jobs:free(k))
      self:work("Sending...", function()
        local sent, why = core.store:deliver(k, want)
        self:say("Sent " .. sent .. (why and ": " .. why or ""))
      end)
    end, colours.green }
  end
  if core.recipes.manifest then
    list[#list + 1] = { " Craft ", function()
      self:work("Working it out...", function()
        local p, err = core.jobs:plan(k, self.amount)
        if self.sel ~= k then return end
        if not p then self:say("Could not get recipes: " .. err) return end
        self.plan, self.how, self.message = p, nil, nil
      end)
    end }
    list[#list + 1] = { " Recipe ", function()
      self:work("Fetching...", function()
        local how, err = core.recipes:make((k:gsub("^~", "")), fluid and "fluid" or "item", true)
        if self.sel ~= k then return end
        if not how then self:say("Could not get recipes: " .. err) return end
        self.how, self.plan, self.message, self.scroll = how, nil, nil, 0
      end)
    end }
    local keep = cfg.stock[k]
    list[#list + 1] = { keep and " Keep: " .. keep .. " [x] " or " Keep ", function()
      cfg.stock[k] = not keep and self.amount or nil
      core.notes[k] = nil
      core.save()
      self:say(keep and "No longer kept in stock" or "Will keep at least " .. self.amount .. " in stock")
    end, keep and colours.green or colours.blue }
  end
  local p = self.plan
  if p and p.craftable and not next(p.missing) then
    list[#list + 1] = { " Start ", function()
      self:work("Starting...", function()
        local job, err = core.jobs:start(k, self.amount)
        if job then self.sel, self.plan, self.tab = nil, nil, "Jobs" self:say("Started job #" .. job.id)
        else self.plan = nil self:say(err) end
      end)
    end, colours.green }
  end
  local y = self:buttons(top + 6, list) + 2
  if self.how then return self:list(y, bottom, self:recipeRows(self.how)) end
  if not p then return end
  local rows = {}
  if not p.craftable then
    rows[1] = { "No worker here can make this", nil, nil, colours.red }
  elseif next(p.missing) then
    rows[1] = { p.tooBig and "Too complicated to plan fully. Missing:" or "Missing:", nil, nil, colours.red }
    for m, n in pairs(p.missing) do rows[#rows + 1] = { "  " .. U.pretty(m), U.count(n), nil, colours.red } end
  else
    rows[1] = { "Uses:", nil, nil, colours.lime }
    for m, n in pairs(p.use) do rows[#rows + 1] = { "  " .. U.pretty(m), U.count(n) } end
  end
  if #p.steps > 0 then rows[#rows + 1] = { "Steps:", nil, nil, colours.lime } end
  for _, s in ipairs(p.steps) do
    rows[#rows + 1] = { "  " .. U.pretty(s.outs[1].k) .. " (" .. s.m:gsub("^create:", "") .. ")", U.count(s.outs[1].n * s.runs) }
  end
  self:list(y, bottom, rows)
end

function UI:draw() self:frame(self.drawTabs) end

--- Start a clean page, let body(self) fill it, and show it in one go.
function UI:frame(body)
  local w, h = self.screen.getSize()
  if not self.win or w ~= self.w or h ~= self.h then
    self.win, self.w, self.h = window.create(self.screen, 1, 1, w, h, false), w, h
    UI.paint(self.win)
  end
  self.win.setVisible(false)
  self.win.setBackgroundColour(colours.black)
  self.win.clear()
  self.hits, self.more = {}, nil
  body(self, w, h)
  if self.message and os.clock() - self.messageAt > 8 and not self.working then self.message = nil end
  local warning = self.core.status()
  self:text(1, h, clip(self.message or warning or "", w - 12), (not self.message and warning) and colours.orange or colours.lime)
  if self.more then
    self:button(w - 6, h, " ^ ", function() self.scroll = self.scroll - self.page end)
    self:button(w - 2, h, " v ", function() self.scroll = self.scroll + self.page end)
  end
  self.win.setVisible(true)
end

function UI:drawTabs(w, h)
  local stopped, tabs = self.core.store.cfg.stopped, {}
  for _, t in ipairs(TABS) do
    tabs[#tabs + 1] = { " " .. t .. " ", function()
      self.tab, self.sel, self.plan, self.how, self.scroll, self.job, self.pick, self.packs = t, nil, nil, nil, 0, nil, nil, nil
      self.query, self.typing = "", false
    end, self.tab == t and colours.blue or colours.grey }
  end
  tabs[#tabs + 1] = { stopped and " RESUME ALL " or " STOP ", function() self.core.stop(not stopped) end, stopped and colours.green or colours.red }
  local head = self:buttons(1, tabs)
  local top, bottom = head + 2, h - 1
  if self.typing and self.name then
    for i, row in ipairs(KEYS) do
      local y = h - #KEYS - 1 + i
      for c = 1, #row do
        local ch = row:sub(c, c)
        self:button(c * 2 - 1, y, ch, function() self:type(ch) end, nil, colours.grey)
      end
    end
    self:button(22, h - 1, "<-", function() self:erase() end, nil, colours.red)
    self:button(25, h - 1, "ok", function() self.typing = false end, nil, colours.green)
    bottom = h - #KEYS - 1
  end
  if self.sel then self:detail(top - 1, bottom)
  else
    if self.tab == "Items" or self.tab == "Craft" then
      self:row(head + 1, "Find: " .. self.query .. "_", self.query ~= "" and "[x]" or "", function(cx)
        if cx > w - 3 and self.query ~= "" then self.query, self.scroll = "", 0 else self.typing = not self.typing end
      end, colours.yellow)
    end
    if self.tab == "Items" then self:items(top, bottom)
    elseif self.tab == "Craft" then self:craft(top, bottom)
    elseif self.tab == "Jobs" then self:jobsTab(top - 1, bottom)
    elseif self.tab == "Machines" then self:machines(top - 1, bottom)
    elseif self.tab == "Storage" then self:storage(top - 1, bottom)
    elseif self.tab == "Network" then self:network(top - 1, bottom)
    else self:setup(top - 1, bottom) end
  end
end

function UI:type(ch)
  if self:inWizard() then return self.wizard:type(ch) end
  if self.sel then
    if ch:match("%d") then
      self.amount = tonumber((self.typed or "") .. ch) or 1
      self.typed = tostring(self.amount)
      if self.amount > 100000 then self.amount, self.typed = 100000, "100000" end
      self.amount, self.plan = math.max(1, self.amount), nil
    end
    return
  end
  if self.tab == "Items" or self.tab == "Craft" then self.query, self.scroll = self.query .. ch:lower(), 0 end
end

function UI:erase()
  if self:inWizard() then return self.wizard:erase() end
  if self.sel then self.typed, self.amount, self.plan = nil, 1, nil
  else self.query, self.scroll = self.query:sub(1, -2), 0 end
end

function UI:click(x, y)
  for i = #self.hits, 1, -1 do
    local b = self.hits[i]
    if y == b.y and x >= b.x1 and x <= b.x2 then
      self.typed = nil
      return b.fn(x, y)
    end
  end
end

--- Deal with one event. Returns true when the screen should be redrawn.
function UI:handle(e, a, b, c)
  local mine = not self.name or self.remote
  if e == "csn_draw" or e == "term_resize" or e == "monitor_resize" then return true
  elseif self.name and e == "monitor_touch" and a == self.name then self:click(b, c)
  elseif mine and e == "mouse_click" then self:click(b, c)
  elseif mine and e == "mouse_scroll" then self.scroll = self.scroll + a * 3
  elseif mine and e == "char" then self:type(a)
  elseif mine and e == "key" and self:inWizard() and self.wizard:key(a) then return true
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
