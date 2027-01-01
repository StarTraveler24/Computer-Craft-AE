-- The security side of every screen: logging in, passwords, and the Security tab. Only shows and
-- asks; whether anything happens is decided in guard.lua.
local U = require("csn.util")
local Accounts = require("csn.accounts")
local Links = require("csn.links")
local Audit = require("csn.audit")
local Stats = require("csn.stats")
-- What to do about an incident.
local ADVICE = {
  login = "Somebody guessed at a password there. Is that screen where strangers get to? The wait between tries grows by itself.",
  forged = "Somebody sends messages without the right secret, or repeats old ones. They were refused. Nothing they send this way can get in; it can only disturb.",
  flood = "So many worthless messages that CSN stopped listening for half a minute at a time. It cannot get in this way.",
  register = "Many computers say that they want to join. Nobody has to let them in.",
  denied = "This account tried again and again what it may not do. Ask them, or lock it.",
  requests = "The device has a real secret but does not behave. Lock it and look at what runs on it.",
  moved = "An enrolled computer reports from another block. Did you move it? If not, remove it.",
  changed = "Somebody was at that computer. Look at the settings before you accept them.",
  burst = "Allowed, but much in a short time. Limits can prevent it.",
  goods = "Somebody took this out of a chest, or a hopper or another computer did. CSN sees only that it is gone, not who. Normal when you use the chests by hand: then raise the number in Settings.",
  computer = "It is on a private cable without being enrolled, and can move everything on it. Is it yours? Then enroll it, else break it.",
  cables = "Look for a modem or cable that touches both.",
  files = "Did you edit it, or go back to an older version? If not, somebody was at the controller's shell: see docs/SECURITY.md, When something happened.",
  gone = "Usually an unloaded chunk. Keep them loaded, or look whether the cable is whole.",
}
return function(UI)

local sorted = U.sorted
local MAY = { look = "only look", use = "send, fetch, craft", full = "all that the person may" }
local function clip(s, n) return #s > n and s:sub(1, math.max(0, n - 1)) .. "~" or s end
local function ago(clock) local s = os.clock() - clock return s < 90 and math.floor(s) .. " s" or s < 5400 and math.floor(s / 60 + 0.5) .. " min" or math.floor(s / 3600 + 0.5) .. " h" end

function UI:may(perm) return self.core.guard ~= nil and self.core.guard:may(self.session, perm) end

--- Ask the gate to do something. after(...) runs once it is done: at once, or after the password has
--- been typed again. Returns true, or nil and why not.
function UI:act(after, name, ...)
  local args = table.pack(...)
  local r = table.pack(self.core.guard:act(self.session, name, ...))
  if r[1] then if after then after(table.unpack(r, 2, r.n)) end os.queueEvent("csn_draw") return true end
  if r[2] == "confirm" then self:askAgain(function() self:act(after, name, table.unpack(args, 1, args.n)) end)
  else self:say(tostring(r[2])) end
  return table.unpack(r, 1, r.n)
end

--- Nothing of what one person looked at is left for the next.
function UI:logout(why)
  if self.session then self.core.guard:leave(self.session, why) end
  self.session, self.form, self.sel, self.plan, self.how, self.job, self.pick, self.packs, self.found, self.wizard, self.sec, self.to, self.order, self.guide, self.entry, self.listFor = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
  self.tab, self.query, self.scroll, self.amount, self.typing, self.menu, self.message = "Items", "", 0, 1, false, false, nil
end

-- ------------------------------------------------------------- pages to fill in

--- form: { title =, text =, code =, fields = { { label, text, secret } }, button =, go = fn(values), cancel = fn, more = { { text, fn } } }
function UI:ask(form) form.cur = 1 for _, f in ipairs(form.fields) do f[2] = f[2] or "" end self.form, self.scroll, self.caps = form, 0, false end
function UI:finishForm()
  local form = self.form
  if self.working then return end
  local v = {}
  for i, f in ipairs(form.fields) do v[i] = f[2] end
  self:work(form.wait or "One moment...", function()
    self.message = nil
    local ok, why = form.go(v)
    if not ok then
      for i, f in ipairs(form.fields) do if f[3] then f[2] = "" form.cur = math.min(form.cur, i) end end
      if why then self:say(why) end
    end
  end)
end
function UI:drawForm(w, h)
  local form, y = self.form, 1
  self.small = w < 34
  local bottom = h - 1
  if self.name and #form.fields > 0 then bottom = self:keyboard(h, true) end
  self:text(1, y, clip(form.title, w), colours.yellow)
  local rows = {}
  if form.text then self:wrap(rows, "", form.text) end
  for _, r in ipairs(rows) do y = y + 1 self:text(1, y, r[1], r[4]) end
  y = y + 2
  if form.code then self:text(1, y, form.code, colours.lime) y = y + 2 end
  for i, f in ipairs(form.fields) do
    local text = f[3] and ("*"):rep(#f[2]) or f[2]
    if #text > w - #f[1] - 4 then text = text:sub(-(w - #f[1] - 4)) end
    self:row(y, (i == form.cur and ">" or " ") .. f[1] .. ": " .. text .. (i == form.cur and "_" or ""), nil, function() form.cur = i end, i == form.cur and colours.yellow or nil)
    y = y + 1
  end
  local list = { { " " .. (form.button or "OK") .. " ", function() self:finishForm() end, colours.green } }
  if form.cancel then list[2] = { " Cancel ", function() if not self.working then form.cancel() end end, colours.grey } end
  for _, m in ipairs(form.more or {}) do list[#list + 1] = m end
  self:buttons(math.min(y + (#form.fields > 0 and 1 or 0), bottom), list)
end
function UI:formType(ch) local f = self.form.fields[self.form.cur] if f and #f[2] < 64 and not self.working then f[2] = f[2] .. ch end end
function UI:formErase() local f = self.form.fields[self.form.cur] if f and not self.working then f[2] = f[2]:sub(1, -2) end end
function UI:formKey(k)
  local form = self.form
  if k == keys.enter then
    if form.cur < #form.fields then form.cur = form.cur + 1 else self:finishForm() end
  elseif k == keys.tab or k == keys.down then form.cur = form.cur % math.max(1, #form.fields) + 1
  elseif k == keys.up then form.cur = (form.cur - 2) % math.max(1, #form.fields) + 1
  else return false end
  return true
end
--- Show something once. It is gone when the page is left.
function UI:show(title, text, code, after)
  self:ask({ title = title, text = text, code = code, fields = {}, button = "Done, I noted it", go = function() self.form = nil if after then after() end return true end })
end

-- ------------------------------------------------------------- logging in

function UI:welcome()
  local guard = self.core.guard
  if guard.accounts.damaged then return self:ask({ title = "CSN is locked", text = "The accounts file is damaged and so is its copy. See docs/SECURITY.md, Recovery.", fields = {}, go = function() return true end }) end
  if guard.accounts:empty() then
    if self.place.kind ~= "own" then
      return self:ask({ title = "CSN has no owner yet", text = "Register at the controller's own screen first. Storage and jobs go on meanwhile.", fields = {}, go = function() self.form = nil return true end })
    end
    return self:ask({ title = "Who owns this CSN?", text = "Register the owner. Until then nobody can use a screen; storage and jobs go on. Choose a password you use nowhere else: 4 characters or more (12+ recommended).",
      fields = { { "Name" }, { "Password", nil, true }, { "Again", nil, true } }, button = "Register", go = function(v)
        if v[2] ~= v[3] then return nil, "The passwords differ" end
        local s, code = guard:register(self.place, v[1], v[2])
        if not s then return nil, code end
        self.session = s
        -- A new installation: go through the basics next.
        local store = self.core.store
        local fresh = not next(self.core.workers) and #store:withRole("deposit") == 0 and #store:withRole("output") == 0
        self:recoveryPage(code, fresh and function() self:turn("Setup") self.guide = {} end)
        return true
      end })
  end
  local more = self.place.kind == "own" and { { " Lost the password ", function() self:recovery() end, colours.grey } } or nil
  self:ask({ title = "CSN: log in", fields = { { "Name", self.lastName }, { "Password", nil, true } }, button = "Log in", wait = "Checking...", more = more, go = function(v)
    local s, why = guard:login(self.place, v[1], v[2])
    if not s then return nil, why end
    self.session, self.form = s, nil
    return true
  end })
end
function UI:recoveryPage(code, after)
  self:show("The recovery code", "Write this down on paper and keep it at home. It is shown only now. With it the owner can set a new password at this screen; there is no other way.", (code:gsub("%w%w%w%w%w", "%0 ")), after)
end
function UI:recovery()
  self:ask({ title = "Lost the owner's password", text = "Type the owner's name, the recovery code and a new password. Everybody else can get a new password from an administrator.",
    fields = { { "Name" }, { "Code" }, { "New password", nil, true }, { "Again", nil, true } }, button = "Set it", cancel = function() self.form = nil end, go = function(v)
      if v[3] ~= v[4] then return nil, "The passwords differ" end
      local s, code = self.core.guard:recover(self.place, v[2], v[1], v[3])
      if not s then return nil, code end
      self.session = s
      self:recoveryPage(code)
      return true
    end })
end
function UI:ownPassword(forced)
  self:ask({ title = forced and "Set a password of your own" or "Change your password", text = forced and "The one you got works only once." or nil,
    fields = { { "Old password", nil, true }, { "New password", nil, true }, { "Again", nil, true } }, button = "Change",
    cancel = function() if forced then self:logout() else self.form = nil end end, go = function(v)
      if v[2] ~= v[3] then return nil, "The passwords differ" end
      local ok, why = self.core.guard:act(self.session, "change own password", v[1], v[2])
      if ok then self.form = nil self:say("Changed") end
      return ok, why
    end })
end
function UI:askAgain(fn)
  self:ask({ title = "Is it still you?", text = "Security settings need your password once more.", fields = { { "Password", nil, true } }, cancel = function() self.form = nil end, go = function(v)
    local ok, why = self.core.guard:confirm(self.session, v[1])
    if ok then self.form = nil fn() end
    return ok, why
  end })
end

-- ------------------------------------------------------------- the Security tab

local PAGES = {}
local LEVEL = { colours.lightBlue, colours.yellow, colours.orange, colours.red }
function UI:go(page, arg) self.sec, self.scroll, self.query, self.typing = { page = page, arg = arg }, 0, "", false end
function UI:back(page, arg) return { " Back ", function() if page then self:go(page, arg) else self.sec, self.scroll = nil, 0 end end, colours.grey } end
function UI:security(top, bottom)
  local s = self.sec or { page = "home" }
  return PAGES[s.page](self, top, bottom, s.arg)
end
local FINDS = { log = true, incidents = true } -- pages where typing searches
function UI:secType(ch)
  if self.sec and FINDS[self.sec.page] then self.query, self.scroll = (self.query .. ch:lower()):sub(1, 30), 0
  elseif ch:match("%d") and self.sec then self.sec.n = math.min(1000000000, (self.sec.n or 0) * 10 + tonumber(ch)) end
end
function UI:secErase()
  if self.sec and FINDS[self.sec.page] then self.query = self.query:sub(1, -2)
  elseif self.sec and self.sec.n then self.sec.n = math.floor(self.sec.n / 10) if self.sec.n == 0 then self.sec.n = nil end end
end

function PAGES.home(self, top, bottom)
  local core, guard = self.core, self.core.guard
  local me, held = guard:who(self.session), guard:held()
  local rows, list = {}, {}
  if held then list[1] = { " Lift the lockdown ", function() self:act(nil, "lift lockdown") end, colours.green }
  else list[1] = { " LOCKDOWN ", function() self:act(nil, "start lockdown") end, colours.red } end
  list[2] = { " My password ", function() self:ownPassword() end, colours.grey }
  local problems = guard:problems()
  rows[#rows + 1] = { me.name .. ", " .. me.role .. (self.place.kind == "air" and ", by radio" or self.place.kind == "public" and ", on a public cable" or ""),
    held and "LOCKDOWN" or guard.state.strict and "extra restrictions" or "normal", nil, held and colours.red or guard.state.strict and colours.orange or colours.lime }
  for _, p in ipairs(problems) do self:wrap(rows, "-", p, colours.orange) end
  local open, worst = core.watch:open(), nil
  local parts = {}
  for l = 4, 1, -1 do if open[l] then parts[#parts + 1] = open[l] .. " " .. core.watch.LEVELS[l] worst = worst or l end end
  local strangers, on, all, waiting = core.links:strangers(), 0, 0, #guard.state.requests + #guard.state.proposals
  for id in pairs(core.links.devices) do all = all + 1 if core.links:online(id) then on = on + 1 end end
  local people, sessions = 0, 0
  for _ in pairs(guard.accounts.users) do people = people + 1 end
  for _ in pairs(guard.sessions) do sessions = sessions + 1 end
  local function link(text, value, page, colour, perm)
    rows[#rows + 1] = { "> " .. text, value, function() if self:may(perm) then self:go(page) else self:say("Not allowed") end end, colour or colours.lightBlue }
  end
  local mine = guard.accounts:deptsOf(me)
  if #mine > 0 then
    local d = guard:deptFor(self.session, me)
    rows[#rows + 1] = { "Working for", d.name .. (#mine > 1 and " (tap to change)" or ""), #mine > 1 and function()
      for i, x in ipairs(mine) do if x == d then return self:act(nil, "work for", mine[i % #mine + 1].id) end end
    end or nil }
  end
  link("Requests to approve", tostring(waiting), "requests", waiting > 0 and colours.orange or nil, "view")
  link("Incidents", #parts > 0 and table.concat(parts, ", ") or "none open", "incidents", LEVEL[worst or 1], "records")
  link("Who took what", "", "taken", nil, "records")
  link("People", tostring(people), "people", nil, "accounts")
  local depts = 0
  for _ in pairs(guard.accounts.depts) do depts = depts + 1 end
  link("Departments", tostring(depts), "departments", nil, "accounts")
  link("Devices", on .. " of " .. all .. " here" .. (#strangers > 0 and ", " .. #strangers .. " NEW" or ""), "devices", #strangers > 0 and colours.orange or nil, "pair")
  local wrong = #core.nets:problems(core.links.heard)
  link("Networks", #core.nets.list .. (#core.nets.list == 1 and " cable" or " cables") .. (wrong > 0 and ", LOOK" or ""), "networks", wrong > 0 and colours.orange or nil, "pair")
  local points = 0
  for _, i in pairs(core.store.invs) do if i.role == "station" then points = points + 1 end end
  link("Collection points", tostring(points), "stations", nil, "storage")
  link("Who is logged in", tostring(sessions), "sessions", nil, "accounts")
  link("Security log", "", "log", nil, "records")
  link("Protected things", "", "protected", nil, "storage")
  link("Settings", "", "settings", nil, "accounts")
  local keepers, newest = core.backup:status()
  link("Backups", keepers == 0 and "none" or newest and Stats.ago(newest / 1000) or "not yet", "backups", (keepers == 0 or not newest) and colours.yellow or nil, "records")
  link("Updates", U.VERSION, "updates", nil, "update")
  if self:may("records") then
    rows[#rows + 1] = { "LAST REFUSED", nil, nil, colours.yellow }
    if not self.refused or os.clock() - self.refusedAt > 10 then self.refused, self.refusedAt = core.audit:find(function(e) return e.ok ~= 1 end, 5), os.clock() end
    for _, e in ipairs(self.refused) do self:wrap(rows, "-", Audit.show(e), colours.lightGrey) end
    if #self.refused == 0 then rows[#rows + 1] = { "  nothing" } end
  end
  self:list(self:buttons(top, list) + 1, bottom, rows)
end

function PAGES.requests(self, top, bottom)
  local rows, guard = {}, self.core.guard
  local me = self.session.user
  for _, p in ipairs(guard.state.proposals) do
    local mine = p.by == me
    if mine or guard:may(self.session, guard.ACTIONS[p.name].perm) then
      self:wrap(rows, "#" .. p.id, p.by .. " wants to: " .. p.name .. " " .. p.text, colours.yellow)
      if mine then rows[#rows + 1] = { "    waits for a second person", nil, nil, colours.lightGrey }
      else
        rows[#rows + 1] = { "    [ I agree: do it ]", nil, function() self:work("Doing it...", function()
          self:act(function(text, who) if who then self:show("Password for " .. who, "Give them this. It works once and is shown only now.", text) else self:say(text) end end, "agree", p.id)
        end) end, colours.lime }
      end
      rows[#rows + 1] = { mine and "    [ Take it back ]" or "    [ No ]", nil, function() self:act(nil, "disagree", p.id) end, colours.red }
    end
  end
  for _, r in ipairs(self:may("restricted") and guard.state.requests or {}) do
    local d = r.dept and guard.accounts.depts[r.dept]
    rows[#rows + 1] = { "#" .. r.id .. " " .. r.user .. (d and " (" .. d.name .. ")" or "") .. ": " .. r.act .. " " .. U.count(r.n) .. " " .. U.pretty(r.key), nil, nil, colours.yellow }
    self:wrap(rows, "  ", r.why, colours.lightGrey)
    rows[#rows + 1] = { "    [ Approve ]", nil, function() self:work("Doing it...", function() self:act(function(text) self:say(text) end, "approve", r.id) end) end, colours.lime }
    rows[#rows + 1] = { "    [ Reject ]", nil, function() self:act(nil, "reject", r.id) end, colours.red }
  end
  if #rows == 0 then rows[1] = { "Nothing is waiting" } end
  self:list(self:buttons(top, { self:back() }) + 1, bottom, rows)
end

function PAGES.people(self, top, bottom)
  local rows, users = {}, self.core.guard.accounts.users
  for _, k in ipairs(sorted(users)) do
    local u = users[k]
    rows[#rows + 1] = { u.name, u.locked and "LOCKED" or self.core.guard:paused(u) and "paused" or u.role .. (u.must and ", has not logged in yet" or ""), function() self:go("person", u.name) end, u.locked and colours.red or nil }
  end
  self:list(self:buttons(top, { self:back(), { " + Add somebody ", function()
    self:ask({ title = "A new account", text = "They get a password that works once, and then choose their own. They start as a member.", fields = { { "Name" } }, button = "Add", cancel = function() self.form = nil end, go = function(v)
      local pw = Accounts.temporary()
      self.form = nil
      self:act(function() self:go("person", v[1]) self:show("Password for " .. v[1], "Give them this. It works once and is shown only now.", pw) end, "add account", v[1], pw, "member")
      return true
    end })
  end, colours.green } }) + 1, bottom, rows)
end

local LIMITS = { { "items", "Items a day" }, { "once", "Items at once" }, { "fluids", "Fluids a day, mB" }, { "crafts", "Crafted a day" }, { "spend", "Used up by jobs a day" },
  { "items7", "Items a week" }, { "fluids7", "Fluids a week, mB" }, { "crafts7", "Crafted a week" }, { "spend7", "Used up by jobs a week" }, { "job", "Used up by one job" }, { "jobs", "Jobs at once" } }
local function usage(c, k) local n = k:sub(-1) == "7" and c.n7[k:sub(1, -2)] or c.n[k] return n and n > 0 and " (" .. U.count(n) .. " so far)" or "" end
function PAGES.person(self, top, bottom, name)
  local guard = self.core.guard
  local u = guard.accounts:get(name)
  if not u then return self:go("people") end
  self:text(1, top, clip(u.name .. (u.locked and " (LOCKED)" or ""), self.w), colours.yellow)
  local list = { self:back("people") }
  local paused = guard:paused(u)
  if paused then self:text(#u.name + 2, top, "paused for " .. paused .. " min", colours.orange) end
  list[2] = (u.locked or paused) and { " Unlock ", function() self:act(nil, "change account", name, "unlock") end, colours.green } or { " Lock ", function() self:act(nil, "lock account", name) end, colours.red }
  list[3] = { " New password ", function() self:work("One moment...", function()
    self:act(function(pw) self:show("Password for " .. u.name, "Give them this. It works once and is shown only now.", pw) end, "reset password", name)
  end) end }
  list[4] = { " Delete ", function() self:act(function() self:go("people") end, "delete account", name) end, colours.red }
  local rows = { { "ROLE (tap to give)", nil, nil, colours.yellow } }
  for _, r in ipairs(Accounts.ROLES) do
    rows[#rows + 1] = { "  " .. r, u.role == r and "x" or "", function() if r ~= u.role then self:act(nil, "change account", name, "role", r) end end, u.role == r and colours.lime or nil }
  end
  rows[#rows + 1] = { "MAY" .. (u.role == "custom" and " (tap to change)" or ""), nil, nil, colours.yellow }
  for _, p in ipairs(Accounts.PERMS) do
    local has = guard.accounts:can(u, p[1])
    rows[#rows + 1] = { "  " .. p[2], has and "yes" or "no", u.role == "custom" and function() self:act(nil, "change account", name, "perm", p[1], not has) end or nil, has and colours.lime or colours.lightGrey }
  end
  local n = self.sec.n
  rows[#rows + 1] = { "LIMITS (type a number, then tap)", n and U.count(n) or "none", nil, colours.yellow }
  local used = guard:counter(u.name)
  for _, l in ipairs(LIMITS) do
    local most = guard.accounts:limit(u, l[1])
    rows[#rows + 1] = { "  " .. l[2] .. usage(used, l[1]), most and U.count(most) or "no limit",
      function() self:act(function() self.sec.n = nil end, "change account", name, "limit", l[1], n or false) end }
  end
  self:list(self:buttons(top + 1, list) + 1, bottom, rows)
end

local SAYS = { yes = "yes", ask = "needs approval", no = "no" }
local NEXT = { yes = "ask", ask = "no", no = "yes" }
function PAGES.departments(self, top, bottom)
  local rows, depts = {}, self.core.guard.accounts.depts
  for _, id in ipairs(sorted(depts)) do
    local n = 0
    for _ in pairs(depts[id].users) do n = n + 1 end
    rows[#rows + 1] = { depts[id].name, n .. (n == 1 and " person" or " people"), function() self:go("department", id) end, colours.lightBlue }
  end
  self:wrap(rows, "", "Rules and limits of a department count for everybody in it together. Who is in several chooses on the Security page for which one they work.", colours.lightGrey)
  local function add(name) self:act(function(id) self:go("department", id) end, "department", 0, "new", name) end
  if not next(depts) then
    rows[#rows + 1] = { "SUGGESTIONS (tap)", nil, nil, colours.yellow }
    for _, n in ipairs({ "Manufacturing", "Refinery", "Energy", "Logistics", "Construction", "Research", "Administration" }) do rows[#rows + 1] = { "  " .. n, nil, function() add(n) end } end
  end
  self:list(self:buttons(top, { self:back(), { " + New ", function()
    self:ask({ title = "A new department", fields = { { "Name" } }, button = "Add", cancel = function() self.form = nil end, go = function(v) self.form = nil add(v[1]) return true end })
  end, colours.green } }) + 1, bottom, rows)
end
function PAGES.department(self, top, bottom, id)
  local guard, rows, n = self.core.guard, {}, self.sec.n
  local d = guard.accounts.depts[id]
  if not d then return self:go("departments") end
  local function set(...) local a = table.pack(...) return function() self:act(function() if self.sec then self.sec.n = nil end end, "department", id, table.unpack(a, 1, a.n)) end end
  self:text(1, top, clip(d.name, self.w), colours.yellow)
  local y = self:buttons(top + 1, { self:back("departments"),
    { " Name ", function() self:ask({ title = "What is it called?", fields = { { "Name", d.name } }, cancel = function() self.form = nil end, go = function(v) self.form = nil set("name", v[1])() return true end }) end },
    { " Delete ", function() self:act(function() self:go("departments") end, "department", id, "delete") end, colours.red } }) + 1
  rows[1] = { "PEOPLE (tap)", nil, nil, colours.yellow }
  local users = guard.accounts.users
  for _, k in ipairs(sorted(users)) do rows[#rows + 1] = { "  " .. users[k].name, d.users[k] and "yes" or "no", set("user", users[k].name, not d.users[k]), d.users[k] and colours.lime or nil } end
  rows[#rows + 1] = { "WHAT THEY MAY HAVE OR USE UP", nil, nil, colours.yellow }
  for _, k in ipairs(sorted(d.rules)) do
    local r = d.rules[k]
    rows[#rows + 1] = { "  " .. (k:find("^[@#]") and k or U.pretty(k)), SAYS[r.may] .. (r.daily and ", " .. U.count(r.daily) .. " a day" or "") .. (r.weekly and ", " .. U.count(r.weekly) .. " a week" or ""), function() self:go("rule", { id = id, k = k }) end, r.may ~= "yes" and colours.orange or colours.lime }
  end
  rows[#rows + 1] = { "  everything else", SAYS[d.other or "yes"], set("other", NEXT[d.other or "yes"]), d.other and colours.orange or colours.lime }
  rows[#rows + 1] = { "  [ + Add an item, mod or tag ]", nil, function()
    self:ask({ title = "What is the rule about?", text = "An item (minecraft:diamond), a fluid (~minecraft:lava), a mod (@create) or a tag (#c:ingots).", fields = { { "What" } }, cancel = function() self.form = nil end, go = function(v)
      local k = v[1]:lower()
      self.form = nil
      self:act(function() self:go("rule", { id = id, k = k }) end, "department", id, "rule", k, "ask")
      return true
    end })
  end, colours.lightBlue }
  rows[#rows + 1] = { "LIMITS FOR ALL TOGETHER (type, then tap)", n and U.count(n) or "none", nil, colours.yellow }
  local used = guard:counter("d:" .. id)
  for _, l in ipairs(LIMITS) do if l[1] ~= "once" then rows[#rows + 1] = { "  " .. l[2] .. usage(used, l[1]), d.limits[l[1]] and U.count(d.limits[l[1]]) or "no limit", set("limit", l[1], n) } end end
  rows[#rows + 1] = { "Their jobs come first at (1 to 20)", tostring(d.prio or 10), set("prio", n) }
  rows[#rows + 1] = { "THEY ALSO MAY (tap)", nil, nil, colours.yellow }
  for _, p in ipairs(Accounts.PERMS) do if Accounts.GRANT[p[1]] then rows[#rows + 1] = { "  " .. p[2], d.perms[p[1]] and "yes" or "by role", set("perm", p[1], not d.perms[p[1]]), d.perms[p[1]] and colours.lime or colours.lightGrey } end end
  rows[#rows + 1] = { "THEIR JOBS RUN ON", d.machines and "only these (tap)" or "all machines (tap)", set("machines", not d.machines), colours.yellow }
  for _, k in ipairs(d.machines and sorted(self.core.workers) or {}) do
    local c = self.core.workers[k].cfg
    rows[#rows + 1] = { "  " .. (c and c.label or k), d.machines[k] and "yes" or "no", set("machine", k, not d.machines[k]), d.machines[k] and colours.lime or nil }
  end
  self:list(y, bottom, rows)
end
function PAGES.rule(self, top, bottom, x)
  local d, n = self.core.guard.accounts.depts[x.id], self.sec.n
  local r = d and d.rules[x.k]
  if not r then return self:go("department", x.id) end
  local function set(...) local a = table.pack(...) return function() self:act(function() if self.sec then self.sec.n = nil end end, "department", x.id, table.unpack(a, 1, a.n)) end end
  self:text(1, top, clip(d.name .. ": " .. self.core.guard.thing(x.k), self.w), colours.yellow)
  local rows = {}
  for _, m in ipairs({ "yes", "ask", "no" }) do rows[#rows + 1] = { "  " .. SAYS[m], r.may == m and "x" or "", set("rule", x.k, m), r.may == m and colours.lime or nil } end
  rows[#rows + 1] = { "Type a number, then tap:", n and U.count(n) or "none", nil, colours.yellow }
  rows[#rows + 1] = { "  At most a day, all together", r.daily and U.count(r.daily) or "no limit", set("daily", x.k, n) }
  rows[#rows + 1] = { "  At most a week, all together", r.weekly and U.count(r.weekly) or "no limit", set("weekly", x.k, n) }
  self:wrap(rows, "", "Things made of it count too. An item goes before a tag, a tag before a mod. Administrators are not bound by the rules, but count towards the limits.", colours.lightGrey)
  self:list(self:buttons(top + 1, { self:back("department", x.id), { " Remove rule ", set("rule", x.k, nil), colours.red } }) + 1, bottom, rows)
end
function PAGES.two(self, top, bottom)
  local guard, rows = self.core.guard, {}
  self:wrap(rows, "", "Tap what needs a second person, who then agrees under Requests with their own password. Giving out roles and passwords follows by itself, or one person could make themselves the second.", colours.lightGrey)
  for _, k in ipairs(sorted(guard.ACTIONS)) do
    if guard.ACTIONS[k].two and k ~= "two people" then
      local on = guard:needsTwo(k)
      rows[#rows + 1] = { "  " .. k, on and "two people" or "one", function() self:act(nil, "two people", k, not guard.cfg.two[k]) end, on and colours.orange or nil }
    end
  end
  self:wrap(rows, "", "The owner's recovery code turns all of this off again: keep it where not one person alone gets at it.", colours.lightGrey)
  self:list(self:buttons(top, { self:back("settings") }) + 1, bottom, rows)
end

function PAGES.devices(self, top, bottom)
  local links, rows = self.core.links, {}
  local strangers = links:strangers()
  if #strangers > 0 then rows[1] = { "WANT TO JOIN (tap to let them)", nil, nil, colours.yellow } end
  for _, x in ipairs(strangers) do
    rows[#rows + 1] = { "  " .. x.block .. (x.net and " (" .. x.net .. ")" or ""), x.kind .. (x.old and ", old version " .. x.v or ""), function()
      if x.old then return self:say("Run csn-update on it first") end
      self:go("enroll", x)
    end, colours.orange }
  end
  rows[#rows + 1] = { "TRUSTED", nil, nil, colours.yellow }
  local order = sorted(links.devices)
  table.sort(order, function(a, b) return links.devices[a].name .. a < links.devices[b].name .. b end)
  for _, id in ipairs(order) do
    local d = links.devices[id]
    rows[#rows + 1] = { "  " .. d.name, (d.locked and "LOCKED" or d.code and "waiting for the code" or d.moved and "MOVED" or links:online(id) and d.kind .. ", here" or d.kind .. ", away"),
      function() self:go("device", id) end, (d.locked or d.moved) and colours.red or links:online(id) and colours.lime or nil }
  end
  if #order == 0 then rows[#rows + 1] = { "  none" } end
  local was = links.state.was or {}
  if #was > 0 then rows[#rows + 1] = { "IN THE BACKUP (enroll those you still have)", nil, nil, colours.yellow } end
  for _, d in ipairs(was) do rows[#rows + 1] = { "  " .. tostring(d.name), Links.KINDS[d.kind] or "", nil, colours.lightGrey } end
  if #links.state.gone > 0 then rows[#rows + 1] = { "REMOVED", nil, nil, colours.yellow } end
  for i = 1, math.min(6, #links.state.gone) do local g = links.state.gone[i] rows[#rows + 1] = { "  " .. g.name, g.by and "by " .. g.by or "", nil, colours.lightGrey } end
  self:list(self:buttons(top, { self:back(), { " + Pair a pocket computer ", function() self:go("enroll", { kind = "pocket" }) end, colours.green } }) + 1, bottom, rows)
end

function PAGES.enroll(self, top, bottom, x)
  local function join(rights)
    self:act(function(id) self:go("device", id) end, "enroll device", x.kind, x.block, rights, x.net)
  end
  self:text(1, top, clip(x.kind == "pocket" and "Pair a pocket computer" or "Let " .. x.block .. " join", self.w), colours.yellow)
  local y = self:buttons(top + 1, { self:back("devices") }) + 1
  local rows = {}
  if x.kind == "pocket" or x.kind == "terminal" then
    self:wrap(rows, "", "Somebody has to log in on it as well. What may be done on it at most?")
    for _, r in ipairs({ "look", "use", "full" }) do rows[#rows + 1] = { "  [ " .. MAY[r] .. " ]", nil, function() join(r) end, colours.lightBlue } end
  else
    self:wrap(rows, "", "Go and look: is " .. x.block .. " really yours? " .. (x.kind == "backup" and "It will keep encrypted backups." or "CSN will put your items into it."))
    rows[#rows + 1] = { "  [ Yes, make a code ]", nil, function() join() end, colours.lightBlue }
  end
  self:list(y, bottom, rows)
end

function PAGES.device(self, top, bottom, id)
  local links = self.core.links
  local d = links.devices[id]
  if not d then return self:go("devices") end
  self:text(1, top, clip(d.name, self.w), colours.yellow)
  local list = { self:back("devices"), { d.code and " Stop " or " Remove ", function() self:act(function() self:go("devices") end, "remove device", id) end, colours.red } }
  local function change(field, v) return function() self:act(function() self:say("Done") end, "change device", id, field, v) end end
  local rows = {}
  if d.code then
    local y = self:buttons(top + 1, list) + 2
    self:text(1, y, (d.code:gsub("%w%w%w%w%w", "%0 ")), colours.lime)
    self:wrap(rows, "", "Type these 20 letters on " .. (d.block or "the pocket computer") .. " within 10 minutes. Let nobody else see them. Right after that they are worthless.")
    return self:list(y + 2, bottom, rows)
  end
  list[3] = d.locked and { " Unlock ", change("unlock"), colours.green } or { " Lock ", function() self:act(nil, "lock device", id) end, colours.red }
  if d.moved then
    self:wrap(rows, "", "This computer is now at " .. d.moved .. ". Was that you?", colours.orange)
    list[#list + 1] = { " Yes, use it there ", change("moved"), colours.green }
  end
  rows[#rows + 1] = { "Kind", Links.KINDS[d.kind] }
  if d.block then rows[#rows + 1] = { "Block", d.block } end
  if d.net then local n = self.core.nets:side(d.net) rows[#rows + 1] = { "Cable", d.net .. " (" .. (n and self.core.nets.USES[n.use] or "gone") .. ")" } end
  rows[#rows + 1] = { "Connected", links:online(id) and "yes" or "no" }
  if d.kind == "pocket" then
    rows[#rows + 1] = { "Possession", d.possessionLost and "LOST - re-pair" or d.possession and d.possession.user or "not bound" }
    if not d.possession and not d.locked and self.place.kind == "own" then
      rows[#rows + 1] = { "[ Bind player and pocket ]", nil, function()
        self:ask({title="Bind this pocket",text="Use the real player name and ID shown on the pocket. AP blocks must be on an isolated OFF cable. Optional: exclusive collection chest and its direction from manager.",
          fields={{"Player"},{"Computer ID"},{"Inventory manager"},{"Player detector"},{"Buffer chest (optional)"},{"Direction","up"}},
          button="Bind",cancel=function() self.form=nil end,go=function(v)
            self.form=nil
            self:act(function(msg) self:say(msg) end,"bind pocket",id,v[1],tonumber(v[2]),v[3],v[4],v[5],v[6])
            return true
          end})
      end, colours.lightBlue }
    end
  end
  if d.rights then rows[#rows + 1] = { "At most (tap)", MAY[d.rights], change("rights", d.rights == "look" and "use" or d.rights == "use" and "full" or "look") } end
  rows[#rows + 1] = { "Secret is", math.floor((os.epoch("utc") - (d.age or 0)) / 86400000) .. " days old" }
  rows[#rows + 1] = { "[ Give it a new secret ]", nil, change("key"), colours.lightBlue }
  rows[#rows + 1] = { "[ Install CSN " .. U.VERSION .. " on it ]", nil, change("update"), colours.lightBlue }
  if d.kind ~= "pocket" then rows[#rows + 1] = { "[ Open its shell for work ]", nil, change("shell"), colours.lightBlue } end
  self:wrap(rows, "", "Lost or stolen? Remove it: it is worthless at once.", colours.lightGrey)
  self:list(self:buttons(top + 1, list) + 1, bottom, rows)
end

function PAGES.sessions(self, top, bottom)
  local guard, rows = self.core.guard, {}
  for _, id in ipairs(sorted(guard.sessions)) do
    local s = guard.sessions[id]
    rows[#rows + 1] = { s.user .. " on " .. s.place.name, s == self.session and "this one" or "idle " .. ago(s.used) .. " [end]", s ~= self.session and function() self:act(nil, "end sessions", id) end or nil }
  end
  self:list(self:buttons(top, { self:back(), { " End all others ", function() self:act(nil, "end sessions") end, colours.red } }) + 1, bottom, rows)
end

function PAGES.incidents(self, top, bottom)
  local watch, only = self.core.watch, self.sec.only or "open"
  local list = { self:back() }
  for _, f in ipairs({ { "Open", "open" }, { "High", "high" }, { "All", "all" } }) do
    list[#list + 1] = { " " .. f[1] .. " ", function() self.sec.only, self.scroll = f[2], 0 end, only == f[2] and colours.blue or colours.grey }
  end
  list[#list + 1] = { " What CSN does ", function() if self:may("accounts") then self:go("reactions") else self:say("Not allowed") end end }
  local y = self:buttons(top, list) + 1
  self:row(y, "Find: " .. self.query .. "_", self.query ~= "" and "[x]" or "", function(x) if x > self.w - 3 then self.query = "" else self.typing = not self.typing end end, colours.yellow)
  local rows = {}
  for _, e in ipairs(watch:find(only, self.query)) do
    rows[#rows + 1] = { "#" .. e.id .. " " .. watch.KINDS[e.kind][1], e.done and "closed" or watch.LEVELS[e.level], function() self:go("incident", e.id) end, e.done and colours.lightGrey or LEVEL[e.level] }
    rows[#rows + 1] = { "    " .. clip(e.who, self.w - 18), Stats.ago(e.last / 1000), nil, colours.lightGrey }
  end
  if #rows == 0 then rows[1] = { only == "open" and self.query == "" and "Nothing is open" or "Nothing found", nil, nil, colours.lime } end
  self:list(y + 1, bottom, rows)
end
function PAGES.incident(self, top, bottom, id)
  local core, watch, rows = self.core, self.core.watch, {}
  local e = watch:get(id)
  if not e then return self:go("incidents") end
  local k = watch.KINDS[e.kind]
  self:text(1, top, clip("#" .. id .. " " .. k[1], self.w), colours.yellow)
  local list = { self:back("incidents") }
  if not e.done then list[2] = { " Dealt with ", function() self:act(function() self:go("incidents") end, "close incident", id) end, colours.green } end
  local d, u = e.device and core.links.devices[e.device], e.user and core.guard.accounts:get(e.user)
  if u and not u.locked then list[#list + 1] = { " Lock " .. u.name .. " ", function() self:act(nil, "lock account", u.name) end, colours.red } end
  if d and not d.locked then list[#list + 1] = { " Lock " .. clip(d.name, 14) .. " ", function() self:act(nil, "lock device", e.device) end, colours.red } end
  self:wrap(rows, "", e.who .. " " .. e.text)
  rows[#rows + 1] = { "How serious", watch.LEVELS[e.level], nil, LEVEL[e.level] }
  rows[#rows + 1] = { "Class", watch.CLASSES[k[3]] }
  rows[#rows + 1] = { "First", Stats.ago(e.at / 1000) }
  rows[#rows + 1] = { "Last", Stats.ago(e.last / 1000) }
  rows[#rows + 1] = { "How often", U.count(e.n) }
  if e.what then rows[#rows + 1] = { "CSN did", e.what, nil, colours.orange } end
  if e.done then rows[#rows + 1] = { "Closed", (e.by == "over" and "it was over" or "by " .. tostring(e.by)) .. ", " .. Stats.ago(e.done / 1000) } end
  self:wrap(rows, "", ADVICE[e.kind] or "", colours.lightGrey)
  local name = e.user or e.who
  rows[#rows + 1] = { "[ Look in the log ]", nil, function() self:go("log") self.query = name:lower():sub(1, 30) end, colours.lightBlue }
  self:list(self:buttons(top + 1, list) + 1, bottom, rows)
end
function PAGES.reactions(self, top, bottom)
  local watch, rows = self.core.watch, {}
  for _, kind in ipairs(sorted(watch.KINDS)) do
    local k, now = watch.KINDS[kind], watch:reaction(kind)
    local may, at = watch.MAY[k[4]], 1
    for i, a in ipairs(may) do if a == now then at = i end end
    rows[#rows + 1] = { k[1], watch.DO[now], function() self:act(nil, "reaction", kind, may[at % #may + 1]) end, now == "log" and colours.lightGrey or now ~= "warn" and colours.orange or nil }
  end
  self:wrap(rows, "", "Tap to change. What anybody can cause by sending messages can only be noted or warned about: otherwise they could lock you out that way. An owner is never paused. A lockdown that CSN starts ends by itself (Settings).", colours.lightGrey)
  self:list(self:buttons(top, { self:back("incidents") }) + 1, bottom, rows)
end
--- Who had how much, and the last things handed out.
function PAGES.taken(self, top, bottom)
  local guard, s, rows = self.core.guard, self.sec, {}
  rows[1] = { "ITEMS AND BUCKETS", "today / week", nil, colours.yellow }
  local users = guard.accounts.users
  local function row(name, c, go)
    local function sum(n) return U.count((n.items or 0) + math.floor((n.fluids or 0) / 1000)) end
    rows[#rows + 1] = { "  " .. name, sum(c.n) .. " / " .. sum(c.n7), go }
  end
  for _, k in ipairs(sorted(users)) do row(users[k].name, guard:counter(users[k].name), function() self:go("log") self.query = k self.sec.only = "out" end) end
  for _, id in ipairs(sorted(guard.accounts.depts)) do row(guard.accounts.depts[id].name .. " (all)", guard:counter("d:" .. id)) end
  rows[#rows + 1] = { "LAST SEEN", nil, nil, colours.yellow }
  for _, k in ipairs(sorted(users)) do rows[#rows + 1] = { "  " .. users[k].name, users[k].last and Stats.ago(users[k].last / 1000) or "never" } end
  rows[#rows + 1] = { "HANDED OUT", nil, nil, colours.yellow }
  if not s.found or os.clock() - s.at > 10 then s.found, s.at = self.core.audit:find(function(e) return e.n and e.n > 0 or e.a == "fetch" and e.ok == 1 end, 40), os.clock() end
  for _, e in ipairs(s.found) do self:wrap(rows, "", Audit.show(e)) end
  self:list(self:buttons(top, { self:back() }) + 1, bottom, rows)
end

function PAGES.log(self, top, bottom)
  local list = { self:back() }
  for _, f in ipairs({ { "All" }, { "Refused", "bad" }, { "Taken out", "out" } }) do
    list[#list + 1] = { " " .. f[1] .. " ", function() self.sec.only, self.scroll = f[2], 0 end, self.sec.only == f[2] and colours.blue or colours.grey }
  end
  list[#list + 1] = { " Check ", function() self:work("Checking...", function() self:act(function(text) self:say(text) end, "check log") end) end }
  list[#list + 1] = { " Export ", function() self:act(function(text) self:say(text) end, "export log") end }
  local y = self:buttons(top, list) + 1
  self:row(y, "Find: " .. self.query .. "_", self.query ~= "" and "[x]" or "", function(x) if x > self.w - 3 then self.query = "" else self.typing = not self.typing end end, colours.yellow)
  local key = self.query .. "|" .. tostring(self.sec.only)
  if self.sec.key ~= key or os.clock() - self.sec.at > 10 then
    local only, q = self.sec.only, self.query
    self.sec.key, self.sec.at = key, os.clock()
    self.sec.found = self.core.audit:find(function(e)
      if only == "bad" and e.ok == 1 or only == "out" and not (e.n and e.n > 0 or e.a == "fetch") then return false end
      return q == "" or Audit.show(e):lower():find(q, 1, true) ~= nil
    end, 150)
  end
  local rows = {}
  for _, e in ipairs(self.sec.found) do self:wrap(rows, "", Audit.show(e), e.ok ~= 1 and colours.orange or nil) end
  if #rows == 0 then rows[1] = { "Nothing found" } end
  self:list(y + 1, bottom, rows)
end

-- ------------------------------------------------------------- cables

local USE = { { "main", "Storage, machines, turtles" }, { "work", "Refinery or power, kept apart" }, { "public", "Terminals for others" }, { "off", "Not used" } }
function PAGES.networks(self, top, bottom)
  local core, rows = self.core, {}
  local nets = core.nets
  for _, p in ipairs(nets:problems(core.links.heard)) do self:wrap(rows, "!", p[1], p[2] and colours.red or colours.orange) end
  for _, n in ipairs(nets.list) do
    rows[#rows + 1] = { "> " .. n.side .. ": " .. nets.USES[n.use], n.gone and "GONE" or #n.modem.getNamesRemote() .. " blocks", function() self:go("network", n.side) end, n.gone and colours.red or colours.lightBlue }
  end
  local enrolled, unknown = core.links.byBlock, {}
  for _, n in ipairs(nets.list) do
    if n.use == "main" or n.use == "work" then
      for _, b in ipairs(n.modem.getNamesRemote()) do
        if (n.modem.hasTypeRemote(b, "computer") or n.modem.hasTypeRemote(b, "turtle")) and not enrolled[b] then unknown[#unknown + 1] = b end
      end
    end
  end
  rows[#rows + 1] = { "COMPUTERS NOBODY LET IN", tostring(#unknown), nil, #unknown > 0 and colours.orange or colours.yellow }
  for _, b in ipairs(unknown) do rows[#rows + 1] = { "  " .. b, nil, nil, colours.orange } end
  self:wrap(rows, "", "Each of them can empty every chest on that cable, and one with a dark modem is not even listed here. No program can prevent that: only walls, claims and separate cables do.", colours.lightGrey)
  self:list(self:buttons(top, { self:back() }) + 1, bottom, rows)
end
function PAGES.network(self, top, bottom, side)
  local core, rows = self.core, {}
  local nets = core.nets
  local n = nets:side(side)
  if not n then return self:go("networks") end
  self:text(1, top, clip("Modem on the " .. side .. " side", self.w), colours.yellow)
  rows[1] = { "WHAT IT IS FOR (tap; CSN restarts)", nil, nil, colours.yellow }
  for _, u in ipairs(USE) do
    rows[#rows + 1] = { "  " .. u[2], n.use == u[1] and "x" or "", function() self:act(function() self:say("Restarting...") end, "cable use", side, u[1]) end, n.use == u[1] and colours.lime or nil }
  end
  if n.use == "work" then
    rows[#rows + 1] = { "LINKS TO THE STORAGE CABLE", nil, nil, colours.yellow }
    for _, l in ipairs(nets:links(side)) do
      rows[#rows + 1] = { "  " .. l.a .. " = " .. l.b, "remove", function() self:work("Emptying it...", function() self:act(nil, "remove link", l.a) end) end }
    end
    rows[#rows + 1] = { "  [ + Add a link ]", nil, function() self:go("link", { side = side }) end, colours.lightBlue }
    self:wrap(rows, "", "A link is a chest or tank with a modem of each cable on it. Items and fluids need one each; a recipe with two fluids needs two tanks.", colours.lightGrey)
  end
  rows[#rows + 1] = { "ON IT", nil, nil, colours.yellow }
  for _, b in ipairs(n.modem.getNamesRemote()) do rows[#rows + 1] = { "  " .. b } end
  self:list(self:buttons(top + 1, { self:back("networks") }) + 1, bottom, rows)
end
function PAGES.link(self, top, bottom, x)
  local core, rows = self.core, {}
  local nets, store = core.nets, core.store
  self:text(1, top, clip(x.a and "And on the " .. x.side .. " cable?" or "Which block on the storage cable?", self.w), colours.yellow)
  local n = x.a and nets:side(x.side) or nets.main
  for _, b in ipairs(U.sorted((function() local t = {} for _, b in ipairs(n and n.modem.getNamesRemote() or {}) do t[b] = true end return t end)())) do
    local fluid, item = n.modem.hasTypeRemote(b, "fluid_storage"), n.modem.hasTypeRemote(b, "inventory")
    if (fluid or item) and not store.claimed[b] and not n.modem.hasTypeRemote(b, "turtle") then
      rows[#rows + 1] = { "  " .. b, fluid and "tank" or "chest", function()
        if not x.a then return self:go("link", { side = x.side, a = b }) end
        self:work("Trying it out...", function() if self:act(function() self:say("It works") end, "link cables", x.a, b) then self:go("network", x.side) end end)
      end }
    end
  end
  if #rows == 0 then rows[1] = { "Nothing free there. Are the modems red?" } end
  self:list(self:buttons(top + 1, { self:back("network", x.side) }) + 1, bottom, rows)
end

-- ------------------------------------------------------------- collection points

function PAGES.stations(self, top, bottom)
  local core, rows = self.core, {}
  for _, n in ipairs(sorted(core.store.invs)) do
    if core.store.invs[n].role == "station" then
      local st, people = core.guard.cfg.stations[n] or {}, 0
      for _ in pairs(st.users or {}) do people = people + 1 end
      for k in pairs(st.depts or {}) do local d = core.guard.accounts.depts[k] for _ in pairs(d and d.users or {}) do people = people + 1 end end
      rows[#rows + 1] = { core.guard:nameOf(n), people == 0 and "nobody's" or people .. (people == 1 and " person" or " people"), function() self:go("station", n) end, people == 0 and colours.orange or colours.lightBlue }
    end
  end
  self:wrap(rows, "", "Storage, tap a chest, Station makes it a collection point. Orders wait in the storage and are put into it only when their owner taps Collect.", colours.lightGrey)
  self:wrap(rows, "", "Whoever can open the chest can take what is in it. CSN cannot lock a chest: that takes a claim, or a block that locks.", colours.orange)
  self:list(self:buttons(top, { self:back() }) + 1, bottom, rows)
end
function PAGES.station(self, top, bottom, name)
  local guard, rows, n = self.core.guard, {}, self.sec.n
  local st = guard.cfg.stations[name] or {}
  local function set(...) local a = table.pack(...) return function() self:act(function() self.sec.n = nil end, "collection point", name, table.unpack(a, 1, a.n)) end end
  self:text(1, top, clip(guard:nameOf(name), self.w), colours.yellow)
  local y = self:buttons(top + 1, { self:back("stations"),
    { " Name ", function() self:ask({ title = "What is it called?", fields = { { "Name", st.label } }, cancel = function() self.form = nil end, go = function(v)
      self.form = nil self:act(nil, "collection point", name, "label", v[1] ~= "" and v[1] or nil) return true end }) end },
    { " Put contents back ", function() self:work("Emptying it...", function() self:act(function(text) self:say(text) end, "empty collection point", name) end) end, colours.red } }) + 1
  rows[1] = { "Orders", st.now and "are put in at once" or "wait until Collect is tapped", set("now", not st.now), colours.lightBlue }
  rows[#rows + 1] = { "WHO MAY COLLECT HERE (tap)", nil, nil, colours.yellow }
  local users = guard.accounts.users
  for _, k in ipairs(sorted(users)) do
    local has = st.users and st.users[k]
    rows[#rows + 1] = { "  " .. users[k].name, has and "yes" or "no", set("user", k, not has), has and colours.lime or nil }
  end
  for _, k in ipairs(sorted(guard.accounts.depts)) do
    local has = st.depts and st.depts[k]
    rows[#rows + 1] = { "  everybody in " .. guard.accounts.depts[k].name, has and "yes" or "no", set("dept", k, not has), has and colours.lime or nil }
  end
  rows[#rows + 1] = { "FOR A WHILE (type hours, then tap)", n and tostring(n) or "none", nil, colours.yellow }
  for _, k in ipairs(sorted(users)) do
    if not (st.users and st.users[k]) then
      local till = st.guests and st.guests[k] or 0
      local left = math.ceil((till - os.epoch("utc")) / 3600000)
      rows[#rows + 1] = { "  " .. users[k].name, left > 0 and left .. " h left" or "no", set("guest", k, n), left > 0 and colours.lime or nil }
    end
  end
  self:list(y, bottom, rows)
end

local GUARD = { ask = "needs approval", no = "nobody but administrators" }
function PAGES.protected(self, top, bottom)
  local rows, rules = {}, self.core.store.cfg.rules
  for _, k in ipairs(sorted(rules)) do
    local r = rules[k]
    if r.guard or r.daily or r.weekly or r.floor then
      rows[#rows + 1] = { U.pretty(k), GUARD[r.guard] or r.daily and U.count(r.daily) .. " a day" or r.weekly and U.count(r.weekly) .. " a week" or "keep " .. U.count(r.floor), function() self:openProtect(k) end, colours.orange }
    end
  end
  for _, n in ipairs(sorted(self.core.store.cfg.vault)) do rows[#rows + 1] = { n, "restricted block", nil, colours.orange } end
  local wide = self.core.store.cfg.wide
  for _, k in ipairs(sorted(wide)) do
    rows[#rows + 1] = { self.core.guard.thing(k), GUARD[wide[k].guard], function() self:act(nil, "protect many", k, wide[k].guard == "ask" and "no" or nil) end, colours.orange }
  end
  if #rows == 0 then self:wrap(rows, "", "Nothing yet. Open an item and tap Protect; open a chest in Storage and tap Restrict.") end
  self:list(self:buttons(top, { self:back(), { " + A mod or tag ", function()
    self:ask({ title = "Protect a whole mod or tag", text = "@create or #c:ingots. It then needs approval; tap it in the list for 'nobody', once more to remove it.", fields = { { "What" } }, cancel = function() self.form = nil end, go = function(v)
      self.form = nil self:act(nil, "protect many", v[1]:lower(), "ask") return true end })
  end, colours.green } }) + 1, bottom, rows)
end
function UI:openProtect(k) self.sel, self.plan, self.how, self.tab = nil, nil, nil, "Security" self:go("protect", k) end
function PAGES.protect(self, top, bottom, k)
  local r, n = self.core.store.cfg.rules[k] or {}, self.sec.n
  self:text(1, top, clip(U.pretty(k), self.w), colours.yellow)
  local y = self:buttons(top + 1, { self:back("protected"), { " Open item ", function() self.tab, self.sec = "Items", nil self:open(k) end } }) + 1
  local function set(field, v) return function() self:act(function() self.sec.n = nil end, "protect", k, field, v) end end
  local rows = { { "WHO MAY TAKE IT OR MAKE THINGS OF IT", nil, nil, colours.yellow } }
  for _, g in ipairs({ { nil, "everybody" }, { "ask", GUARD.ask }, { "no", GUARD.no } }) do
    rows[#rows + 1] = { "  " .. g[2], r.guard == g[1] and "x" or "", set("guard", g[1]), r.guard == g[1] and colours.lime or nil }
  end
  rows[#rows + 1] = { "Type a number, then tap:", n and U.count(n) or "none", nil, colours.yellow }
  rows[#rows + 1] = { "  At most for each person a day", r.daily and U.count(r.daily) or "no limit", set("daily", n) }
  rows[#rows + 1] = { "  At most for each person a week", r.weekly and U.count(r.weekly) or "no limit", set("weekly", n) }
  rows[#rows + 1] = { "  Always leave in the storage", r.floor and U.count(r.floor) or "0", set("floor", n) }
  rows[#rows + 1] = { "Counts in things made of it", r.loose and "no" or "yes", set("loose", not r.loose or nil) }
  self:wrap(rows, "", "Things made of it count by what the recipes use. What must always stay is left alone by every job, also automatic ones.", colours.lightGrey)
  self:list(y, bottom, rows)
end

local SETTINGS = { { "idle", "Log out after doing nothing for", " s", 60 }, { "longest", "Log out in any case after", " s", 3600 }, { "rotate", "New device secrets every", " days", 1 },
  { "burst", "Tell me when one takes out more within 5 min", "", 256 }, { "keep", "Log files of 400 lines to keep", "", 1 },
  { "hold", "Orders not collected go back after", " days", 1 },
  { "loss", "Tell me when so much leaves without CSN", "", 1 }, { "pause", "CSN pauses an account for", " min", 5 }, { "autolock", "A lockdown CSN starts lasts", " min", 5 }, { "backup", "Make a backup every", " hours", 1 } }
function PAGES.settings(self, top, bottom)
  local guard, rows, n = self.core.guard, {}, self.sec.n
  rows[1] = { "Type a number, then tap:", n and tostring(n) or "none", nil, colours.yellow }
  for _, s in ipairs(SETTINGS) do
    rows[#rows + 1] = { "  " .. s[2], guard:setting(s[1]) .. s[3], function()
      if not n then return self:say("Type a number first (" .. guard.SETTINGS[s[1]][2] .. " to " .. guard.SETTINGS[s[1]][3] .. ")") end
      self:act(function() self.sec.n = nil end, "security setting", s[1], n)
    end }
  end
  rows[#rows + 1] = { "  Everything needs approval", guard.state.strict and "ON" or "off", function() self:act(nil, "extra restrictions", not guard.state.strict) end, guard.state.strict and colours.orange or nil }
  rows[#rows + 1] = { "> What needs two people", next(guard.cfg.two) and "on" or "off", function() self:go("two") end, colours.lightBlue }
  rows[#rows + 1] = { "  [ New recovery code ]", nil, function() self:act(function(code) self:recoveryPage(code) end, "new recovery code") end, colours.lightBlue }
  rows[#rows + 1] = { "  [ Leave CSN and open the shell ]", nil, function() self:act(nil, "open shell") end, colours.lightBlue }
  self:list(self:buttons(top, { self:back() }) + 1, bottom, rows)
end

local function when(at) return os.date and os.date("%d.%m.%y %H:%M", math.floor(at / 1000)) or tostring(at) end
function PAGES.backups(self, top, bottom)
  local core, backup, rows = self.core, self.core.backup, {}
  local st = backup.state
  local list = { self:back(), { " Back up now ", function() self:work("Making a backup...", function() self:act(function(text) self:say(text) end, "back up now") end) end, colours.green },
    { " Check ", function() self:work("Reading them back...", function() self:act(function(text) self:say(text) end, "check backups") end) end } }
  for _, s in ipairs(core.restored or {}) do self:wrap(rows, "!", s, colours.orange) end
  rows[#rows + 1] = { "Backup code", st.key and "made " .. Stats.ago((st.since or 0) / 1000) or "NONE YET", nil, not st.key and colours.orange or nil }
  rows[#rows + 1] = { st.key and "[ Make a new code ]" or "[ Make a backup code ]", nil, function()
    self:act(function(code) self:show("The backup code", "Write it on paper, together with today's date, and keep it away from the base. It is shown only now. Without it no backup can be used on a new controller; with it and a backup computer, somebody else could read your settings.", (code:gsub("%w%w%w%w%w", "%0 "))) end, "new backup code")
  end, colours.lightBlue }
  if self.place.kind == "own" then
    rows[#rows + 1] = { "[ Use another code ]", backup.other and "typed in" or "", function()
      self:ask({ title = "The code of these backups", text = "For backups of another controller, or from before the last new code.", fields = { { "Code" } }, cancel = function() self.form = nil end, go = function(v)
        self.form = nil self:act(function() self:say("Now choose a backup") end, "use backup code", v[1]) return true end })
    end, colours.lightBlue }
  end
  rows[#rows + 1] = { "BACKUP COMPUTERS (tap)", nil, nil, colours.yellow }
  for _, k in ipairs(backup:keepers()) do
    local d = st.done[k.id]
    rows[#rows + 1] = { "  " .. k.name, not k.on and "away" or d and d.ok and Stats.ago(d.at / 1000) or d and "FAILED" or "nothing yet", function() self:go("keeper", k.block) end, (not k.on or d and not d.ok) and colours.orange or colours.lime }
    if d and d.why then self:wrap(rows, "   ", d.why, colours.orange) end
  end
  if #backup:keepers() == 0 then self:wrap(rows, "", "None. Put a computer on the storage cable, install the part 'backup' on it, and let it join under Devices. Best two, in different places.") end
  self:list(self:buttons(top, list) + 1, bottom, rows)
end
function PAGES.keeper(self, top, bottom, block)
  local core, s, rows = self.core, self.sec, {}
  if not s.asked then
    s.asked = true
    core.run(function() local list, err = core.backup:list(block) s.found, s.err = list, err os.queueEvent("csn_draw") end)
  end
  self:text(1, top, clip("Backups on " .. block, self.w), colours.yellow)
  if s.err then rows[1] = { s.err, nil, nil, colours.orange } elseif not s.found then rows[1] = { "Looking..." } elseif #s.found == 0 then rows[1] = { "It has none" } end
  for _, x in ipairs(s.found or {}) do
    rows[#rows + 1] = { "  " .. when(x.at), U.count(x.size / 1000) .. " KB", function()
      if self.place.kind ~= "own" then return self:say("Restore only at the controller itself") end
      self:go("restore", { block = block, name = x.name, at = x.at })
    end, colours.lightBlue }
  end
  self:list(self:buttons(top + 1, { self:back("backups"), { " Fetch the old log ", function() self:work("Fetching...", function() self:act(function(text) self:say(text) end, "old log", block) end) end } }) + 1, bottom, rows)
end
function PAGES.restore(self, top, bottom, x)
  local rows = {}
  self:text(1, top, clip("Go back to " .. when(x.at) .. "?", self.w), colours.yellow)
  self:wrap(rows, "", "Settings, machines, storage roles and targets become as they were then.")
  self:wrap(rows, "", "People who are here now stay as they are. Others come back LOCKED. Protection that is here now stays.")
  self:wrap(rows, "", "Devices are not touched. Those missing have to be enrolled again.")
  self:wrap(rows, "", "If there are no jobs or orders now, those of then come back: jobs paused, orders to be confirmed.")
  self:wrap(rows, "", "Items are not touched at all. CSN restarts.", colours.lightGrey)
  self:list(self:buttons(top + 1, { self:back("keeper", x.block), { " Yes, restore it ", function() self:work("Fetching and checking...", function() self:act(function() self:say("Restarting...") end, "restore backup", x.block, x.name) end) end, colours.red } }) + 1, bottom, rows)
end

function PAGES.updates(self, top, bottom)
  local rows, s = {}, self.sec
  rows[1] = { "Installed", U.VERSION }
  if s.found then rows[2] = { "Newest signed release", s.found } end
  self:wrap(rows, "", "A release is only installed when its list of files is signed with the key this computer already knows, and every file matches the list. The old version is kept: csn-update back.", colours.lightGrey)
  rows[#rows + 1] = { "[ Look for a new one ]", nil, function() self:work("Asking GitHub...", function()
    local m, err = require("csn.update").newest()
    if m then s.found = m.version .. (m.newer and "" or " (this one)") s.newer = m.newer and m.version or nil else self:say(err) end
  end) end, colours.lightBlue }
  if s.newer then rows[#rows + 1] = { "[ Install " .. s.newer .. " and restart ]", nil, function()
    self:work("Installing...", function() self:act(function() self:say("Restarting...") end, "install update", s.newer) end)
  end, colours.lime } end
  rows[#rows + 1] = { "[ Update all devices to " .. U.VERSION .. " ]", nil, function() self:act(function(text) self:say(text) end, "update devices") end, colours.lightBlue }
  self:list(self:buttons(top, { self:back() }) + 1, bottom, rows)
end

end
