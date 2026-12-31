-- The touch terminal. One copy runs for the computer and one for each advanced monitor.
local U = require("csn.util")
local UI = {}
UI.__index = UI

local TABS = { "Items", "Craft", "Jobs", "System" }
local KEYS = { "1234567890", "qwertyuiop", "asdfghjkl_", "zxcvbnm :" }

--- core: { store, jobs, recipes, workers, run(fn), status() }
function UI.new(core, screen, name)
  if name and screen.setTextScale then screen.setTextScale(0.5) end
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

function UI:open(key) self.sel, self.amount, self.plan, self.typing = key, 1, nil, false end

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

function UI:system(top, bottom)
  local rows, core = {}, self.core
  rows[1] = { "BLOCKS  tap to change what a block is for", nil, nil, colours.yellow }
  local names = {}
  for n in pairs(core.store.invs) do names[#names + 1] = n end
  table.sort(names)
  for _, n in ipairs(names) do
    local inv = core.store.invs[n]
    local alias = core.store:aliasOf(inv)
    rows[#rows + 1] = { n, alias and "same as " .. alias or inv.role .. (inv.online == false and " (offline)" or ""), function()
      if inv.role == "machine" then return self:say("This belongs to a machine controller") end
      local roles, now = core.store.ROLES, core.store.cfg.roles[n] or "auto"
      for i, r in ipairs(roles) do
        if r == now then core.store:setRole(n, roles[i % #roles + 1]) break end
      end
    end, inv.online == false and colours.red or (inv.role == "unused" and colours.grey or nil) }
  end
  rows[#rows + 1] = { "WORKERS", nil, nil, colours.yellow }
  local none = true
  for n, w in pairs(core.workers) do
    none = false
    local on = core.jobs:online(n)
    rows[#rows + 1] = { n, on and (w.role == "machine" and table.concat(w.cfg.m, ",") or w.role) or "offline (tap to forget)",
      not on and function() core.forget(n) end or nil, not on and colours.red or nil }
  end
  if none then rows[#rows + 1] = { "none yet" } end
  local r = core.recipes
  rows[#rows + 1] = { "RECIPES", r.manifest and r.manifest.name .. (r.stale and " (saved copy)" or "") or "not loaded", nil, colours.yellow }
  self:list(top, bottom, rows)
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
  x = self:button(1, top + 6, " Back ", function() self.sel, self.plan = nil, nil end, nil, colours.grey)
  if free > 0 then
    x = self:button(x, top + 6, " Send ", function()
      local want = math.min(self.amount, core.jobs:free(k))
      self:work("Sending...", function()
        local sent, why = core.store:deliver(k, want)
        self:say("Sent " .. sent .. (why and ": " .. why or ""))
      end)
    end, nil, colours.green)
  end
  if core.recipes.manifest then
    x = self:button(x, top + 6, " Craft ", function()
      self:work("Working it out...", function()
        local p, err = core.jobs:plan(k, self.amount)
        if self.sel ~= k then return end
        if not p then self:say("Could not get recipes: " .. err) return end
        self.plan, self.message = p, nil
      end)
    end)
  end
  local p, y = self.plan, top + 8
  if not p then return end
  local rows = {}
  if not p.craftable then
    rows[1] = { "No worker here can make this", nil, nil, colours.red }
  elseif next(p.missing) then
    rows[1] = { p.tooBig and "Too complicated to plan fully. Missing:" or "Missing:", nil, nil, colours.red }
    for m, n in pairs(p.missing) do rows[#rows + 1] = { "  " .. U.pretty(m), U.count(n), nil, colours.red } end
  else
    self:button(x, top + 6, " Start ", function()
      self:work("Starting...", function()
        local job, err = core.jobs:start(k, self.amount)
        if job then self.sel, self.plan, self.tab = nil, nil, "Jobs" self:say("Started job #" .. job.id)
        else self.plan = nil self:say(err) end
      end)
    end, nil, colours.green)
    rows[1] = { "Uses:", nil, nil, colours.lime }
    for m, n in pairs(p.use) do rows[#rows + 1] = { "  " .. U.pretty(m), U.count(n) } end
  end
  if #p.steps > 0 then rows[#rows + 1] = { "Steps:", nil, nil, colours.lime } end
  for _, s in ipairs(p.steps) do
    rows[#rows + 1] = { "  " .. U.pretty(s.outs[1].k) .. " (" .. s.m:gsub("^create:", "") .. ")", U.count(s.outs[1].n * s.runs) }
  end
  self:list(y, bottom, rows)
end

function UI:draw()
  local w, h = self.screen.getSize()
  if not self.win or w ~= self.w or h ~= self.h then
    self.win, self.w, self.h = window.create(self.screen, 1, 1, w, h, false), w, h
  end
  self.win.setVisible(false)
  self.win.setBackgroundColour(colours.black)
  self.win.clear()
  self.hits, self.more = {}, nil
  local x = 1
  for _, t in ipairs(TABS) do
    x = self:button(x, 1, " " .. t .. " ", function()
      self.tab, self.sel, self.plan, self.scroll, self.job = t, nil, nil, 0, nil
      self.query, self.typing = "", false
    end, nil, self.tab == t and colours.blue or colours.grey)
  end
  local top, bottom = 3, h - 1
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
      self:row(2, "Find: " .. self.query .. "_", self.query ~= "" and "[x]" or "", function(cx)
        if cx > w - 3 and self.query ~= "" then self.query, self.scroll = "", 0 else self.typing = not self.typing end
      end, colours.yellow)
    end
    if self.tab == "Items" then self:items(top, bottom)
    elseif self.tab == "Craft" then self:craft(top, bottom)
    elseif self.tab == "Jobs" then self:jobsTab(top, bottom)
    else self:system(top, bottom) end
  end
  if self.message and os.clock() - self.messageAt > 8 and not self.working then self.message = nil end
  local warning = self.core.status()
  self:text(1, h, clip(self.message or warning or "", w - 12), (not self.message and warning) and colours.orange or colours.lime)
  if self.more then
    self:button(w - 6, h, " ^ ", function() self.scroll = self.scroll - self.page end)
    self:button(w - 2, h, " v ", function() self.scroll = self.scroll + self.page end)
  end
  self.win.setVisible(true)
end

function UI:type(ch)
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

function UI:run()
  self:draw()
  local timer = os.startTimer(1)
  while true do
    local e, a, b, c = os.pullEvent()
    local draw = true
    if e == "timer" and a == timer then timer = os.startTimer(1)
    elseif e == "csn_draw" or e == "term_resize" or e == "monitor_resize" then -- just redraw
    elseif self.name and e == "monitor_touch" and a == self.name then self:click(b, c)
    elseif not self.name and e == "mouse_click" then self:click(b, c)
    elseif not self.name and e == "mouse_scroll" then self.scroll = self.scroll + a * 3
    elseif not self.name and e == "char" then self:type(a)
    elseif not self.name and e == "key" and a == keys.backspace then self:erase()
    elseif not self.name and e == "key" and a == keys.pageDown then self.scroll = self.scroll + (self.page or 5)
    elseif not self.name and e == "key" and a == keys.pageUp then self.scroll = self.scroll - (self.page or 5)
    else draw = false end
    if draw then self:draw() end
  end
end

return UI
