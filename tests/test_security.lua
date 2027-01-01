-- Everything a hostile player with a computer of their own, a stolen device or a small account might
-- try, against the real programs in the simulated world. After each attack the goods are counted.
local T = ...
local W, check, json, crypt, only = T.W, T.check, T.json, T.crypt, T.only
local function part(name) return not only or only == "security" or only == "security-" .. name end

-- Look inside the controller: run fn there as one of its own tasks and give back the results.
local function tap(w)
  w.booted = function(c)
    if c ~= w.ctl then return end
    local G, P = c.env.require("csn.guard"), c.env.parallel
    local new, any = G.new, P.waitForAny
    G.new = function(core) local g = new(core) c.core, c.guard = core, g return g end
    P.waitForAny = function(...)
      local list = table.pack(...)
      if list.n < 5 then return any(...) end
      list[list.n + 1] = function()
        while true do
          c.env.os.pullEvent("test_call")
          local call = c.call
          if call then c.call = nil call.r = table.pack(pcall(call.fn)) end
        end
      end
      return any(table.unpack(list, 1, list.n + 1))
    end
  end
  w:kill(w.ctl) w:boot(w.ctl)
end
local function inside(w, fn)
  local call = { fn = fn }
  w.ctl.call = call
  w:queue(w.ctl, "test_call")
  assert(w:run(120, function() return call.r end), "no answer from the controller:\n" .. W.show(w.ctl))
  if not call.r[1] then error(tostring(call.r[2]), 0) end
  return table.unpack(call.r, 2, call.r.n)
end
local OWN, CABLE, AIR = { kind = "own", name = "controller" }, { kind = "cable", name = "terminal", id = "t1", cap = "full" }, { kind = "air", name = "pocket", id = "p1", cap = "full" }
local ROLES = { boss = "owner", anna = "admin", olaf = "operator", mia = "member", vera = "viewer", carl = "custom", max = "member" }
local function users(w, more)
  local list = {}
  for n, r in pairs(ROLES) do list[n] = T.account(n, r) if r == "custom" then list[n].perms = { view = true, items = true } end end
  if more then more(list) end
  w.ctl.files["csn/state/accounts"] = json.serialise({ users = list })
end
local function secure(o, more, config)
  local w = (o and o.air and T.airWorld or T.world)(o)
  users(w, more)
  if config then local c = json.unserialise(w.ctl.files["csn/state/config"]) config(c) w.ctl.files["csn/state/config"] = json.serialise(c) end
  tap(w)
  w:run(14)
  return w
end
local function enter(w, name, place) return assert(inside(w, function() return w.ctl.guard:login(place or CABLE, name, T.SECRET) end)) end
local function act(w, s, ...) local a = table.pack(...) return inside(w, function() return w.ctl.guard:act(s, table.unpack(a, 1, a.n)) end) end
local function goods(w)
  local n = {}
  for _, b in pairs(w.blocks) do if not b.alias then
    for _, s in pairs(b.slots or {}) do n[s.name] = (n[s.name] or 0) + s.count end
    for _, t in ipairs(b.tanks or { b.tank }) do if t.name then n["~" .. t.name] = (n["~" .. t.name] or 0) + t.amount end end
  end end
  local o = {} for k, v in pairs(n) do o[#o + 1] = k .. "=" .. v end table.sort(o) return table.concat(o, " ")
end
local function out(w) local n = 0 for _, s in pairs(w.blocks["minecraft:chest_3"].slots) do n = n + s.count end return n end
local function config(w) return w.ctl.files["csn/state/config"] end
local function devices(w) return json.unserialise(w.ctl.files["csn/state/devices"]).devices end

if part("people") then
  -- ----------------------------------------------------------- every action against every role
  local w = secure()
  local G = w.ctl.env.require("csn.guard")
  local A = w.ctl.env.require("csn.accounts")
  local s = {}
  for n in pairs(ROLES) do s[n] = enter(w, n) end
  local wrong, tried, moves, before, conf, dev, acc = {}, 0, w.moves or 0, goods(w), config(w), w.ctl.files["csn/state/devices"], nil
  acc = json.serialise(w.ctl.guard.accounts.users)
  for name, a in pairs(G.ACTIONS) do
    for n, role in pairs(ROLES) do
      local may = a.any or w.ctl.guard.accounts:can(w.ctl.guard.accounts:get(n), a.perm)
      if not may then
        tried = tried + 1
        s[n] = inside(w, function() w.ctl.guard.marks = {} local g = w.ctl.guard if not g:who(s[n]) then return g:enter(g.accounts:get(n), CABLE) end s[n].times = {} return s[n] end)
        local arg = { ["add account"] = { "evil", "long enough 1", "owner" }, ["change account"] = { n, "role", "owner" }, ["change device"] = { "dev1", "shell" }, ["enroll device"] = { "turtle", "turtle_1" } }
        local ok, why = act(w, s[n], name, table.unpack(arg[name] or { "minecraft:oak_log", 5 }))
        if ok or why == "confirm" then wrong[#wrong + 1] = role .. " did " .. name end
      end
    end
  end
  check(#wrong == 0 and tried > 100, tried .. " forbidden actions are refused, one by one, for every role" .. (wrong[1] and ": " .. table.concat(wrong, ", ") or ""))
  local acc2 = json.unserialise(json.serialise(w.ctl.guard.accounts.users))
  for n, u in pairs(json.unserialise(acc)) do assert(acc2[n].role == u.role and acc2[n].hash == u.hash, n) end
  check((w.moves or 0) == moves and goods(w) == before and config(w) == conf and w.ctl.files["csn/state/devices"] == dev and T.jobsLeft(w) == 0 and not acc2.evil,
    "and not one of them moved an item, started a job, or changed a setting, device or account", w.ctl)
  check(act(w, nil, "send", "minecraft:oak_log", 1) == nil and act(w, { user = "boss", id = 1, place = OWN, times = {}, confirmed = 1e9 }, "send", "minecraft:oak_log", 1) == nil and out(w) == 0,
    "a made-up session is no session")
  check(select(2, act(w, s.boss, "no such thing")) == "Unknown action", "unknown actions do not exist")
  local nonsense = 0
  for name in pairs(G.ACTIONS) do
    for _, x in ipairs({ { nil }, { {}, {}, {} }, { "x", -5, "y" }, { 0 / 0, 1 / 0 }, { ("x"):rep(5000), 2.5, false }, { "minecraft:oak_log", -64 }, { "minecraft:oak_log", 0.5 }, { "minecraft:oak_log", 1 / 0 } }) do
      if name ~= "restart" and name ~= "recipe pack" and name ~= "open shell" and name ~= "stop" and name ~= "start lockdown" and name ~= "end sessions" and name ~= "deposit chests" and name ~= "extra restrictions" and name ~= "install update" and name ~= "monitor size" then
        s.anna = inside(w, function() local g = w.ctl.guard g.marks = {} if g:who(s.anna) then s.anna.times = {} return s.anna end return g:enter(g.accounts:get("anna"), CABLE) end)
        act(w, s.anna, name, table.unpack(x, 1, 3)) nonsense = nonsense + 1
      end
    end
  end
  check(w.ctl.on and goods(w) == before and out(w) == 0, nonsense .. " actions with senseless values break nothing", w.ctl)

  -- ----------------------------------------------------------- climbing up
  w = secure()
  local anna = enter(w, "anna")
  local function no(who, ...) local ok, why = act(w, who, ...) return not ok and why ~= "confirm" end
  check(no(anna, "change account", "boss", "role", "viewer") and no(anna, "change account", "anna", "role", "owner") and no(anna, "change account", "mia", "role", "admin")
    and no(anna, "add account", "evil", "long enough 1", "owner") and no(anna, "add account", "evil", "long enough 1", "admin") and no(anna, "reset password", "boss")
    and no(anna, "lock account", "boss") and no(anna, "delete account", "boss"), "an administrator cannot become owner, make others like themselves, or touch the owner")
  local boss = enter(w, "boss")
  check(no(anna, "end sessions", boss.id) and w.ctl.guard:who(boss) ~= nil, "nor log the owner out")
  check(no(anna, "open shell") and no(boss, "open shell") and no(anna, "change device", "dev1", "shell"), "the shell is only for the owner, at the controller itself")
  check(no(boss, "lock account", "boss") and no(boss, "delete account", "boss") and no(boss, "change account", "boss", "role", "viewer"), "the last owner cannot be removed by mistake")
  check(act(w, anna, "change account", "carl", "perm", "craft", true) and w.ctl.guard:may(enter(w, "carl"), "craft"), "rights can be given to a custom role")
  act(w, boss, "change account", "anna", "role", "custom") act(w, boss, "change account", "anna", "perm", "restricted", false)
  check(no(anna, "change account", "carl", "perm", "restricted", true), "but not rights one does not have")
  local mia = enter(w, "mia")
  act(w, boss, "lock account", "mia")
  check(no(mia, "send", "minecraft:oak_log", 1) and out(w) == 0 and not inside(w, function() return w.ctl.guard:login(CABLE, "mia", T.SECRET) end), "locking somebody ends what they are doing at once")

  -- ----------------------------------------------------------- where from
  local far = enter(w, "boss", AIR)
  local wide = {}
  for name, a in pairs(G.ACTIONS) do if not a.air then local ok, why = act(w, inside(w, function() local g = w.ctl.guard g.marks = {} far.times = {} if not g:who(far) then far = g:enter(g.accounts:get("boss"), AIR) end return far end), name) if ok or not tostring(why):find("cable") then wide[#wide + 1] = name end end end
  check(#wide == 0, "settings, accounts and updates cannot be changed over radio, not even by the owner" .. table.concat(wide, ", "))
  local weak = enter(w, "boss", { kind = "air", name = "p", id = "p2", cap = "look" })
  check(no(weak, "send", "minecraft:oak_log", 1), "a device that may only look stays so, whoever logs in")

  -- ----------------------------------------------------------- passwords
  w = secure()
  local function try(place, name, pw) return inside(w, function() return w.ctl.guard:login(place, name, pw) end) end
  for i = 1, 5 do assert(not try(AIR, "boss", "guess" .. i)) end
  local ok, why = try(AIR, "boss", T.SECRET)
  check(not ok and why:find("Too many"), "after five wrong passwords even the right one has to wait")
  w:kill(w.ctl) w:boot(w.ctl) w:run(5)
  check(not try(AIR, "boss", T.SECRET), "also after a restart of the controller")
  check(try(OWN, "boss", T.SECRET), "but nobody can lock the owner out at the controller's own screen")
  local guesses, start = 0, w.now
  while (w.now - start) * 0.05 < 3600 do
    local good, text = try({ kind = "cable", name = "x", id = "x" .. guesses % 7 }, "boss", "guess" .. guesses)
    assert(not good) if not text:find("Too many") then guesses = guesses + 1 end
    w:run(5)
  end
  check(guesses < 40, "guessing from seven devices for an hour gives " .. guesses .. " tries")
  check(inside(w, function() return select(2, w.ctl.guard:login(CABLE, "nobody", "whatever1")) == select(2, w.ctl.guard:login(CABLE, "vera", "whatever1")) end), "a wrong name and a wrong password get the same answer")
  boss = enter(w, "boss", OWN)
  check(no(boss, "change own password", T.SECRET, "short") and no(boss, "change own password", T.SECRET, "password1") and no(boss, "change own password", T.SECRET, "theboss99") and no(boss, "change own password", "wrong one", "a good password"),
    "bad new passwords and wrong old ones are refused")
  local other = enter(w, "boss", CABLE) or true
  check(act(w, boss, "change own password", T.SECRET, "a new password") and no(other, "send", "minecraft:oak_log", 1) and w.ctl.guard:who(boss) ~= nil, "changing the password ends the other sessions")
  local saved = w.ctl.files["csn/state/accounts"]
  check(not saved:find("a new password", 1, true) and #json.unserialise(saved).users.boss.salt == 32 and json.unserialise(saved).users.boss.rounds >= 10000 and json.unserialise(saved).users.boss.salt ~= json.unserialise(saved).users.anna.salt,
    "only a slow, salted hash is kept")

  -- ----------------------------------------------------------- sessions
  w = secure()
  boss = enter(w, "boss")
  w.ctl.guard.cfg.security.idle = 60
  w:run(70)
  check(no(boss, "send", "minecraft:oak_log", 1) and out(w) == 0, "a session ends when nothing is done")
  w.ctl.guard.cfg.security.idle, w.ctl.guard.cfg.security.longest = 3600, 600
  boss = enter(w, "boss")
  for _ = 1, 7 do w:run(100) inside(w, function() w.ctl.guard:touch(boss) end) end
  check(no(boss, "send", "minecraft:oak_log", 1), "and in any case after the longest time")
  w.ctl.guard.cfg.security.longest = 43200
  boss = enter(w, "boss")
  w:run(400) inside(w, function() w.ctl.guard:touch(boss) end)
  check(select(2, act(w, boss, "extra restrictions", true)) == "confirm" and not w.ctl.guard.state.strict, "security settings ask for the password again")
  check(not inside(w, function() return w.ctl.guard:confirm(boss, "wrong") end) and inside(w, function() return w.ctl.guard:confirm(boss, T.SECRET) end) and act(w, boss, "extra restrictions", true), "and go on once it is given")
  w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  check(no(boss, "send", "minecraft:oak_log", 1) and w.ctl.guard.state.strict and next(w.ctl.guard.sessions) == nil, "a restart ends every session and keeps the restrictions")

  -- ----------------------------------------------------------- the first owner, and a lost password
  w = T.world()
  w.ctl.files["csn/state/accounts"], w.ctl.files["csn/state/accounts.bak"] = nil, nil
  tap(w) w:run(14)
  check(W.show(w.ctl):find("Who owns this CSN?", 1, true) and not W.show(w.ctl):find("Oak Log", 1, true), "without an owner the controller asks for one and shows nothing", w.ctl)
  check(not inside(w, function() return w.ctl.guard:register(CABLE, "thief", "long enough 1") end) and not inside(w, function() return w.ctl.guard:register(AIR, "thief", "long enough 1") end), "nobody can register from another screen")
  local function fill(...) for i, x in ipairs({ ... }) do for ch in x:gmatch(".") do w:queue(w.ctl, "char", ch) end w:queue(w.ctl, "key", 257) w:run(0.2) end w:run(4) end
  fill("chief", "blue horse 7", "blue horse 7")
  local code = W.show(w.ctl):match("%w%w%w%w%w %w%w%w%w%w %w%w%w%w%w %w%w%w%w%w")
  check(code, "the owner registers and gets a recovery code", w.ctl)
  check(not w.ctl.files["csn/state/accounts"]:find((code:gsub(" ", "")), 1, true), "which is not kept in readable form")
  w:queue(w.ctl, "key", 257) w:run(1)
  check(W.show(w.ctl):find("Oak Log", 1, true) and not inside(w, function() return w.ctl.guard:register(OWN, "second", "long enough 1") end), "there is only one first owner", w.ctl)
  check(not inside(w, function() return w.ctl.guard:recover(CABLE, code, "chief", "red house 88") end) and not inside(w, function() return w.ctl.guard:recover(OWN, "AAAAABBBBBCCCCCDDDDD", "chief", "red house 88") end), "a recovery needs the code and the controller's own screen")
  local s2, code2 = inside(w, function() return w.ctl.guard:recover(OWN, code, "chief", "red house 88") end)
  check(s2 and code2 ~= code and not inside(w, function() return w.ctl.guard:recover(OWN, code, "chief", "red house 99") end), "the code works once and is replaced")
  w.ctl.files["csn/state/accounts"], w.ctl.files["csn/state/accounts.bak"] = "{ broken", "{ broken"
  w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  check(W.show(w.ctl):find("damaged", 1, true) and not inside(w, function() return w.ctl.guard:register(OWN, "thief", "long enough 1") end), "a damaged accounts file lets nobody register anew", w.ctl)
end

if part("limits") then
  -- ----------------------------------------------------------- limits and ways around them
  local function no(w, who, ...) local ok, why = act(w, who, ...) return not ok and why ~= "confirm", why end
  local w = secure(nil, function(l) l.mia.limits = { items = 20, once = 15, crafts = 10, jobs = 2, spend = 30 } end)
  local mia = enter(w, "mia")
  check(no(w, mia, "send", "minecraft:oak_log", 16) and act(w, mia, "send", "minecraft:oak_log", 15) and no(w, mia, "send", "minecraft:oak_log", 6) and act(w, mia, "send", "minecraft:oak_log", 5) and out(w) == 20, "limits at once and for a day are kept")
  w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  mia = enter(w, "mia", AIR)
  check(no(w, mia, "send", "minecraft:oak_log", 1) and no(w, mia, "fetch", "minecraft:stick", 1) and out(w) == 20, "also after a restart, from another device, or by letting it be made")
  check(no(w, mia, "craft", "minecraft:stick", 11), "crafting has a limit of its own")
  w.later = 86400000 w:kill(w.ctl) w:boot(w.ctl) w:run(14) mia = enter(w, "mia")
  check(act(w, mia, "send", "minecraft:oak_log", 1), "the next day it starts again")
  w:kill(w.t1)
  check(act(w, mia, "craft", "minecraft:stick", 4) and act(w, mia, "craft", "minecraft:stick", 4) and select(2, no(w, mia, "craft", "minecraft:stick", 1)):find("2 jobs"), "nobody can fill the line with jobs")

  -- Protected things, and what is made of them.
  local function rules(r) return function(c) c.rules = r end end
  w = secure(nil, nil, rules({ ["minecraft:oak_log"] = { guard = "no" } }))
  mia = enter(w, "mia")
  local before = goods(w)
  check(no(w, mia, "send", "minecraft:oak_log", 1) and no(w, mia, "craft", "minecraft:oak_planks", 4) and no(w, mia, "fetch", "minecraft:chest", 1) and no(w, mia, "craft", "minecraft:stick", 8), "a protected item cannot be had, nor anything made of it")
  w:run(30)
  check(goods(w) == before and T.jobsLeft(w) == 0 and out(w) == 0, "and nothing was used up in the attempt")
  local anna = enter(w, "anna")
  check(act(w, anna, "send", "minecraft:oak_log", 1), "administrators still can")
  local olaf = enter(w, "olaf")
  act(w, olaf, "keep in stock", "minecraft:chest", "min", 5)
  local logs = w:total("minecraft:oak_log")
  w:run(90)
  check(w:total("minecraft:chest") == 0 and w:total("minecraft:oak_log") == logs, "an operator cannot have it used up through a stock target", w.ctl)
  act(w, anna, "keep in stock", "minecraft:chest", "min", 5)
  check(w:run(200, function() return w:total("minecraft:chest") >= 5 end), "an administrator's target may", w.ctl)

  w = secure(nil, nil, rules({ ["minecraft:oak_log"] = { daily = 4 } }))
  mia = enter(w, "mia")
  check(act(w, mia, "send", "minecraft:oak_log", 2) and act(w, mia, "craft", "minecraft:oak_planks", 8) and no(w, mia, "send", "minecraft:oak_log", 1) and no(w, mia, "craft", "minecraft:oak_planks", 4), "a daily allowance counts what jobs use up as well")
  local list = w.ctl.guard.state.requests
  check(#list == 2, "what goes beyond is put to an administrator")
  check(no(w, mia, "approve", list[1].id) and out(w) == 2, "whoever asks cannot approve it")
  anna = enter(w, "anna")
  local id = list[1].id
  check(act(w, anna, "approve", id) and no(w, anna, "approve", id) and out(w) == 3, "an approval is carried out exactly once")
  check(act(w, anna, "reject", list[1].id) and #list == 0, "or it is turned down")
  for _ = 1, 6 do no(w, mia, "send", "minecraft:oak_log", 1) end
  check(#list == 3, "nobody can bury the administrators in requests")

  w = secure(nil, nil, rules({ ["minecraft:oak_log"] = { floor = 70 } }))
  mia = enter(w, "mia")
  act(w, mia, "send", "minecraft:oak_log", 50)
  act(w, mia, "craft", "minecraft:stick", 64) w:run(30)
  check(w:total("minecraft:oak_log") - out(w) >= 70, "a minimum reserve is left alone by people and jobs", w.ctl)

  -- Restricted storage.
  w = secure(nil, nil, function(c) c.vault = { ["minecraft:chest_1"] = true } end)
  mia = enter(w, "mia")
  local held = {}
  for i, x in pairs(w.blocks["minecraft:chest_1"].slots) do held[i] = x.count end
  act(w, mia, "send", "minecraft:oak_log", 1000) act(w, mia, "craft", "minecraft:stick", 500) w:run(60)
  local same = true
  for i, n in pairs(held) do same = same and w.blocks["minecraft:chest_1"].slots[i] and w.blocks["minecraft:chest_1"].slots[i].count == n end
  check(same and no(w, mia, "vault", "minecraft:oak_log", 1), "restricted storage is out of reach for people and jobs", w.ctl)

  -- ----------------------------------------------------------- lockdown
  w = secure({ air = true })
  mia = enter(w, "mia")
  act(w, mia, "craft", "minecraft:chest", 25) w:run(1)
  check(T.jobsLeft(w) == 1, "a job is under way", w.ctl)
  local far = enter(w, "olaf", AIR)
  check(act(w, far, "start lockdown"), "an operator can start a lockdown by radio")
  local all = w:total("minecraft:oak_log") * 4 + w:total("minecraft:oak_planks") + w:total("minecraft:chest") * 8
  local o = out(w)
  check(no(w, mia, "send", "minecraft:oak_log", 1) and no(w, mia, "craft", "minecraft:stick", 4) and no(w, far, "send", "minecraft:oak_log", 1), "nothing is handed out or started")
  check(no(w, far, "lift lockdown") and no(w, enter(w, "boss", AIR), "lift lockdown") and no(w, enter(w, "anna"), "enroll device", "pocket", nil, "full"), "it cannot be lifted by radio, and nobody can be enrolled")
  w:kill(w.ctl) w:boot(w.ctl) w:run(60)
  check(w.ctl.guard:held() and T.screen(w, "LOCKDOWN") and T.jobsLeft(w) == 1 and out(w) == o, "it survives a restart, shows, and keeps the jobs", w.ctl)
  check(w:total("minecraft:oak_log") * 4 + w:total("minecraft:oak_planks") + w:total("minecraft:chest") * 8 == all, "nothing is lost meanwhile", w.ctl)
  check(act(w, enter(w, "anna"), "lift lockdown") and w:run(300, function() return T.jobsLeft(w) == 0 end) and w:total("minecraft:chest") == 25, "lifted at a screen, the job goes on and finishes", w.ctl)
  w.ctl.files["csn/state/guard"] = "{ broken" w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  check(w.ctl.guard:held(), "a damaged security file means lockdown, not freedom", w.ctl)
end

if part("wire") then
  -- ----------------------------------------------------------- hostile computers on the cable
  local w = secure()
  T.mixer(w) w:run(10)
  -- When they last connected changes; who they are and their secrets must not.
  local function known() local o = {} for i, x in pairs(devices(w)) do o[#o + 1] = i .. x.kind .. tostring(x.block) .. x.key .. tostring(x.moved) .. tostring(x.locked) end table.sort(o) return table.concat(o) end
  local start, conf, dev = goods(w), config(w), known()
  local d = devices(w)
  local ch, key
  for _, x in pairs(d) do if x.block == "turtle_1" then ch, key = x.channel, x.key end end
  local tape = {}
  for i, m in ipairs(w.wired) do tape[i] = m end
  for _, m in ipairs(tape) do w:cable(m.ch, m.msg) w:run(0.1) end
  w:run(10)
  check(goods(w) == start and T.jobsLeft(w) == 0, "replaying all " .. #tape .. " messages of the cable does nothing", w.ctl)
  for _, m in ipairs(tape) do assert(not json.serialise(m.msg):find(key, 1, true)) end
  -- Old-style messages, and a stranger who claims to be a turtle, a machine, the controller.
  for _, m in ipairs({ { csn = 1, t = "hello", from = "turtle_1", kind = "turtle", v = "0.6.0-alpha", slots = {} }, { csn = 1, t = "hello", from = "computer_66", kind = "machine", v = "x", cfg = { m = { "create:mixing" }, input = "minecraft:chest_1", output = "minecraft:chest_1" } },
    { csn = 1, t = "craft", to = "turtle_1", from = "controller", n = 1 }, { csn = 1, t = "done", from = "turtle_1", to = "controller", got = 64 }, { csn = 1, t = "ev", from = "computer_20", e = { "char", "x" } }, { csn = 1, t = "controller", id = 666, boot = "evil" },
    { csn = 1, t = "slots", from = "turtle_1", to = "controller", slots = { [1] = { name = "minecraft:diamond", count = 64 } } } }) do w:cable(4717, m) w:run(0.5) end
  w:run(5)
  check(goods(w) == start and config(w) == conf and known() == dev and T.screen(w, "Oak Log") and not T.screen(w, "Diamond"), "open messages make no worker, no items and no order", w.ctl)
  -- A stranger that really hangs on the cable is shown, and nothing more.
  w:chest("computer_66", "computercraft:computer", 1, {})
  w:cable(4717, { csn = 1, t = "hello", from = "computer_66", kind = "machine", v = "0.6.0-alpha" }) w:run(1)
  check(#w.ctl.core.links:strangers() == 1 and not w.ctl.core.workers.computer_66, "an unknown computer is listed for the administrator only")
  -- Forged with a wrong key.
  local bad = ("7"):rep(64)
  local n = ("ab"):rep(8)
  for i = 1, 30 do
    w:cable(ch, { t = "h1", n = n, e = 9e14 + i, m = crypt.hmac(crypt.bytes(bad), "h1" .. n .. ("%d"):format(9e14 + i)) })
    w:cable(ch, crypt.seal(crypt.session(crypt.bytes(bad), n, n).up, '{"t":"hello","block":"turtle_1"}'))
    w:run(0.3)
  end
  T.startJob(w, "stick", "Stick", 4) T.press(w, " Start ")
  check(w:run(60, function() return T.jobsLeft(w) == 0 end) and w:total("minecraft:stick") == 4, "forged messages do not disturb the real turtle", w.ctl)
  check(w.ctl.files["csn/state/devices"]:find(key, 1, true), "nor its secret")
  -- Senseless and huge ones, from everywhere at once.
  local junk = { "x", 5, true, {}, { t = "h1" }, { t = "d" }, { csn = 1 }, { csn = {}, t = {} }, { csn = 1, t = "hello", from = {}, kind = {} }, { csn = 1, t = "hello", from = ("x"):rep(9999), kind = "turtle" },
    { t = "d", s = 0 / 0, b = "", m = "" }, { t = "d", s = 1, b = ("x"):rep(200000), m = ("y"):rep(32) }, { t = "h1", n = {}, e = {}, m = {} }, { t = "h2", n = n, m = n }, { csn = 1, t = "controller", id = "x" }, { csn = 1, t = "controller", id = 1 / 0 } }
  for _, m in ipairs(junk) do w:cable(4717, m) w:cable(ch, m) w:run(0.3) end
  check(w.ctl.on and w.t1.on and T.screen(w, "Stick"), "senseless and oversized messages break neither side", w.ctl)
  -- Flood both channels while something is being made.
  T.startJob(w, "chest", "Chest", 4) T.press(w, " Start ")
  for _ = 1, 200 do for _ = 1, 15 do w:cable(ch, junk[4]) w:cable(4717, junk[7]) end w:run(0.1) end
  check(w.ctl.on, "a flood on the cable is survived", w.ctl)
  check(w:run(200, function() return T.jobsLeft(w) == 0 end) and w:total("minecraft:chest") == 4, "and the job finishes after it", w.ctl)
  local logs = 0
  for p, t in pairs(w.ctl.files) do if p:find("^csn/audit/") then logs = logs + #t end end
  check(logs < 200000, "without filling the disk with log lines (" .. logs .. " bytes)")

  -- A turtle that is really enrolled but lies.
  w = secure()
  w:run(5)
  for _, x in pairs(devices(w)) do if x.block == "turtle_1" then ch, key = x.channel, x.key end end
  start = goods(w)
  local core = w.ctl.core
  inside(w, function() for id, x in pairs(core.links.devices) do if x.block == "turtle_1" then
    local link = core.links.links[id].active
    for _, m in ipairs({ { t = "hello", role = "machine", kind = "machine", cfg = { m = { "create:mixing" }, input = "minecraft:chest_1" } }, { t = "hello", slots = "x" }, { t = "hello", slots = { { slot = 99, item = "minecraft:diamond", amount = 1e9 } } },
      { t = "ev", e = { "char", "x" } }, { t = "screen", w = 51, h = 19 }, { answer = 1, t = "done", ok = true }, { t = "shell" }, { t = "key", key = bad }, { t = "gone" }, { t = "hello", block = "minecraft:chest_1" } }) do core.links:message(id, x, link, m) end
  end end end)
  w:run(10)
  check(goods(w) == start and w.ctl.on and core.workers.turtle_1.role == "turtle" and not T.screen(w, "Diamond"), "an enrolled turtle stays a turtle, whatever it says", w.ctl)

  -- Moved: a stolen turtle put at another place in the network.
  w = secure({ turtles = 1 })
  w.t1.net = "turtle_1"
  local boss = enter(w, "boss")
  local id
  for i, x in pairs(devices(w)) do if x.block == "turtle_1" then id = i end end
  check(act(w, boss, "lock device", id), "a device is locked")
  start = goods(w)
  act(w, boss, "craft", "minecraft:stick", 4) w:run(40)
  check(w:total("minecraft:stick") == 0 and T.jobsLeft(w) == 1, "and gets no more work", w.ctl)
  act(w, boss, "change device", id, "unlock")
  check(w:run(90, function() return T.jobsLeft(w) == 0 end) and w:total("minecraft:stick") >= 4, "until it is unlocked", w.ctl)
  check(act(w, boss, "remove device", id), "a device is removed") w:run(5)
  check(not w.t1.files["csn/state/link"] and not devices(w)[id], "its secret is gone on both sides")
  -- Whoever kept a copy of the secret has nothing.
  w.t1.files["csn/state/link"] = json.serialise({ key = key, channel = ch }) w:kill(w.t1) w:boot(w.t1)
  act(w, boss, "craft", "minecraft:stick", 8) w:run(40)
  check(T.jobsLeft(w) == 1 and next(core.links.links) ~= 0 and next(devices(w)) == nil, "a copy of a removed secret opens nothing", w.ctl)

  -- Enrolling it again, the whole way through both screens.
  w.t1.files["csn/state/link"] = nil w:kill(w.t1) w:boot(w.t1) w:run(6)
  T.click(w, " Security ") T.press(w, "> Devices") w:run(0.3)
  T.press(w, "turtle_1") w:run(0.3) T.press(w, "Yes, make a code") w:run(1)
  local code = W.show(w.ctl):match("%w%w%w%w%w %w%w%w%w%w %w%w%w%w%w %w%w%w%w%w")
  check(code, "a turtle asks to join and an administrator makes a code", w.ctl)
  for c in code:gsub(" ", ""):gmatch(".") do w:queue(w.t1, "char", c) end w:queue(w.t1, "key", 257)
  check(w:run(90, function() return T.jobsLeft(w) == 0 end), "with the code typed it works, and finishes what waited", w.ctl)
  local text = w.ctl.files["csn/state/devices"]
  check(not text:find((code:gsub(" ", "")), 1, true) and not text:find(crypt.hex(crypt.keyOf(crypt.readCode(code))), 1, true), "the code is worthless afterwards")
  local before = select(2, next(devices(w))).key
  w.later = 30 * 86400000 -- the simulated clock starts in 1970
  act(w, enter(w, "boss"), "change device", (next(devices(w))), "key") w:run(40)
  check(select(2, next(devices(w))).key ~= before and w.ctl.core.links:online((next(devices(w)))), "secrets can be renewed without typing anything")
end

if part("radio") then
  -- ----------------------------------------------------------- the log keeps no secrets, and shows changes
  local w = secure({ air = true })
  local code = T.newCode(w, "all that")
  local boss = enter(w, "boss")
  act(w, boss, "add account", "newbie", "secret pass 9", "member") local _, temp = act(w, boss, "reset password", "newbie")
  act(w, boss, "change own password", T.SECRET, "another good 1")
  act(w, enter(w, "mia"), "send", "minecraft:oak_log", 3)
  local text = ""
  for p, t in pairs(w.ctl.files) do if p:find("^csn/audit/") then text = text .. t end end
  local leaks = {}
  for _, s in ipairs({ "secret pass 9", temp, T.SECRET, "another good 1", (code:gsub(" ", "")), code }) do if text:find(s, 1, true) then leaks[#leaks + 1] = s end end
  for _, d in pairs(devices(w)) do if text:find(d.key, 1, true) then leaks[#leaks + 1] = "key" end end
  check(#leaks == 0 and text:find("mia", 1, true) and text:find("oak_log", 1, true), "the log says who took what, and holds no password, code or secret")
  boss = inside(w, function() local g = w.ctl.guard return g:enter(g.accounts:get("boss"), CABLE) end)
  check(select(2, act(w, boss, "check log")):find("^Whole"), "an untouched log is whole")
  act(w, boss, "export log")
  local export = w.ctl.files["csn-security-log.txt"]
  check(export and export:find("mia", 1, true) and not export:find("another good 1", 1, true), "and can be exported")
  local path
  for p, t in pairs(w.ctl.files) do if p:find("^csn/audit/%d") and t:find("mia", 1, true) then path = p end end
  w.ctl.files[path] = w.ctl.files[path]:gsub("oak_log", "oak_lag", 1) w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  boss = inside(w, function() local g = w.ctl.guard return g:enter(g.accounts:get("boss"), CABLE) end)
  check(select(2, act(w, boss, "check log")):find("NOT WHOLE", 1, true), "a changed line is noticed")

  -- A pocket computer without a login, and one that is stolen while somebody is logged in.
  w = secure({ air = true })
  local p = w:computer("pocket_1", "csn-pocket.lua", nil, nil, "only") w:run(1)
  code = T.newCode(w, "all that")
  for c in code:gsub(" ", ""):gmatch(".") do w:queue(p, "char", c) end w:queue(p, "key", 257) w:run(10)
  check(T.sees(p, "log in") and not T.sees(p, "Oak"), "a paired pocket computer shows nothing without a login", p)
  T.login(w, p, "mia") w:run(1)
  check(T.sees(p, "Oak Log"), "a member logs in on it", p)
  local id
  for i, d in pairs(devices(w)) do if d.kind == "pocket" then id = i end end
  local copy = p.files["csn/state/link"]
  boss = enter(w, "boss")
  act(w, boss, "remove device", id) w:run(3)
  check(T.sees(p, "Join CSN") and not T.sees(p, "Oak") and not w.ctl.guard.sessions[2], "removed, it is out at once", p)
  p.files["csn/state/link"] = copy w:kill(p) w:boot(p) w:run(20)
  check(not T.sees(p, "log in") and not T.sees(p, "Oak"), "and stays out with a copy of its secret", p)
end

if part("screens") then
  -- ----------------------------------------------------------- everything on the Security tab, by hand
  local w = secure({ air = true })
  local function go(page) T.click(w, " Items ") w:run(0.3) T.click(w, " Security ") w:run(0.3) if page then T.press(w, "> " .. page) w:run(0.5) end end
  local function sees(text) return W.show(w.ctl):find(text, 1, true) ~= nil end
  go() check(sees("boss, owner") and sees("normal"), "the first page shows who and what", w.ctl)
  go("People") check(sees("anna") and sees("operator"), "people are listed", w.ctl)
  T.press(w, "+ Add somebody") w:run(0.3) for c in ("rosa"):gmatch(".") do w:queue(w.ctl, "char", c) end w:queue(w.ctl, "key", 257) w:run(5)
  check(sees("Password for rosa"), "a new account gets a password that is shown once", w.ctl)
  local temp = w.ctl.screen.rows[5]:match("%S+") or W.show(w.ctl)
  for _, r in ipairs(w.ctl.screen.rows) do local x = r:match("^(%w[%w-]+)%s*$") if x and #x >= 8 then temp = x end end
  w:queue(w.ctl, "key", 257) w:run(0.5)
  check(sees("ROLE") and sees("member"), "and opens", w.ctl)
  T.press(w, "operator") w:run(0.3)
  check(w.ctl.guard.accounts:get("rosa").role == "operator", "a role is given by tapping it", w.ctl)
  T.press(w, "custom") w:run(0.3) for _ = 1, 1 do w:queue(w.ctl, "key", 267) w:run(0.3) end
  check(sees("LIMITS") or sees("no limit") or sees("yes"), "rights and limits are shown", w.ctl)
  for c in ("250"):gmatch(".") do w:queue(w.ctl, "char", c) end w:run(0.3)
  for _ = 1, 3 do if not sees("Items a day") then w:queue(w.ctl, "key", 267) w:run(0.3) end end
  T.press(w, "Items a day") w:run(0.3)
  check(w.ctl.guard.accounts:get("rosa").limits.items == 250, "a limit is typed and tapped", w.ctl)
  local pocketless = inside(w, function() local s, why = w.ctl.guard:login(CABLE, "rosa", temp) return s and select(2, w.ctl.guard:act(s, "send", "minecraft:oak_log", 1)) or why end)
  check(tostring(pocketless):find("password of your own", 1, true), "with the password that works once nothing can be done but choosing one: " .. tostring(pocketless))
  go("Devices") check(sees("turtle_1") and sees("TRUSTED"), "devices are listed", w.ctl)
  T.press(w, "turtle_1") w:run(0.3) check(sees("crafting turtle") and sees("new secret"), "a device has a page", w.ctl)
  T.press(w, "new secret") w:run(0.3) check(sees("Done"), "with its actions", w.ctl)
  go("Who is") check(sees("boss on controller") and sees("this one"), "sessions are listed", w.ctl)
  go("Security log") check(sees("log in") and sees("add account"), "the log is shown", w.ctl)
  T.typeIn(w, "rosa") w:run(0.5) check(sees("add account") and not sees("enroll"), "searched", w.ctl)
  T.press(w, " Check ") w:run(3) check(sees("Whole"), "and checked", w.ctl)
  T.press(w, " Export ") w:run(1) check(w.ctl.files["csn-security-log.txt"], "and exported", w.ctl)
  go("Settings") for c in ("600"):gmatch(".") do w:queue(w.ctl, "char", c) end w:run(0.3) T.press(w, "after doing nothing") w:run(0.3)
  check(w.ctl.guard:setting("idle") == 600, "a setting is changed", w.ctl)
  T.press(w, "Everything needs approval") w:run(0.3) check(w.ctl.guard.state.strict and sees("ON"), "everything can be made to need approval", w.ctl)
  local mia = enter(w, "mia") act(w, mia, "send", "minecraft:oak_log", 7)
  go("Requests") check(sees("mia") and sees("Oak Log"), "a request is shown", w.ctl)
  T.press(w, "Approve") w:run(4) check(out(w) == 7, "and approved", w.ctl)
  go("Settings") T.press(w, "New recovery code") w:run(3) check(sees("paper"), "a new recovery code is shown once", w.ctl) w:queue(w.ctl, "key", 257) w:run(0.5)
  T.press(w, "Everything needs approval") w:run(0.3)
  T.click(w, " Items ") T.press(w, "Oak Log") w:run(0.3) T.press(w, " Protect ") w:run(0.3)
  T.press(w, "needs approval") w:run(0.3) check(sees("Oak Log") and w.ctl.guard.cfg.rules["minecraft:oak_log"].guard == "ask", "an item is protected from its own page", w.ctl)
  go("Protected") check(sees("Oak Log"), "and listed", w.ctl)
  T.click(w, " Storage ") T.press(w, "chest_1") w:run(0.3) T.press(w, " Restrict ") w:run(1) check(sees("Restricted [x]"), "a chest is restricted", w.ctl)
  go("Updates") check(sees("Installed"), "the update page draws", w.ctl)
  w.http = function() return nil, "no net" end
  go() T.press(w, "LOCKDOWN") w:run(0.5) check(w.ctl.guard:held() and sees("LOCKDOWN"), "a lockdown is one tap away", w.ctl)
  w:run(320) go() T.press(w, "Lift the lockdown") w:run(0.3)
  check(sees("still you") and w.ctl.guard:held(), "lifting it asks for the password", w.ctl)
  for c in T.SECRET:gmatch(".") do w:queue(w.ctl, "char", c) end w:queue(w.ctl, "key", 257) w:run(1)
  check(not w.ctl.guard:held(), "and then does it", w.ctl)
  T.click(w, " Lock ") w:run(0.3) check(sees("CSN: log in") and not sees("Oak"), "Lock ends it", w.ctl)

  -- The same pages on a pocket computer and for somebody who may see little.
  local p = w:computer("pocket_1", "csn-pocket.lua", nil, nil, "only") w:run(1)
  local code = T.newCode(w, "all that")
  for c in code:gsub(" ", ""):gmatch(".") do w:queue(p, "char", c) end w:queue(p, "key", 257) w:run(10) T.login(w, p) w:run(1)
  local function tab(name) T.on(w, p, function() T.click(w, " Menu ") w:run(0.6) T.click(w, " " .. name .. " ") w:run(0.6) end) end
  for _, page in ipairs({ "Requests", "People", "Devices", "Who is", "Security log", "Protected", "Settings", "Updates" }) do
    tab("Security") T.on(w, p, function() T.press(w, "> " .. page) w:run(1) end)
    assert(T.sees(p, "Back"), page .. "\n" .. W.show(p))
  end
  check(true, "every page draws on a pocket computer")
  T.on(w, p, function() T.click(w, " Lock ") end) w:run(1.5) T.login(w, p, "vera") w:run(1) tab("Security")
  T.on(w, p, function() T.press(w, "> People") w:run(1) end)
  check(T.sees(p, "Not allowed") and not T.sees(p, "anna"), "a viewer sees no people, devices or log", p)
end

if part("migration") then
  -- ----------------------------------------------------------- from v0.5.2: nothing lost, nobody locked out, nobody let in
  local w = T.airWorld()
  local list = json.unserialise(w.ctl.files["csn/state/devices"])
  local c = json.unserialise(config(w))
  local secret = ("5c"):rep(32)
  c.security, c.stock = nil, { ["minecraft:stick"] = 4 }
  c.workers = { turtle_1 = { role = "turtle", here = true } }
  c.pockets = { abc = { name = "Old phone", key = secret, channel = 23456, rights = "full", pin = "1234", last = 0, seen = 0 } }
  for _, f in ipairs({ "devices", "accounts", "accounts.bak", "guard", "seed" }) do w.ctl.files["csn/state/" .. f] = nil end
  w.ctl.files["csn/state/config"] = json.serialise(c)
  w.t1.files["csn/state/link"] = nil
  w:kill(w.t1) w:boot(w.t1)
  tap(w) w:run(30)
  check(W.show(w.ctl):find("Who owns this CSN?", 1, true) and w:total("minecraft:oak_log") > 0, "after the update the controller starts and asks for its owner", w.ctl)
  local moved = w.moves or 0
  W.put(w, w.blocks["minecraft:chest_2"], "minecraft:dirt", nil, 5) w:run(10)
  check((w.moves or 0) > moved and not next(w.blocks["minecraft:chest_2"].slots), "deposits are put away meanwhile")
  for _, x in ipairs({ "chief", "blue horse 7", "blue horse 7" }) do for ch in x:gmatch(".") do w:queue(w.ctl, "char", ch) end w:queue(w.ctl, "key", 257) w:run(0.2) end w:run(5)
  w:queue(w.ctl, "key", 257) w:run(1)
  local after = json.unserialise(config(w))
  check(T.screen(w, "Oak Log") and after.stock["minecraft:stick"] == 4 and after.roles["minecraft:chest_3"] == "output", "the owner registers; roles and targets are as before", w.ctl)
  check(not after.pockets and not config(w):find(secret, 1, true) and devices(w).abc.key == secret and not devices(w).abc.pin, "paired pocket computers are kept, their secrets in a file of their own")
  local p = w:computer("pocket_1", "csn-pocket.lua", nil, nil, "only")
  p.files["csn/state/pocket"] = json.serialise({ key = secret, channel = 23456, last = 0 }) w:kill(p) w:boot(p) w:run(12)
  check(T.sees(p, "log in") and not T.sees(p, "Oak"), "they connect without a new code, but now ask who is there", p)
  check(#w.ctl.core.links:strangers() == 1 and w:total("minecraft:stick") == 0, "turtles wait until they are enrolled", w.ctl)
  T.click(w, " Security ") T.press(w, "> Devices") w:run(0.3) T.press(w, "turtle_1") w:run(0.3) T.press(w, "Yes, make a code") w:run(1)
  local code = W.show(w.ctl):match("%w%w%w%w%w %w%w%w%w%w %w%w%w%w%w %w%w%w%w%w")
  for ch in code:gsub(" ", ""):gmatch(".") do w:queue(w.t1, "char", ch) end w:queue(w.t1, "key", 257)
  check(w:run(120, function() return w:total("minecraft:stick") >= 4 end), "and then go on with the old targets", w.ctl)
end

if part("boot") then
  -- ----------------------------------------------------------- the shell, and updates
  local w = T.world()
  w:kill(w.ctl)
  w.ctl.program, w.ctl.args, w.ctl.files["csn/part"] = "csn/boot.lua", { "start" }, "controller"
  w:boot(w.ctl) w:run(14)
  check(T.screen(w, "Oak Log"), "the starter runs the controller", w.ctl)
  for _ = 1, 20 do w:queue(w.ctl, "terminate") w:run(0.2) end
  T.startJob(w, "stick", "Stick", 4) w:queue(w.ctl, "terminate") T.press(w, " Start ") w:queue(w.ctl, "terminate")
  check(w:run(60, function() return T.jobsLeft(w) == 0 end) and w.ctl.on and w.ctl.co and coroutine.status(w.ctl.co) ~= "dead", "holding Ctrl+T at the controller does nothing", w.ctl)
  T.click(w, " Security ") T.press(w, "> Settings") w:run(0.3) w.ctl.ends = true T.press(w, "open the shell")
  check(W.show(w.ctl):find("shell is open", 1, true) or tostring(w.ctl.last):find("shell is open", 1, true), "the owner gets into the shell through the menu", w.ctl)

  for _, f in ipairs({ "accounts", "accounts.bak" }) do w.ctl.files["csn/state/" .. f] = "{ broken" end
  w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  local there = W.show(w.ctl):find("damaged", 1, true)
  w:queue(w.ctl, "terminate") w:run(1)
  check(there and tostring(w.ctl.last):find("Ctrl+T to cancel", 1, true), "with both account files destroyed the owner can still get at the computer")
  w:kill(w.ctl)

  local set = json.unserialiseJSON(hostRead("tests/releases.json"))
  local served, bend = set.one, {}
  local function get(o)
    local url = o.url
    local s = url:match("release%.json$") and served.json or url:match("release%.sig$") and served.sig or served.files[url:match("/computer/(.+)$") or ""]
    for _, f in ipairs(bend) do s = f(url, s) or s end
    if not s then return nil, "404" end
    return { readAll = function() return s end, close = function() end }
  end
  local function computer(name)
    w.http = get
    local c = w:computer(name, "csn/boot.lua", { "x" })
    c.own, c.ends = true, true
    c.update = function(...)
      local args = table.pack(...)
      local r
      w:kill(c) w:boot(c)
      c.co = coroutine.create(function() local U = c.env.require("csn.update") U.KEY = set.key r = table.pack(pcall(U[args[1]], table.unpack(args, 2, args.n))) end)
      c.filter, c.events = nil, { { n = 0 } }
      w:run(120, function() return r or not c.on end)
      if not r then return "off" end
      if not r[1] then return nil, tostring(r[2]) end
      return table.unpack(r, 2, r.n)
    end
    return c
  end
  local function has(c, word) return (c.files["csn-turtle.lua"] or ""):find('"' .. word .. '"', 1, true) and (c.files["csn/extra.lua"] or ""):find('"' .. word .. '"', 1, true) and not c.files["csn/switch"] end
  local c = computer("computer_70")
  local ok, err = c.update("install", "turtle")
  check(ok and has(c, "one") and c.settings["shell.allow_disk_startup"] == false, "a signed release is installed, and floppy disks may not start anything: " .. tostring(err))
  c.files["csn/state/keep"] = "me"
  served = set.two
  bend = { function(url, s) if url:find("csn-turtle.lua", 1, true) then return (s:gsub("two", "bad")) end end }
  ok, err = c.update("install") check(not ok and err:find("not the file that was signed", 1, true) and has(c, "one"), "a changed file is refused and nothing is touched")
  bend = { function(url, s) if url:find("release.json", 1, true) then return (s:gsub('"serial":2', '"serial":9')) end end }
  ok, err = c.update("install") check(not ok and err:find("NOT signed", 1, true) and has(c, "one"), "so is a changed list")
  bend = { function(url, s) if url:find("release.sig", 1, true) then return "00" .. s:sub(3) end end }
  ok = c.update("install") check(not ok and has(c, "one"), "a changed signature")
  bend = { function(url, s) if url:find("release.sig", 1, true) then return "" end end }
  ok = c.update("install") check(not ok and has(c, "one"), "a missing one")
  bend = {} served = set.foreign
  ok, err = c.update("install") check(not ok and err:find("NOT signed", 1, true) and has(c, "one"), "and a release signed by somebody else")
  served = set.two
  check(c.update("install") and has(c, "two") and c.files["csn/state/keep"] == "me", "a good update is installed; settings stay")
  served = set.one
  ok, err = c.update("install") check(not ok and err:find("older", 1, true) and has(c, "two"), "an old release is not taken for an update")
  check(c.update("install", nil, "1.0", true) and has(c, "one"), "unless somebody asks for it by name")
  check(c.update("back") and has(c, "two"), "and the version before can be put back")

  -- The power fails at every moment of an update.
  local points = 0
  for at = 1, 400 do
    served = set.one
    local v = computer("computer_71")
    assert(v.update("install", "turtle"))
    served = set.two
    w.victim, w.ops, w.killAt, w.killed = v, 0, at, nil
    v.program, v.args, v.files["csn/part"] = "csn/boot.lua", { "start" }, "turtle"
    v.update("install")
    w.victim = nil
    if not w.killed then w:kill(v) table.remove(w.computers) break end
    points = points + 1
    w:run(3)
    local one, two = has(v, "one"), has(v, "two")
    if not one and not two then error("update crash #" .. at .. " (" .. w.killed .. "): " .. tostring(v.files["csn-turtle.lua"]) .. " / " .. tostring(v.files["csn/extra.lua"]), 0) end
    if not (v.on and v.env.ran == (one and "one" or "two")) then error("update crash #" .. at .. " (" .. w.killed .. "): it does not run: " .. tostring(v.failed or v.last), 0) end
    v.reboot = nil w:kill(v) table.remove(w.computers)
  end
  check(points > 20, "an update survives a power cut at each of " .. points .. " points: the old or the new version, never half")
end

-- ------------------------------------------------------------- several cables
-- The machines of a refinery on a cable of their own (net 2), linked by a chest and two tanks.
local function apart(o)
  o = o or {}
  local w = T.plant()
  for _, n in ipairs({ T.BASIN, "create:basin_2", "create:millstone_1", "create:crushing_wheel_controller_1", "create:depot_1", "minecraft:furnace_9", "create:depot_2", "create:deployer_1" }) do w.blocks[n].net = "2" end
  w:chest("minecraft:chest_50", "minecraft:chest", 27, {})
  w:chest("minecraft:chest_51", "minecraft:chest", 27, {}, { alias = "minecraft:chest_50", net = "2" }).slots = w.blocks["minecraft:chest_50"].slots
  for i = 0, 1 do
    local a = w:tank("create:fluid_tank_" .. 50 + i * 2, "create:fluid_tank", nil, 0)
    local b = w:tank("create:fluid_tank_" .. 51 + i * 2, "create:fluid_tank", nil, 0)
    b.tank, b.alias, b.net = a.tank, a.name, "2"
  end
  local c = json.unserialise(config(w))
  c.nets = { main = "back", use = { right = "work" }, links = {} }
  if not o.bare then
    for a, b in pairs({ ["minecraft:chest_50"] = "minecraft:chest_51", ["create:fluid_tank_50"] = "create:fluid_tank_51", ["create:fluid_tank_52"] = "create:fluid_tank_53" }) do
      table.insert(c.nets.links, { a = a, b = b, net = "right" }) c.roles[a] = "ignore"
    end
  end
  w.ctl.files["csn/state/config"] = json.serialise(c)
  w.ctl.nets = { back = "1", right = "2" }
  w:kill(w.ctl) w:boot(w.ctl)
  return w
end
local function linksEmpty(w)
  for _, n in ipairs({ "minecraft:chest_50", "create:fluid_tank_50", "create:fluid_tank_52" }) do
    local b = w.blocks[n]
    if b.slots and next(b.slots) or b.tank and b.tank.amount > 0 then return n .. " is not empty" end
  end
end
-- A computer of somebody else, reaching everything its cable gives it.
local function thief(w, net)
  local got, b = 0, w:chest("minecraft:chest_666", "minecraft:chest", 27, {}, { net = net })
  local c = w:computer("computer_66" .. net, "csn-machine.lua")
  c.nets = { back = net }
  w:kill(c) c.own = true
  c.files["csn-machine.lua"] = "" -- never started as CSN
  return { steal = function()
    w.over = net
    local reached = {}
    for n, x in pairs(w.blocks) do
      if x ~= b and x.slots and w:on(x, net) and not x.turtle then
        reached[#reached + 1] = n
        local real = x.alias and w.blocks[x.alias] or x
        for i, s in pairs(real.slots) do got = got + W.put(w, b, s.name, s.nbt, s.count) real.slots[i] = nil end
      end
    end
    return got, reached
  end }
end

if part("nets") then T.kitPack(function()
  -- ----------------------------------------------------------- work on a second cable
  local w = apart() tap(w) w:run(14)
  local core = w.ctl.core
  check(core.nets:far(T.BASIN) and not core.nets:far("minecraft:barrel_7") and core.store.invs["minecraft:chest_51"].role == "machine", "the controller knows which block is on which cable")
  T.start(w, "alloy", "Alloy", 10)
  check(T.finished(w) and w:total("test:alloy") == 10 and not T.books(w), "a basin on another cable gets items and fluid through the links: " .. tostring(T.books(w)), w.ctl)
  T.start(w, "oil", "Oil", 600)
  check(T.finished(w) and w:total("test:oil") == 600 and not T.books(w), "and fluids come back the same way", w.ctl)
  T.start(w, "sheet", "Sheet", 20)
  local ok = T.finished(w) w:run(25)
  check(ok and w:total("test:sheet") == 20 and not T.books(w) and not T.idle(w) and not linksEmpty(w), "crushing, smelting and pressing there works, and the links are empty after it: " .. tostring(T.books(w) or T.idle(w) or linksEmpty(w)), w.ctl)
  w.blocks["minecraft:chest_51"].here = false
  T.start(w, "dust", "Dust", 5) w:run(40)
  check(T.jobsLeft(w) == 1 and not T.books(w), "with the link gone the job waits and nothing is lost", w.ctl)
  w.blocks["minecraft:chest_51"].here = true
  check(T.finished(w) and w:total("test:dust") >= 5 and not T.books(w), "and goes on when it is back", w.ctl)

  -- Storage full while something is on its way back.
  w = apart() tap(w) w:run(14)
  T.start(w, "dust", "Dust", 6) w:run(4)
  local spare = {}
  for _, n in ipairs({ "minecraft:chest_1", "create:item_vault_1", "minecraft:barrel_7" }) do
    local b = w.blocks[n]
    for i = 1, b.size do if not b.slots[i] then b.slots[i] = { name = "test:rock" .. n .. i, count = 64 } spare[#spare + 1] = { b, i } end end
  end
  w:run(60)
  check(not T.books(w), "with a full storage the goods stay where they are: " .. tostring(T.books(w)), w.ctl)
  for _, x in ipairs(spare) do x[1].slots[x[2]] = nil end
  w:run(90)
  if T.jobsLeft(w) > 0 then T.click(w, " Jobs ") T.press(w, "Dust") T.press(w, " Resume ") end
  check(T.finished(w) and w:total("test:dust") >= 6 and not T.books(w), "and are put away once there is room", w.ctl)

  -- What can be stolen from where.
  w = apart() tap(w) w:run(14)
  local n, where = thief(w, "2").steal()
  check(n == 0, "a stranger's computer on the refinery cable finds no storage there (" .. #where .. " blocks, all machines and links)")
  w = apart() w.ctl.nets = { back = "1", right = "2", bottom = "3" }
  local c = json.unserialise(config(w)) c.nets.use.bottom = "public" w.ctl.files["csn/state/config"] = json.serialise(c)
  tap(w) w:run(14)
  n, where = thief(w, "3").steal()
  check(n == 0 and #where == 0, "one on the public cable reaches nothing at all")
  n = thief(w, "1").steal()
  check(n > 100, "and one on the storage cable takes everything: no program prevents that (" .. n .. " items gone)")

  -- Setting up a link on screen, and choosing the wrong pair.
  w = apart({ bare = true }) tap(w) w:run(14)
  local boss = enter(w, "boss")
  local before = goods(w)
  check(select(2, act(w, boss, "link cables", "create:fluid_tank_8", "create:fluid_tank_51")) == "These are two different blocks" and goods(w) == before, "a link between two different blocks is found out, and the trial is undone", w.ctl)
  check(not act(w, boss, "link cables", "minecraft:chest_50", "create:fluid_tank_51") and not act(w, boss, "link cables", "minecraft:chest_1", "minecraft:barrel_7") and not act(w, boss, "link cables", T.BASIN, "minecraft:chest_50"), "so are pairs that cannot be one")
  T.click(w, " Security ") T.press(w, "> Networks") w:run(0.3) T.press(w, "> right") w:run(0.3) T.press(w, "Add a link") w:run(0.3)
  T.press(w, "minecraft:chest_50") w:run(0.3) T.press(w, "minecraft:chest_51") w:run(3)
  check(T.screen(w, "chest_50 = ") and goods(w) == before and #w.ctl.core.nets.cfg.links == 1, "the right pair is accepted on screen", w.ctl)
  T.start(w, "dust", "Dust", 3)
  check(T.finished(w) and w:total("test:dust") == 3 and not T.books(w), "and used", w.ctl)
  check(act(w, boss, "remove link", "minecraft:chest_50") and w.ctl.core.store.invs["minecraft:chest_50"].role == "ignore", "a former link does not become storage by itself")
end)

  -- ----------------------------------------------------------- which modem is the storage
  local w = T.world() tap(w) w:run(14)
  check(json.unserialise(config(w)).nets.main == "back", "an existing controller writes down which modem it uses")
  w.ctl.nets = { back = "1", right = "9" }
  for i = 1, 40 do w:chest("minecraft:barrel_9" .. i, "minecraft:barrel", 27, { { "test:bait", 1 } }, { net = "9" }) end
  w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  check(w.ctl.core.nets.main.side == "back" and T.screen(w, "Oak Log") and w.ctl.core.store:count("test:bait") == 0, "a new cable with far more on it is not taken for the storage", w.ctl)
  T.click(w, " Network ") check(T.screen(w, "another wired modem"), "but asked about", w.ctl)
  local boss = enter(w, "boss")
  check(not act(w, boss, "cable use", "back", "public") and not act(w, boss, "cable use", "top", "public") and not act(w, boss, "cable use", "right", "nonsense"), "the storage cable cannot be given away by mistake")
  check(act(w, boss, "cable use", "right", "public"), "its use is chosen by an administrator") w:run(20)
  check(w.ctl.on and w.ctl.core.nets:side("right").use == "public" and w.ctl.core.store:count("test:bait") == 0, "and holds after the restart", w.ctl)
  w.ctl.lit = { right = "computer_0" } w:run(2)
  T.click(w, " Network ") check(T.screen(w, "switch this controller off"), "a lit modem on the public cable is warned about", w.ctl)
  w.ctl.lit = nil

  -- A terminal on it, and what may not be there.
  local t = w:computer("computer_30", "csn-terminal.lua") t.nets = { back = "9" } w:chest("computer_30", "computer", 0, {}, { net = "9", turtle = true }) w:kill(t) w:boot(t)
  local bad = w:computer("turtle_30", "csn-turtle.lua", nil, "turtle") bad.nets = { back = "9" } w.blocks.turtle_30.net = "9" w:kill(bad) w:boot(bad) w:run(10)
  local seen = inside(w, function() return w.ctl.core.links:strangers() end)
  check(#seen == 1 and seen[1].block == "computer_30" and seen[1].net == "right", "on a public cable only a terminal can ask to join")
  boss = enter(w, "boss")
  check(not act(w, boss, "enroll device", "turtle", "turtle_30", nil, "right") and not act(w, boss, "enroll device", "machine", "turtle_30", nil, "right"), "not even an administrator can let a turtle in there")
  local id = select(2, assert(act(w, boss, "enroll device", "terminal", "computer_30", "full", "right")))
  for ch in w.ctl.core.links.devices[id].code:gmatch(".") do w:queue(t, "char", ch) end w:queue(t, "key", 257) w:run(10)
  check(W.show(t):find("log in", 1, true), "the terminal joins over the public cable", t)
  T.login(w, t) w:run(3)
  check(W.show(t):find("Oak Log", 1, true), "and shows the storage to somebody who logs in", t)
  local onIt
  for _, s in pairs(w.ctl.guard.sessions) do if s.place.kind == "public" then onIt = s end end
  check(onIt and tostring(select(2, act(w, onIt, "add account", "evil", "long enough 1", "admin"))):find("private cable") and act(w, onIt, "send", "minecraft:oak_log", 1), "but accounts, devices and settings cannot be changed there, not even by the owner")

  -- Somebody connects the two; before that, somebody only says so.
  local said for _, m in ipairs(w.wired) do if m.net == "9" and type(m.msg) == "table" and m.msg.t == "controller" then said = m.msg end end
  for _, mark in ipairs({ "back", "right", said.on, 5 }) do w:cable(4717, { csn = 1, t = "controller", id = 0, boot = said.boot, on = mark }, nil, nil, "9") end w:run(2)
  check(#inside(w, function() return w.ctl.core.nets:problems(w.ctl.core.links.heard) end) == 0, "nobody on the public cable can fake the alarm for connected cables")
  w.bridge = { ["9"] = "1" } w:run(30)
  local text = inside(w, function() return (w.ctl.core.nets:problems(w.ctl.core.links.heard)[1] or {})[1] end)
  check(tostring(text):find("CONNECTED"), "two cables that touch are noticed: " .. tostring(text))
  w.bridge = nil w:run(80)
  check(#inside(w, function() return w.ctl.core.nets:problems(w.ctl.core.links.heard) end) == 0, "and when they are apart again too")

  -- The storage modem is gone.
  w.ctl.nets = { right = "9" }
  local real = w.booted
  w.booted = function(c) if c == w.ctl then local p, g = c.env.peripheral, c.env.peripheral.getNames p.getNames = function() local o = {} for _, n in ipairs(g()) do if n ~= "back" then o[#o + 1] = n end end return o end end real(c) end
  local held = goods(w)
  w:kill(w.ctl) w:boot(w.ctl) w:run(20)
  check(w.ctl.on and w.ctl.core.nets.missing == "back" and w.ctl.core.store:count("test:bait") == 0 and goods(w) == held, "without its modem the controller waits and takes no other cable instead", w.ctl)
  T.login(w) T.click(w, " Network ") check(T.screen(w, "storage modem on the back side is gone"), "and says so", w.ctl)
end

if part("netcrash") then T.kitPack(function()
  local function verify(item, n, most)
    return function(w)
      w:run(60)
      local got = w:total(item)
      if got < n or got > most then return "made " .. got end
      return T.books(w) or T.idle(w) or linksEmpty(w)
    end
  end
  T.crashes("controller, basin on another cable", "ctl", apart, function(w) T.start(w, "alloy", "Alloy", 4) end, verify("test:alloy", 4, 10), 1)
  T.crashes("controller, wheels, furnace and press on another cable", "ctl", apart, function(w) T.start(w, "sheet", "Sheet", 3) end, verify("test:sheet", 3, 10), 2)
end) end

-- ------------------------------------------------------------- collection points
local MINE, GUEST = "minecraft:barrel_61", "minecraft:barrel_62"
local function counted(w, block, item) local n = 0 for _, s in pairs(w.blocks[block].slots) do if not item or s.name == item then n = n + s.count end end return n end
local function points(o)
  local w = (o and o.air and T.airWorld or T.world)()
  w:chest(MINE, "minecraft:barrel", 27, {}) w:chest(GUEST, "minecraft:barrel", 27, {})
  users(w)
  local c = json.unserialise(config(w))
  c.roles[MINE], c.roles[GUEST] = "station", "station"
  c.stations = { [MINE] = { label = "Mia", users = { mia = true } } }
  w.ctl.files["csn/state/config"] = json.serialise(c)
  tap(w) w:run(14)
  return w
end
if part("stations") then
  local w = points()
  local mia, max, boss = enter(w, "mia"), enter(w, "max"), enter(w, "boss")
  local logs = w:total("minecraft:oak_log")
  check(act(w, mia, "send", "minecraft:oak_log", 5) and counted(w, MINE) == 5 and out(w) == 0, "what somebody sends for goes to their own collection point")
  check(act(w, max, "send", "minecraft:oak_log", 3) and out(w) == 3, "without one it goes to the shared chest, as before")
  check(not act(w, max, "send", "minecraft:oak_log", 1, MINE) and not act(w, max, "fetch", "minecraft:oak_log", 1, MINE) and not act(w, max, "send", "minecraft:oak_log", 1, "minecraft:chest_1") and counted(w, MINE) == 5, "nobody can have things sent to somebody else's, or into any other block")
  check(act(w, mia, "send", "minecraft:oak_log", 2, "") and out(w) == 5, "the shared chest can still be chosen")

  local ok, job = act(w, mia, "fetch", "minecraft:chest", 2)
  check(ok and job.hold and w:run(90, function() return T.jobsLeft(w) == 0 end) and counted(w, MINE, "minecraft:chest") == 0 and out(w) == 5, "a finished order is not put out", w.ctl)
  local jobs = w.ctl.core.jobs
  local o = jobs:orders()[1]
  check(o and o.by == "mia" and o.n == 2 and jobs:free("minecraft:chest") == 0 and w.ctl.core.store:count("minecraft:chest") == 2, "it waits in the storage, set aside")
  check(not act(w, max, "send", "minecraft:chest", 1) and not act(w, max, "collect", o.id) and not act(w, max, "give back", o.id) and not act(w, boss, "collect", o.id), "nobody else can take, collect or cancel it; the owner's account cannot collect it either")
  w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  mia, jobs = enter(w, "mia"), w.ctl.core.jobs
  check(jobs:orders()[1] and jobs:free("minecraft:chest") == 0, "also after a restart")
  T.login(w, nil, "mia") T.click(w, " Jobs ") check(T.screen(w, "READY TO COLLECT"), "it is shown under Jobs", w.ctl)
  T.press(w, "Chest") w:run(0.3) T.press(w, "Collect now")
  check(w:run(20, function() return counted(w, MINE, "minecraft:chest") == 2 end) and w:run(5, function() return T.jobsLeft(w) == 0 end) and #jobs:orders() == 0, "and handed out when its owner says that they are there", w.ctl)
  check(not act(w, mia, "collect", o.id), "once")

  -- Not wanted after all, and quotas.
  act(w, mia, "fetch", "minecraft:oak_log", 10) w:run(10)
  local used = w.ctl.guard:counter("mia").n.items
  o = jobs:orders()[1]
  local free = jobs:free("minecraft:oak_log")
  check(act(w, mia, "give back", o.id) and jobs:free("minecraft:oak_log") == free + 10 and w.ctl.guard:counter("mia").n.items == used - 10, "given back it is stock again, and does not count as taken")
  act(w, mia, "fetch", "minecraft:oak_log", 4) w:run(10)
  w.later = 4 * 86400000 w:kill(w.ctl) w:boot(w.ctl) w:run(45) jobs = w.ctl.core.jobs
  check(#jobs:orders() == 0 and jobs:free("minecraft:oak_log") == w.ctl.core.store:count("minecraft:oak_log"), "what nobody collects goes back after some days")
  mia, boss = enter(w, "mia"), enter(w, "boss")
  local there = counted(w, MINE)
  check(not act(w, enter(w, "max"), "empty collection point", MINE) and act(w, mia, "empty collection point", MINE) and counted(w, MINE) == 0 and there > 0 and w:total("minecraft:oak_log") == logs - w:total("minecraft:chest") * 2, "a collection point is emptied back into the storage by its owner")

  -- For a while.
  max = enter(w, "max")
  check(not act(w, mia, "collection point", GUEST, "user", "mia", true) and act(w, boss, "collection point", GUEST, "guest", "max", 2), "only whoever sets up storage gives them out")
  check(act(w, max, "send", "minecraft:oak_log", 2) and counted(w, GUEST) == 2, "one can be lent")
  w.later = w.later + 3 * 3600000
  check(act(w, max, "send", "minecraft:oak_log", 2) and counted(w, GUEST) == 2 and not act(w, max, "send", "minecraft:oak_log", 2, GUEST), "and that ends by itself")
  check(act(w, boss, "collection point", MINE, "now", true) and act(w, mia, "fetch", "minecraft:oak_log", 6) and w:run(20, function() return counted(w, MINE) == 6 end), "one can be set to be filled at once")
  check(act(w, boss, "delete account", "mia") and not w.ctl.guard.cfg.stations[MINE].users.mia and #jobs:orders() == 0, "with the account its collection points and orders go")
  check(not act(w, boss, "storage block", "minecraft:nothing", "role", "station") and act(w, boss, "storage block", MINE, "role", "ignore") and w.ctl.guard.cfg.stations[MINE] == nil, "one that is taken away is nobody's any more")

  -- Full, then cancelled.
  w = points() mia = enter(w, "mia")
  for i = 1, 27 do w.blocks[MINE].slots[i] = { name = "test:rock", count = 64 } end
  act(w, mia, "fetch", "minecraft:oak_log", 6) w:run(10) jobs = w.ctl.core.jobs
  act(w, mia, "collect", jobs:orders()[1].id) w:run(15)
  check(T.jobsLeft(w) == 1 and w:total("minecraft:oak_log") == logs and tostring(jobs.state.jobs[1].note):find("full"), "a full collection point is waited for", w.ctl)
  w.blocks[MINE].slots[3] = nil
  check(w:run(20, function() return T.jobsLeft(w) == 0 end) and counted(w, MINE, "minecraft:oak_log") == 6, "and then filled", w.ctl)

  -- The pages.
  local function sees(text) return W.show(w.ctl):find(text, 1, true) end
  T.login(w) T.click(w, " Security ") T.press(w, "> Collection") w:run(0.3) check(sees("cannot lock a chest"), "the page says what CSN cannot do", w.ctl)
  T.press(w, "Mia") w:run(0.3) check(sees("WHO MAY COLLECT"), "a collection point has a page", w.ctl)
  T.press(w, "max") w:run(0.3) check(w.ctl.guard.cfg.stations[MINE].users.max, "where people are added with a tap", w.ctl)

  -- A power cut at every step of making, setting aside and handing out.
  local function build() local x = points() return x end
  local function begin(x)
    local s = enter(x, "mia") act(x, s, "fetch", "minecraft:chest", 2)
    x.each = function()
      local c = x.ctl
      local j = c.on and c.core and c.core.jobs
      if j and c.call == nil and x.now % 40 == 0 and j:orders()[1] and #j.state.jobs == 0 and c.core.store.scans > 1 then
        c.call = { fn = function() local g = c.guard local o = j:orders()[1] if o then g:act(g:enter(g.accounts:get("mia"), CABLE), "collect", o.id) end end }
        x:queue(c, "test_call")
      end
    end
  end
  T.crashes("an order made, kept and collected", "ctl", build, begin, function(x)
    x:run(30, function() return counted(x, MINE, "minecraft:chest") >= 2 and T.jobsLeft(x) == 0 end) x:run(10)
    if counted(x, MINE, "minecraft:chest") ~= 2 then return "collected " .. counted(x, MINE, "minecraft:chest") end
    if x:total("minecraft:oak_log") ~= logs - x:total("minecraft:chest") * 2 - x:total("minecraft:oak_planks") / 4 then return "logs lost" end
  end, 1)
end

-- ------------------------------------------------------------- departments, weekly limits, two people
if part("depts") then
  local function no(w, who, ...) local ok, why = act(w, who, ...) return not ok and why ~= "confirm", why end
  local function again(w) w:kill(w.ctl) w:boot(w.ctl) w:run(14) end
  local w = secure(nil, function(l) l.mia.limits = { items7 = 12 } l.dora = T.account("dora", "member") end)
  local boss, anna, mia, max = enter(w, "boss"), enter(w, "anna"), enter(w, "mia"), enter(w, "max")
  local function dept(...) return act(w, boss, "department", ...) end

  -- Weeks.
  check(act(w, mia, "send", "minecraft:oak_log", 10) and select(2, no(w, mia, "send", "minecraft:oak_log", 3)):find("weekly"), "a weekly limit is kept")
  w.later = 86400000 again(w) mia = enter(w, "mia")
  local monday = math.floor((math.floor(inside(w, function() return w.ctl.env.os.epoch("utc") end) / 86400000) + 3) / 7) ~= math.floor((math.floor(inside(w, function() return w.ctl.env.os.epoch("utc") end) / 86400000) + 2) / 7)
  check(monday or no(w, mia, "send", "minecraft:oak_log", 3), "also on the next day")
  w.later = 8 * 86400000 again(w) mia = enter(w, "mia")
  check(act(w, mia, "send", "minecraft:oak_log", 3), "and starts again the week after")

  -- One department.
  boss, max = enter(w, "boss"), enter(w, "max")
  local ok, id = dept(0, "new", "Construction")
  check(ok and no(w, boss, "department", 0, "new", "construction") and no(w, mia, "department", 0, "new", "Mine") and no(w, enter(w, "olaf"), "department", id, "user", "olaf", true), "departments are made by whoever manages accounts")
  dept(id, "user", "max", true) dept(id, "user", "dora", true)
  check(act(w, max, "send", "minecraft:oak_log", 1) and dept(id, "rule", "minecraft:oak_log", "no") and no(w, max, "send", "minecraft:oak_log", 1) and act(w, mia, "send", "minecraft:oak_log", 1), "what it may not have, its people do not get; others do")
  local before = goods(w)
  check(no(w, max, "fetch", "minecraft:chest", 1) and no(w, max, "craft", "minecraft:oak_planks", 4) and no(w, max, "craft", "minecraft:stick", 8) and goods(w) == before, "nor as something made of it, however many steps away")
  dept(id, "rule", "minecraft:oak_log", nil) dept(id, "rule", "@minecraft", "no")
  check(no(w, max, "send", "minecraft:oak_log", 1), "a rule for a whole mod works")
  dept(id, "rule", "minecraft:oak_log", "yes")
  check(act(w, max, "send", "minecraft:oak_log", 1), "with one item of it allowed")
  dept(id, "rule", "@minecraft", nil) dept(id, "rule", "minecraft:oak_log", nil) dept(id, "other", "no") dept(id, "rule", "minecraft:oak_log", "yes")
  check(act(w, max, "send", "minecraft:oak_log", 1) and no(w, max, "craft", "minecraft:stick", 4), "or everything that is not on the list is refused")
  dept(id, "other", "yes")
  w.tags = { ["minecraft:oak_log"] = { ["minecraft:logs"] = true } }
  w.ctl.guard.tags = {} -- looked up without tags before
  dept(id, "rule", "minecraft:oak_log", nil) dept(id, "rule", "#minecraft:logs", "ask")
  local waiting = #w.ctl.guard.state.requests
  local bad, why = no(w, max, "send", "minecraft:oak_log", 2)
  check(bad and #w.ctl.guard.state.requests == waiting + 1 and tostring(why):find("Asked"), "a rule for a tag, and asking for approval: " .. tostring(why))
  check(no(w, max, "craft", "minecraft:stick", 4), "also for what is made of something with that tag")
  local rid = w.ctl.guard.state.requests[#w.ctl.guard.state.requests - 0].id
  for _, r in ipairs(w.ctl.guard.state.requests) do if r.act == "send" and r.user == "max" then rid = r.id end end
  local had = out(w)
  check(act(w, enter(w, "anna"), "approve", rid) and out(w) == had + 2, "an administrator approves it")

  -- Limits shared by everybody in it.
  dept(id, "rule", "#minecraft:logs", nil) dept(id, "limit", "items", 40)
  local dora = enter(w, "dora")
  local start = w.ctl.guard:counter("d:" .. id).n.items or 0
  local left = 40 - start
  check(act(w, max, "send", "minecraft:oak_log", left - 5) and no(w, dora, "send", "minecraft:oak_log", 6) and act(w, dora, "send", "minecraft:oak_log", 5) and no(w, max, "send", "minecraft:oak_log", 1), "a limit of a department counts for everybody in it together")
  again(w) max = enter(w, "max") boss = enter(w, "boss")
  check(no(w, max, "send", "minecraft:oak_log", 1), "also after a restart")
  dept(id, "limit", "items", nil) dept(id, "rule", "minecraft:oak_log", "yes") dept(id, "weekly", "minecraft:oak_log", 4)
  check(act(w, max, "send", "minecraft:oak_log", 3) and no(w, max, "send", "minecraft:oak_log", 2), "one thing can have a weekly amount")
  dept(id, "rule", "minecraft:oak_log", nil)

  -- In two at once: always for one of them.
  local _, id2 = dept(0, "new", "Research")
  dept(id2, "user", "max", true) dept(id, "rule", "minecraft:oak_log", "no")
  check(no(w, max, "send", "minecraft:oak_log", 1) and act(w, max, "work for", id2) and act(w, max, "send", "minecraft:oak_log", 1) and act(w, max, "work for", id) and no(w, max, "send", "minecraft:oak_log", 1), "somebody in two works for the one they choose")
  check(no(w, mia, "work for", id2) and no(w, max, "work for", 999), "but only for their own")
  dept(id, "delete") check(w.ctl.guard.accounts.depts[id] == nil and select(2, dept(0, "new", "Energy")) ~= id, "a number is never used again")

  -- Rights.
  local olaf = enter(w, "olaf")
  check(no(w, max, "stop", true) and dept(id2, "perm", "power", true) and w.ctl.guard:may(max, "power") and not w.ctl.guard:may(mia, "power"), "a department can give its people rights")
  check(no(w, boss, "department", id2, "perm", "accounts", true) and no(w, boss, "department", id2, "perm", "restricted", true) and no(w, olaf, "department", id2, "user", "olaf", true), "never those over people, devices or protected things")
  dept(id2, "user", "max", false)
  check(not w.ctl.guard:may(max, "power"), "which end with it")
  dept(id2, "user", "max", true)

  -- Machines.
  local jobs = w.ctl.core.jobs
  dept(id2, "machines", true)
  check(no(w, max, "craft", "minecraft:stick", 4) and T.jobsLeft(w) == 0, "without a machine of its own a department makes nothing")
  dept(id2, "machine", "turtle_1", true)
  check(act(w, max, "craft", "minecraft:stick", 4) and w:run(60, function() return T.jobsLeft(w) == 0 end), "with one it does", w.ctl)
  dept(id2, "limit", "job", 1)
  bad, why = no(w, max, "craft", "minecraft:chest", 3)
  check(bad and tostring(why):find("one needs"), "an expensive job needs approval: " .. tostring(why))
  dept(id2, "limit", "job", nil) dept(id2, "limit", "jobs", 1)
  dept(id2, "user", "dora", true) dora = enter(w, "dora") w:kill(w.t1)
  check(act(w, max, "craft", "minecraft:stick", 4) and no(w, dora, "craft", "minecraft:stick", 4), "and only so many jobs run at once")
  act(w, max, "cancel job", jobs.state.jobs[1].id) w:run(20)
  dept(id2, "delete") w:boot(w.t1) w:run(10)

  -- Many at the same moment.
  w = secure(nil, function(l) l.mia.limits = { items = 10, jobs = 2, crafts = 24 } end)
  local three = { enter(w, "mia"), enter(w, "mia", AIR), enter(w, "mia", { kind = "cable", name = "t2", id = "t2", cap = "full" }) }
  local function rush(...)
    local a = table.pack(...)
    return inside(w, function()
      local fns, good = {}, 0
      for i = 1, 12 do fns[i] = function() if w.ctl.guard:act(three[i % 3 + 1], table.unpack(a, 1, a.n)) then good = good + 1 end end end
      w.ctl.env.parallel.waitForAll(table.unpack(fns))
      return good
    end)
  end
  w.ctl.guard.cfg.rules["minecraft:iron_ingot"] = { guard = "ask" } -- so that every request has to look something up
  rush("send", "minecraft:oak_log", 3)
  check(out(w) == 9, "twelve requests at the same moment do not get more than the limit (" .. out(w) .. " of 10)")
  w:kill(w.t1)
  local n = rush("craft", "minecraft:stick", 4)
  check(n == 2 and T.jobsLeft(w) == 2, "nor more jobs than allowed (" .. n .. ")")
  local used = w.ctl.guard:counter("mia").n.crafts
  check(used == 8, "and what was refused is not counted (" .. tostring(used) .. ")")
  -- A screen that goes away in the middle.
  inside(w, function()
    local g = w.ctl.guard
    local co = coroutine.create(function() g:alone(function() coroutine.yield() end) end)
    coroutine.resume(co)
  end)
  w:run(65)
  check(act(w, enter(w, "anna"), "send", "minecraft:oak_log", 1), "a screen closed in the middle does not block everybody else")

  -- ----------------------------------------------------------- two people
  w = secure(nil, function(l) l.erik = T.account("erik", "admin") end, function(c) c.vault = { ["minecraft:chest_1"] = true } end)
  boss, anna, mia = enter(w, "boss"), enter(w, "anna"), enter(w, "mia")
  local erik = enter(w, "erik")
  local far = enter(w, "erik", AIR)
  check(no(w, mia, "two people", "vault", true) and no(w, boss, "two people", "send", true) and act(w, boss, "two people", "vault", true) and act(w, boss, "two people", "protect", true) == nil, "what needs two people is chosen; from then on that choice needs two as well")
  local list = w.ctl.guard.state.proposals
  check(#list == 1 and act(w, anna, "agree", list[1].id) and w.ctl.guard.cfg.two.protect and #list == 0, "a second person agrees")
  had = out(w)
  check(no(w, anna, "vault", "minecraft:oak_log", 7) and out(w) == had and #list == 1, "nothing happens with one person")
  id = list[1].id
  check(no(w, anna, "agree", id) and no(w, enter(w, "anna", OWN), "agree", id) and no(w, mia, "agree", id) and no(w, far, "agree", id) and out(w) == had, "not the same person on another screen, not somebody without the right, not from where it may not be done")
  again(w) erik, anna, boss, mia = enter(w, "erik"), enter(w, "anna"), enter(w, "boss"), enter(w, "mia") list = w.ctl.guard.state.proposals
  local fine = act(w, erik, "agree", id)
  check(#list == 0 and fine and out(w) == had + 7 and no(w, erik, "agree", id) and out(w) == had + 7, "agreed to by another, also after a restart, it happens once")
  check(no(w, anna, "change account", "mia", "role", "operator") and no(w, anna, "reset password", "erik") and no(w, boss, "add account", "puppet", "long enough 1", "admin") and w.ctl.guard.accounts:get("mia").role == "member", "nobody can make themselves a second person: roles and passwords need two then")
  for i = #list, 1, -1 do act(w, anna, "disagree", list[i].id) end
  act(w, anna, "protect", "minecraft:oak_log", "guard", "ask")
  act(w, boss, "lock account", "anna")
  check(#list == 1 and no(w, erik, "agree", list[1].id) and not w.ctl.guard.cfg.rules["minecraft:oak_log"], "what somebody asked for who may not any more is not done")
  act(w, boss, "disagree", list[1].id)
  check(no(w, erik, "protect", {}, "guard") and no(w, erik, "protect", ("x"):rep(5000), "guard", "ask") and #list == 0, "nonsense is not kept")
  w.later = 2 * 86400000 act(w, erik, "protect", "minecraft:oak_log", "guard", "ask")
  if #list > 0 then list[1].at = list[1].at - 86400001 end boss = enter(w, "boss")
  check(no(w, boss, "agree", list[1].id), "after a day it is too late")
  local code = select(2, inside(w, function() return w.ctl.guard.accounts:newRecovery() end)) or inside(w, function() return w.ctl.guard.accounts:newRecovery() end)
  check(inside(w, function() return w.ctl.guard:recover(OWN, code, "boss", "a new word 9") end) and not next(w.ctl.guard.cfg.two), "an owner who is left alone gets out of it with the recovery code")

  -- The pages.
  w = secure(nil, nil, function(c) c.vault = { ["minecraft:chest_1"] = true } end)
  local function sees(text) return W.show(w.ctl):find(text, 1, true) end
  local function go(page) T.click(w, " Items ") w:run(0.3) T.click(w, " Security ") w:run(0.3) T.press(w, "> " .. page) w:run(0.4) end
  T.login(w) go("Departments") T.press(w, "Refinery") w:run(0.4)
  local d = next(w.ctl.guard.accounts.depts) check(d and sees("PEOPLE"), "a department is made with a tap", w.ctl)
  T.press(w, "mia") w:run(0.3) check(w.ctl.guard.accounts.depts[d].users.mia, "people are added", w.ctl)
  T.press(w, "+ Add an item") w:run(0.3) for c in ("@create"):gmatch(".") do w:queue(w.ctl, "char", c) end w:queue(w.ctl, "key", 257) w:run(0.6)
  check(sees("everything of create"), "a rule has a page", w.ctl) T.press(w, "  no") w:run(0.3)
  check(w.ctl.guard.accounts.depts[d].rules["@create"].may == "no", "and is set", w.ctl)
  go("Settings") T.press(w, "> What needs") w:run(0.3) w:queue(w.ctl, "key", 267) w:run(0.3) T.press(w, "vault") w:run(0.3) check(w.ctl.guard.cfg.two.vault, "two people can be asked for", w.ctl)
  inside(w, function() local g = w.ctl.guard g:act(g:enter(g.accounts:get("anna"), CABLE), "vault", "minecraft:oak_log", 3) end)
  go("Requests") check(sees("anna wants to"), "what waits is shown", w.ctl) T.press(w, "I agree") w:run(3) check(out(w) == 3, "and done", w.ctl)
end

-- ------------------------------------------------------------- incidents
if part("watch") then
  local function incidents(w, kind) return inside(w, function() local o = {} for _, e in ipairs(w.ctl.core.watch.list) do if not kind or e.kind == kind then o[#o + 1] = e end end return o end) end
  local function kinds(w) local o = {} for _, e in ipairs(incidents(w)) do o[#o + 1] = e.kind .. ":" .. e.who .. " " .. e.text end return table.concat(o, "; ") end
  local function react(w, s, kind, what) return act(w, s, "reaction", kind, what) end

  -- Ordinary work must not look like theft.
  T.kitPack(function()
    local w = T.plant() tap(w) w:run(14)
    for _, x in ipairs({ { "alloy", "Alloy", 10 }, { "oil", "Oil", 600 }, { "sheet", "Sheet", 20 }, { "dust", "Dust", 6 } }) do T.start(w, x[1], x[2], x[3]) assert(T.finished(w), x[1]) w:run(12) end
    local s = enter(w, "boss")
    act(w, s, "send", "test:sheet", 5) w:run(5)
    for i, x in pairs(w.blocks["minecraft:chest_3"].slots) do W.put(w, w.blocks["minecraft:chest_2"], x.name, x.nbt, x.count) w.blocks["minecraft:chest_3"].slots[i] = nil end
    w:run(30)
    w.ctl.guard.cfg.security.loss = 1
    T.start(w, "sheet", "Sheet", 12) assert(T.finished(w)) w:run(30)
    check(#incidents(w) == 0, "making, sending and depositing causes no incident, even at the smallest setting: " .. kinds(w), w.ctl)
  end)

  local w = secure() local boss, mia, anna = enter(w, "boss"), enter(w, "mia"), enter(w, "anna")
  local chest = w.blocks["minecraft:chest_1"]
  local function steal(n) local left = n for i, s in pairs(chest.slots) do if s.name == "minecraft:oak_log" and left > 0 then local x = math.min(left, s.count) s.count, left = s.count - x, left - x if s.count == 0 then chest.slots[i] = nil end end end return n - left end
  steal(20) w:run(40)
  check(#incidents(w, "goods") == 0, "a few items taken by hand are no incident")
  act(w, boss, "security setting", "loss", 30)
  steal(40) w:run(40)
  local got = incidents(w, "goods")
  check(#got == 1 and got[1].level == 2 and got[1].text:find("chest_1"), "much of it is: " .. kinds(w))
  act(w, boss, "close incident", got[1].id) w:run(320)
  boss = enter(w, "boss") assert(act(w, boss, "protect", "minecraft:oak_log", "daily", 1000)) steal(3) w:run(40)
  got = incidents(w, "goods")
  check(#got == 2 and got[2].level == 3 and got[2].n == 3, "of a protected item even one counts, and more")
  w:run(320)
  for _ = 1, 4 do local s for i, x in pairs(chest.slots) do if x.name == "minecraft:oak_log" then s = x x.count = x.count - 2 if x.count <= 0 then chest.slots[i] = nil end break end end W.put(w, w.blocks["create:item_vault_1"], "minecraft:oak_log", nil, 2) w:run(3) end w:run(40)
  check(#incidents(w, "goods") == 2 and got[2].n == 3, "moving things between chests by hand is no loss")

  -- Somebody's computer on the cable.
  local c = w:computer("computer_66", "csn-machine.lua") w:kill(c) c.files["csn-machine.lua"] = "" w:chest("computer_66", "computer", 0, {}, { turtle = true }) w:run(60)
  check(#incidents(w, "computer") == 0, "somebody setting up a computer has two minutes")
  w:run(120) got = incidents(w, "computer")
  check(#got == 1 and got[1].level == 3 and got[1].who == "computer_66", "after that a computer nobody let in is an incident")
  w.blocks.computer_66 = nil w:run(40)
  check(got[1].done and got[1].by == "over", "which ends when it is gone")
  chest.here = false w:run(100) got = incidents(w, "gone")
  check(#got == 1 and got[1].level == 1 and not T.screen(w, "SECURITY: the cable"), "a chest that is unloaded is noted, without an alarm")
  chest.here = true w:run(40) check(got[1].done, "until it is back")

  -- What cannot be chosen.
  local bad = 0
  for kind, k in pairs(w.ctl.core.watch.KINDS) do
    if k[4] == "traffic" then for _, x in ipairs({ "lockdown", "pause", "lock", "strict" }) do if react(w, boss, kind, x) then bad = bad + 1 end end end
    if k[4] == "screen" then for _, x in ipairs({ "lockdown", "pause", "strict" }) do if react(w, boss, kind, x) then bad = bad + 1 end end end
  end
  check(bad == 0 and not react(w, mia, "denied", "pause") and not react(w, boss, "nonsense", "warn") and not react(w, boss, "denied", {}), "nothing that a stranger can cause by sending may lock anything")
  w.ctl.guard.cfg.security.react = { forged = "lockdown", flood = "lockdown", login = "lockdown", register = "lockdown" }
  inside(w, function() for _ = 1, 500 do w.ctl.guard:suspect("forged", "turtle_1", "forged message") w.ctl.guard:suspect("flood", "turtle_1", "x") w.ctl.guard:suspect("register", "the cable", "x") w.ctl.guard:suspect("login", "terminal", "x") end end)
  check(not w.ctl.guard:held() and #incidents(w, "forged") == 1, "not even when the settings file says so; and 500 messages are one incident")
  w.ctl.guard.cfg.security.react = {}

  -- Chosen answers.
  boss, mia = enter(w, "boss"), enter(w, "mia")
  check(react(w, boss, "denied", "pause"), "an account that keeps trying can be paused")
  for _ = 1, 9 do act(w, mia, "stop", true) end
  check(#incidents(w, "denied") == 1 and incidents(w, "denied")[1].what and not w.ctl.guard:who(mia), "it is thrown out")
  local ok, why = inside(w, function() return w.ctl.guard:login(CABLE, "mia", T.SECRET) end)
  check(not ok and tostring(why):find("paused"), "and cannot come back for a while: " .. tostring(why))
  w:kill(w.ctl) w:boot(w.ctl) w:run(14) boss = enter(w, "boss")
  check(not inside(w, function() return w.ctl.guard:login(CABLE, "mia", T.SECRET) end) and #incidents(w, "denied") == 1, "also after a restart; the incidents are kept")
  w.later = 1900000 w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  check(inside(w, function() return w.ctl.guard:login(CABLE, "mia", T.SECRET) end), "until the time is over") boss = enter(w, "boss")
  check(not inside(w, function() return w.ctl.guard:pause("boss", "x") end), "an owner is never paused")
  W.put(w, w.blocks["create:item_vault_1"], "minecraft:oak_log", nil, 300) w:run(5)
  boss = enter(w, "boss") react(w, boss, "burst", "lockdown") act(w, boss, "security setting", "burst", 64)
  local max = enter(w, "max") for _ = 1, 3 do act(w, max, "send", "minecraft:oak_log", 40) end
  check(w.ctl.guard:held() and w.ctl.guard.state.lockdown.by == "CSN", "a lockdown can be chosen for what an account does", w.ctl)
  w.later = w.later + 1900000 w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  check(not w.ctl.guard:held(), "it ends by itself")
  boss = enter(w, "boss")
  inside(w, function() w.ctl.guard:autoLock("test") end) act(w, boss, "start lockdown") w.later = w.later + 1900000 w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  check(w.ctl.guard:held(), "unless somebody makes it last") boss = enter(w, "boss") act(w, boss, "lift lockdown")

  -- Files.
  w:kill(w.ctl) w:boot(w.ctl) w:run(14)
  check(#incidents(w, "files") == 0, "a restart is no change of a file: " .. kinds(w))
  w:kill(w.ctl) w.ctl.files["csn/state/accounts"] = w.ctl.files["csn/state/accounts"]:gsub('role="viewer"', 'role="owner"') w:boot(w.ctl) w:run(14)
  got = incidents(w, "files")
  check(#got == 1 and got[1].who == "accounts" and got[1].level == 4, "an account made owner with an editor is noticed")
  w:kill(w.ctl) w.ctl.files["csn/state/guard"] = w.ctl.files["csn/state/guard"]:gsub("\n%-%-sha256.*", "") w:boot(w.ctl) w:run(14)
  check(#incidents(w, "files") == 2, "so is a file without its seal")

  -- An attacker cannot push out what matters.
  inside(w, function()
    local x = w.ctl.core.watch
    x:report("denied", "keep me", "x") for i = 1, 400 do x:report("computer", "c" .. i, "x", { level = 1 }) end
  end)
  local kept, n = false, 0
  for _, e in ipairs(incidents(w)) do n = n + 1 kept = kept or e.who == "keep me" end
  check(kept and n <= 120, "many small incidents do not push out a serious one (" .. n .. " kept)")

  -- The pages.
  w = secure({ air = true }) boss = enter(w, "boss")
  for _ = 1, 9 do act(w, enter(w, "vera"), "stop", true) end for _ = 1, 9 do local v = enter(w, "vera") for _ = 1, 3 do act(w, v, "stop", true) end end
  local function sees(text) return W.show(w.ctl):find(text, 1, true) end
  T.login(w) T.click(w, " Security ") w:run(0.3) check(sees("1 high"), "the first page counts what is open", w.ctl)
  T.press(w, "> Incidents") w:run(0.3) check(sees("Trying what is"), "incidents are listed", w.ctl)
  T.typeIn(w, "nothing like it") w:run(0.3) check(sees("Nothing found"), "and searched", w.ctl)
  T.click(w, " Security ") w:run(0.3) if not sees("> Incidents") then T.click(w, " Back ") w:run(0.3) end
  T.press(w, "> Incidents") w:run(0.3) T.press(w, "Trying what is") w:run(0.3) check(sees("confirmed violation") and sees("Lock vera"), "each has a page", w.ctl)
  T.press(w, " Dealt with ") w:run(0.3) check(sees("Nothing is open"), "and is closed there", w.ctl)
  T.press(w, " What CSN does ") w:run(0.3) T.press(w, "Large withdrawals") w:run(0.3) check(w.ctl.core.watch:reaction("burst") == "pause" and sees("pause the account"), "answers are chosen with a tap", w.ctl)
  T.click(w, " Back ") w:run(0.3) T.click(w, " Back ") w:run(0.3) T.press(w, "> Who took") w:run(0.5) check(sees("today / week") and sees("mia"), "who took what is on one page", w.ctl)

  -- Who hears of it.
  local p = w:computer("pocket_1", "csn-pocket.lua", nil, nil, "only") w:run(1)
  local code = T.newCode(w, "all that")
  for ch in code:gsub(" ", ""):gmatch(".") do w:queue(p, "char", ch) end w:queue(p, "key", 257) w:run(10) T.login(w, p, "mia") w:run(1)
  inside(w, function() w.ctl.core.watch:report("cables", "Two cables", "touch TEST1") end) w:run(3)
  check(not T.sees(p, "TEST1"), "a member's pocket computer is not told about security", p)
  T.on(w, p, function() T.click(w, " Menu ") w:run(0.6) T.click(w, " Lock ") end) w:run(1.5) T.login(w, p, "anna") w:run(2)
  inside(w, function() w.ctl.core.watch:report("files", "config", "touch TEST2") end) w:run(3)
  check(T.sees(p, "SECURITY: config"), "an administrator's is", p)
end

-- ------------------------------------------------------------- from v0.6.0
if part("from060") then
  -- tests/state-v0.6.0.txt holds the files the real v0.6.0 left behind in this same imitation world.
  local w = T.airWorld()
  local old = json.unserialise(hostRead("tests/state-v0.6.0.txt"))
  local p = w:computer("pocket_1", "csn-pocket.lua", nil, nil, "only")
  w:kill(w.ctl) w:kill(w.t1) w:kill(p)
  for f in pairs(w.ctl.files) do if f:match("^csn/state/") then w.ctl.files[f] = nil end end
  for f, s in pairs(old.ctl) do w.ctl.files[f] = s end
  w.t1.files["csn/state/link"], p.files["csn/state/link"] = old.t1, old.pocket
  w.later = 200000
  local iron = w:total("minecraft:iron_ingot")
  w:boot(w.ctl) tap(w) w:run(14)
  local core = w.ctl.core
  check(T.screen(w, "Oak Log") and core.guard.accounts:get("mia").role == "member" and core.guard.accounts:get("anna").role == "admin", "accounts of v0.6.0 log in as before", w.ctl)
  check(core.store.cfg.rules["minecraft:oak_log"].daily == 20 and core.store.cfg.rules["minecraft:iron_ingot"].guard == "ask" and core.store.cfg.roles["minecraft:chest_3"] == "output", "rules and storage roles are kept")
  check(#core.guard.state.requests == 1 and not act(w, enter(w, "mia"), "send", "minecraft:oak_log", 10) and act(w, enter(w, "mia"), "send", "minecraft:oak_log", 5), "the open request and the used-up part of a limit too")
  check(T.jobsLeft(w) == 1 and #core.jobs.state.jobs == 1, "the waiting job is still there", w.ctl)
  check(select(2, act(w, enter(w, "anna"), "check log")):find("Whole"), "the security log goes on without a break")
  check(#core.watch.list == 0, "and the update is not taken for an attack")
  w:boot(w.t1) w:boot(p)
  check(w:run(200, function() return T.jobsLeft(w) == 0 end) and w:total("minecraft:chest") == 1, "the turtle needs no new code, and finishes the job", w.ctl)
  w:run(10) T.login(w, p, "mia") w:run(1)
  check(T.sees(p, "Oak Log"), "nor does the pocket computer", p)
  local logs = w:total("minecraft:oak_log")
  check(logs == 74 - 2 and w:total("minecraft:iron_ingot") == iron and w:total("minecraft:iron_pickaxe") == 1, "no item is missing (" .. logs .. " logs, 2 used)")

  -- A backup computer joins the long way, and a second controller takes it over.
  w:chest("computer_9", "computer", 0, {}, { turtle = true })
  local b = w:computer("computer_9", "csn-backup.lua") w:run(8)
  check(#core.links:strangers() == 1, "a new backup computer says that it is there", w.ctl)
  T.click(w, " Security ") w:run(0.3) T.press(w, "> Devices") w:run(0.3) T.press(w, "computer_9") w:run(0.3) T.press(w, "Yes, make a code") w:run(1)
  local code = W.show(w.ctl):match("%w%w%w%w%w %w%w%w%w%w %w%w%w%w%w %w%w%w%w%w")
  for ch in code:gsub(" ", ""):gmatch(".") do w:queue(b, "char", ch) end w:queue(b, "key", 257) w:run(15)
  check(core.links:online(core.links.byBlock.computer_9), "it is enrolled with a code", b)
  local boss = enter(w, "boss", OWN) act(w, boss, "new backup code")
  check(act(w, boss, "back up now"), "and gets a backup") w:run(5)
  w:kill(w.ctl) w:run(20) w:queue(b, "char", "n") w:run(3)
  local kept = 0 for f in pairs(b.files) do if f:match("^csn/backups/s%d") then kept = kept + 1 end end
  check(W.show(b):find("Join CSN", 1, true) and kept >= 1, "without its controller N makes it ready for another one; the backups stay", b)
end

-- ------------------------------------------------------------- backups
if part("backup") then
  local BK = "computer_9"
  local function kept(w, kind) local o = {} for f in pairs(w.bk.files) do local n = f:match("^csn/backups/(" .. (kind or "s") .. "%d+)$") if n then o[#o + 1] = n end end table.sort(o, function(a, b) return tonumber(a:sub(2)) < tonumber(b:sub(2)) end) return o end
  local function path(n) return "csn/backups/" .. n end
  local function state(w, f) return json.unserialise(w.ctl.files["csn/state/" .. f] or "{}") end
  local function site(more, config)
    local w = T.world() users(w, more)
    if config then local c = state(w, "config") config(c) w.ctl.files["csn/state/config"] = json.serialise(c) end
    w.bk = T.enroll(w, w:computer(BK, "csn-backup.lua"), "backup")
    tap(w) w:run(16)
    return w
  end
  local function own(w) return enter(w, "boss", OWN) end
  local function restart(w) w:kill(w.ctl) w:boot(w.ctl) w:run(16) end
  -- A controller that has never seen this place, with only a new owner on it.
  local function fresh(w, name)
    w:kill(w.ctl)
    for f in pairs(w.ctl.files) do if f:match("^csn/state/") or f:match("^csn/audit/") then w.ctl.files[f] = nil end end
    w.ctl.files["csn/state/accounts"] = json.serialise({ users = { [name] = T.account(name, "owner") } })
    w.ctl.files["csn/state/seed"] = "y"
    w:boot(w.ctl) w:run(5)
    T.enroll(w, w.bk, "backup") w:run(16)
  end
  local function full()
    local w = site() local s = own(w)
    local _, code = assert(act(w, s, "new backup code"))
    assert(act(w, s, "protect", "minecraft:iron_ingot", "daily", 7))
    assert(act(w, s, "department", 0, "new", "Engine crew"))
    assert(act(w, s, "back up now"))
    return w, s, code
  end

  local w = site() local boss = own(w)
  check(w.ctl.core.links:online(w.ctl.core.links.byBlock[BK]), "a backup computer joins like any device", w.ctl)
  local ok, why = act(w, boss, "back up now")
  check(not ok and #kept(w) == 0, "without a code nothing is written: " .. tostring(why))
  check(not act(w, enter(w, "anna", OWN), "new backup code") and not act(w, enter(w, "boss"), "new backup code") and not act(w, enter(w, "mia"), "back up now"), "only the owner makes the code, and only at the controller itself")
  local _, code = act(w, boss, "new backup code")
  check(crypt.readCode(tostring(code)), "the code is one of 20 letters")
  w.ctl.core.backup.due = nil -- not by itself in the middle of these
  ok, why = act(w, boss, "back up now")
  check(ok and #kept(w) == 1, "a backup is made: " .. tostring(why))
  local file = w.bk.files[path(kept(w)[1])]
  local leak = false
  for _, x in ipairs({ "minecraft", "boss", "anna", "turtle", "computer_", "hash", "salt=", code, T.SECRET }) do if file:find(x, 1, true) then leak = x end end
  check(not leak, "nothing in it can be read: " .. tostring(leak))
  leak = false
  for f, s in pairs(w.ctl.files) do if f:match("^csn/") and s:find(code, 1, true) then leak = f end end
  for _, s in pairs(w.bk.files) do if s:find(code, 1, true) then leak = "backup computer" end end
  check(not leak, "the code itself is stored nowhere: " .. tostring(leak))
  local plain = inside(w, function() return (w.ctl.core.backup.open(w.ctl.core.backup.state.key, file)) end)
  local secret = false
  for _, d in pairs(state(w, "devices").devices) do if plain:find(d.key, 1, true) then secret = true end end
  check(plain and plain:find("anna", 1, true) and not secret and not plain:find(w.ctl.core.backup.state.key, 1, true), "inside are the accounts, but no device's secret and not the key")

  -- Damage, everywhere.
  local bad, tried = 0, 0
  inside(w, function()
    local B, key = w.ctl.core.backup, w.ctl.core.backup.state.key
    for i = 1, 60 do
      local at = math.floor(#file * i / 61) + 1
      tried = tried + 2
      if B.open(key, file:sub(1, at - 1) .. string.char((file:byte(at) + 1) % 256) .. file:sub(at + 1)) then bad = bad + 1 end
      if B.open(key, file:sub(1, at - 1)) then bad = bad + 1 end
    end
    if B.open(key, file .. "x") or B.open(key, "") or B.open(key, nil) or B.open(B.keyOf(("A"):rep(20)), file) then bad = bad + 1 end
    -- Two pieces exchanged.
    local long = B.seal(key, ("0123456789abcdef"):rep(1000), 5)
    local h = long:find("\n", 1, true)
    if B.open(key, long) ~= ("0123456789abcdef"):rep(1000) then bad = bad + 100 end
    if B.open(key, long:sub(1, h) .. long:sub(h + 4129, h + 8256) .. long:sub(h + 1, h + 4128) .. long:sub(h + 8257)) then bad = bad + 1 end
    if B.open(key, long:sub(1, h):gsub('"at":5', '"at":6') .. long:sub(h + 1)) then bad = bad + 1 end
  end)
  check(bad == 0, "changed, cut, reordered or relabelled backups are all refused (" .. tried .. " tries)")

  ok, why = act(w, boss, "check backups") check(ok, "the newest is read back and checked: " .. tostring(why))
  local n = kept(w)[1]
  w.bk.files[path(n)] = file:sub(1, 900) .. "?" .. file:sub(902) w:kill(w.bk) w:boot(w.bk) w:run(12)
  ok, why = act(w, boss, "check backups")
  check(not ok and tostring(why):find("damaged"), "damage on the backup computer is found: " .. tostring(why))
  check(not act(w, boss, "restore backup", BK, n) and not w.ctl.files["csn/state/restore"], "and such a backup is not restored")
  w.bk.files[path(n)] = nil w:kill(w.bk) w:boot(w.bk) w:run(12)
  ok, why = act(w, boss, "check backups")
  check(not ok, "missing backups are noticed: " .. tostring(why))
  local newer = "s" .. ("%d"):format(tonumber(n:sub(2)) + 9999)
  w.bk.files[path(newer)] = file w:kill(w.bk) w:boot(w.bk) w:run(12)
  ok, why = act(w, boss, "restore backup", BK, newer)
  check(not ok and tostring(why):find("another backup"), "an old backup under a newer name is refused: " .. tostring(why))
  local odd = false
  for _, x in ipairs({ "../state/link", "s", "s1/../../x", "", "coming" }) do if act(w, boss, "restore backup", BK, x) or inside(w, function() return (w.ctl.core.backup:fetch(BK, x)) end) then odd = x end end
  check(not odd and not act(w, boss, "restore backup", {}, n) and not act(w, boss, "restore backup", BK, nil), "nor anything that is not a backup")

  -- By itself, and thinned out.
  w = full() boss = own(w)
  act(w, boss, "security setting", "backup", 1)
  local before = #kept(w)
  w.later = (w.later or 0) + 3700000 w:run(60)
  check(#kept(w) == before + 1, "CSN makes backups by itself", w.ctl)
  for i = 1, 60 do w.bk.files[path("s" .. ("%d"):format(1000 + i * 1000))] = "old" end
  act(w, own(w), "back up now")
  check(#kept(w) <= 16 and #kept(w) >= 12, "old ones are thinned out (" .. #kept(w) .. " kept)")
  local room = w.disk w.disk = 0
  for _, s in pairs(w.bk.files) do w.disk = w.disk + #s end
  w.disk = w.disk + 20000
  local had = kept(w)
  ok, why = act(w, own(w), "back up now")
  check(#kept(w) >= 3 and kept(w)[#kept(w)] >= had[#had], "with a full disk the newest are kept: " .. tostring(why)) w.disk = room
  w:kill(w.bk) w:run(20)
  ok, why = act(w, own(w), "back up now")
  check(not ok, "a backup computer that is away is said to be: " .. tostring(why))
  w.later = w.later + 9000000 w:run(80)
  check(T.screen(w, "Backup on"), "and shown as a problem when it stays away", w.ctl)

  -- Going back on the same controller.
  w = full() boss = own(w)
  n = kept(w)[1]
  assert(act(w, boss, "delete account", "mia")) assert(act(w, boss, "protect", "minecraft:iron_ingot", "daily", 3))
  assert(act(w, boss, "protect", "minecraft:oak_log", "guard", "no")) assert(act(w, boss, "change account", "olaf", "role", "viewer"))
  assert(act(w, boss, "security setting", "burst", 77))
  local gone for id, d in pairs(w.ctl.core.links.devices) do if d.kind == "turtle" then gone = id end end
  local mark = goods(w)
  assert(act(w, boss, "remove device", gone))
  local counters = {} for id, d in pairs(state(w, "devices").devices) do counters[id] = d.last end
  check(not act(w, enter(w, "anna", OWN), "restore backup", BK, n) and not act(w, enter(w, "boss"), "restore backup", BK, n), "only the owner restores, and only at the controller itself")
  ok, why = act(w, boss, "restore backup", BK, n)
  check(ok, "a backup is restored: " .. tostring(why))
  check(not act(w, boss, "protect", "minecraft:oak_log", "guard", "free"), "until the restart nothing else is changed")
  w:run(25)
  local acc, cfg, dev = state(w, "accounts"), state(w, "config"), state(w, "devices")
  check(acc.users.mia and acc.users.mia.locked == true and not inside(w, function() return w.ctl.guard:login(CABLE, "mia", T.SECRET) end), "an account deleted since comes back locked", w.ctl)
  check(acc.users.olaf.role == "viewer", "one with fewer rights now keeps the fewer")
  check(cfg.rules["minecraft:iron_ingot"].daily == 3 and cfg.rules["minecraft:oak_log"].guard == "no", "protection added since stays")
  check(cfg.security.burst ~= 77, "other settings are as they were")
  local back, behind = false, false
  for id, d in pairs(dev.devices) do if d.kind == "turtle" then back = true end if counters[id] and d.last < counters[id] then behind = true end end
  check(not back and not w.ctl.core.links.devices[gone], "a removed device does not come back")
  check(not behind, "no counter against repeated messages goes back")
  check(#(dev.was or {}) == 1 and dev.was[1].kind == "turtle" and not dev.was[1].key, "but it is listed as missing, without its secret")
  check(goods(w) == mark and not w.ctl.files["csn/state/restore"], "no item was moved, and nothing of the restore is left")
  local fine = true for _, e in ipairs(w.ctl.core.watch.list) do if e.kind == "files" then fine = false end end
  check(fine, "restored files are not taken for changed ones")

  -- Limits that were used up.
  w = site() boss = own(w) act(w, boss, "new backup code") act(w, boss, "protect", "minecraft:oak_log", "daily", 20)
  act(w, boss, "back up now") n = kept(w)[1]
  check(act(w, enter(w, "mia"), "send", "minecraft:oak_log", 18), "a member takes most of the day's share")
  assert(act(w, own(w), "restore backup", BK, n)) w:run(25)
  check(not act(w, enter(w, "mia"), "send", "minecraft:oak_log", 10), "after going back it is still used up", w.ctl)

  -- A new controller.
  w, boss, code = full() n = kept(w)[1]
  fresh(w, "nora") local nora = enter(w, "nora", OWN)
  ok, why = act(w, nora, "restore backup", BK, n)
  check(not ok, "a new controller cannot use it without the code: " .. tostring(why))
  act(w, nora, "use backup code", ("A"):rep(20)) ok, why = act(w, nora, "restore backup", BK, n)
  check(not ok and tostring(why):find("Wrong backup code"), "nor with a wrong one: " .. tostring(why))
  local lower = code:lower():gsub("%w%w%w%w%w", "%0-")
  assert(act(w, nora, "use backup code", lower))
  ok, why = act(w, nora, "restore backup", BK, n) check(ok, "with the code it can: " .. tostring(why)) w:run(25)
  acc, cfg = state(w, "accounts"), state(w, "config")
  local open = 0 for k, u in pairs(acc.users) do if not u.locked and k ~= "nora" then open = open + 1 end end
  check(open == 0 and acc.users.boss and acc.users.nora and not acc.users.nora.locked, "all former accounts are locked, also the former owner", w.ctl)
  check(cfg.roles["minecraft:chest_3"] == "output" and cfg.rules["minecraft:iron_ingot"].daily == 7 and next(acc.depts), "storage, rules and departments are back")
  w.t1.files["x"] = nil w:run(20)
  local alive = false for _, d in pairs(w.ctl.core.links.devices) do if d.kind == "turtle" then alive = true end end
  check(not alive, "the turtle has to be enrolled again")
  check(act(w, enter(w, "nora", OWN), "back up now"), "and it goes on with the code that is on paper")
  local note leak = false for f, s in pairs(w.ctl.files) do if f:match("^csn/audit") then note = true if s:find(code, 1, true) or s:find(lower, 1, true) then leak = true end end end
  check(note and not leak, "a typed code is not in the log")
  ok, why = act(w, enter(w, "nora", OWN), "old log", BK)
  check(ok and w.ctl.files["csn-old-log.txt"] and w.ctl.files["csn-old-log.txt"]:find("boss"), "the old security log can be read again: " .. tostring(why))

  -- Jobs and orders of then.
  w = site() boss = own(w) act(w, boss, "new backup code")
  w:kill(w.t1) w:run(20)
  T.startJob(w, "chest", "Chest", 2) T.press(w, " Start ") w:run(2)
  check(T.jobsLeft(w) == 1, "a job is waiting", w.ctl) act(w, own(w), "back up now") n = kept(w)[1]
  ok, why = act(w, own(w), "restore backup", BK, n)
  check(not ok and tostring(why):find("jobs"), "with jobs running nothing is restored: " .. tostring(why))
  inside(w, function() w.ctl.core.jobs:cancel(w.ctl.core.jobs.state.jobs[1]) end) w:run(5)
  mark = goods(w)
  assert(act(w, own(w), "restore backup", BK, n)) w:run(25)
  local j = w.ctl.core.jobs.state.jobs[1]
  check(j and j.state == "paused" and #j.tasks == 0 and next(j.res) == nil and goods(w) == mark, "it comes back paused, with nothing reserved", w.ctl)
  w:boot(w.t1) w:run(15) inside(w, function() w.ctl.core.jobs:resume(j) end)
  check(w:run(200, function() return T.jobsLeft(w) == 0 end) and w:total("minecraft:chest") == 2, "and is done anew when somebody resumes it (" .. w:total("minecraft:chest") .. ")", w.ctl)
  inside(w, function() local jobs = w.ctl.core.jobs table.insert(jobs:orders(), { id = 900, key = "minecraft:oak_log", n = 5, by = "boss", at = w.ctl.env.os.epoch("utc") }) jobs:save() end)
  act(w, own(w), "back up now") local ns = kept(w)
  inside(w, function() local jobs = w.ctl.core.jobs jobs:giveBack(jobs:order(900)) end)
  assert(act(w, own(w), "restore backup", BK, ns[#ns])) w:run(25)
  ok, why = inside(w, function() local jobs = w.ctl.core.jobs return jobs:bring(jobs:order(900)) end)
  check(not ok and tostring(why):find("backup"), "an order is not handed out twice: " .. tostring(why))
  check(not act(w, enter(w, "mia"), "confirm order", 900) and act(w, own(w), "confirm order", 900) and not w.ctl.core.jobs:order(900).unsure, "until somebody who may says it was not")

  -- Two people.
  w = full() n = kept(w)[1]
  act(w, own(w), "change account", "anna", "role", "owner") act(w, own(w), "two people", "protect", true)
  ok, why = act(w, own(w), "restore backup", BK, n)
  check(not ok and tostring(why):find("Somebody else"), "where two people are needed, going back needs two as well: " .. tostring(why))
  local p = w.ctl.guard.state.proposals[1]
  ok, why = act(w, enter(w, "anna", OWN), "agree", p and p.id) w:run(25)
  check(ok and state(w, "config").two.protect == true, "and the rule itself survives: " .. tostring(why))

  -- Hostile backup computer: answers with nonsense.
  w = full() boss = own(w)
  local worst = {}
  for i, r in ipairs({ { list = "x" }, { list = { 1, {}, { name = {} }, { name = "s1", size = "x" }, { name = "../x" } } }, { d = "zz", n = 1 }, { d = "00", n = 1e9 }, { d = "00", n = -1 }, { d = 5 }, { d = ("0"):rep(7000), n = 1 }, {}, { ok = true, sum = "x" }, { n = 0 / 0, d = "00" } }) do
    local a, b = pcall(inside, w, function()
      local links, real = w.ctl.core.links, w.ctl.core.links.ask
      links.ask = function() return r end
      local x = table.pack(pcall(function() w.ctl.core.backup:list(BK) w.ctl.core.backup:oldLog(BK) return w.ctl.core.backup:restore(BK, "s1") end))
      links.ask = real
      if not x[1] then error(x[2], 0) end
      return x[2]
    end)
    if not a or b then worst[#worst + 1] = i .. ": " .. tostring(b) end
  end
  check(#worst == 0 and w.ctl.on, "a backup computer that answers nonsense is refused: " .. table.concat(worst, "; "))

  -- A big installation: many pieces, and nobody takes them for a flood.
  w = site(nil, function(c) c.notes = {} for i = 1, 4000 do c.notes[i] = ("big %d "):format(i) .. ("x"):rep(40) end end) boss = own(w) act(w, boss, "new backup code")
  ok, why = act(w, boss, "back up now") local large = w.bk.files[path(kept(w)[#kept(w)] or "")] or ""
  check(ok and #large > 200000 and #large < 400000, "a large backup arrives whole (" .. math.floor(#large / 1000) .. " KB): " .. tostring(why))
  ok, why = act(w, own(w), "restore backup", BK, kept(w)[#kept(w)]) w:run(25)
  check(ok and #state(w, "config").notes == 4000 and #w.ctl.core.watch.list == 0, "and can be restored, without an incident: " .. tostring(why), w.ctl)

  -- The screens.
  w = site() T.login(w) T.click(w, " Security ") w:run(0.3)
  T.press(w, "> Backups") w:run(0.3) check(T.screen(w, "NONE YET"), "the page says that there is no code yet", w.ctl)
  T.press(w, "Make a backup code") w:run(0.5) check(T.screen(w, "Write it on paper"), "the code is shown once", w.ctl)
  T.press(w, "Done, I noted it") w:run(0.3) T.press(w, " Back up now ") w:run(6)
  check(#kept(w) == 1 and T.screen(w, "BACKUP COMPUTERS"), "a backup with one tap", w.ctl)
  T.press(w, "  " .. BK) w:run(3) check(T.screen(w, "Backups on"), "the versions are listed", w.ctl)
  T.press(w, " KB") w:run(0.5) check(T.screen(w, "Go back to"), "what will happen is explained before", w.ctl)
  T.press(w, " Yes, restore it ") w:run(30) T.login(w) check(T.screen(w, "Oak Log"), "and then it is done", w.ctl)
end

if part("backupcrash") then
  local BK = "computer_9"
  local function site()
    local w = T.world() users(w)
    w.bk = T.enroll(w, w:computer(BK, "csn-backup.lua"), "backup")
    tap(w) w:run(16)
    local s = enter(w, "boss", OWN) assert(act(w, s, "new backup code")) assert(act(w, s, "back up now"))
    return w, s
  end
  local function names(w) local o = {} for f in pairs(w.bk.files) do o[#o + 1] = f:match("^csn/backups/(s%d+)$") end table.sort(o) return o end
  local function call(w, fn)
    w.ctl.call = { fn = fn } w:queue(w.ctl, "test_call")
  end
  -- The controller goes down anywhere in a restore: it is as before or wholly restored, never between.
  local at, runs, done, not_yet = 0, 0, 0, 0
  while true do
    at = at + 1
    local w, s = site()
    local n = names(w)[1]
    assert(act(w, s, "delete account", "mia")) assert(act(w, s, "security setting", "burst", 77)) assert(act(w, s, "protect", "minecraft:oak_log", "guard", "no"))
    local held = goods(w)
    w.victim, w.ops, w.killAt = w.ctl, 0, at
    call(w, function() return w.ctl.guard:act(s, "restore backup", BK, n) end)
    w:run(40)
    local hit = w.killed w.victim = nil
    w:run(20)
    local acc, cfg = json.unserialise(w.ctl.files["csn/state/accounts"]), json.unserialise(w.ctl.files["csn/state/config"])
    local new = acc.users.mia ~= nil
    if new and not acc.users.mia.locked or (cfg.security.burst ~= 77) ~= new or cfg.rules["minecraft:oak_log"].guard ~= "no" or not acc.users.boss or w.ctl.files["csn/state/restore"] or goods(w) ~= held or not w.ctl.on then
      error("crash " .. at .. " in a restore (" .. tostring(hit) .. ") leaves something in between:\n" .. W.show(w.ctl), 0)
    end
    if not hit then assert(new, "without a crash it is restored") break end
    runs = runs + 1 if new then done = done + 1 else not_yet = not_yet + 1 end
  end
  check(runs > 20 and done > 5 and not_yet > 0, ("a restore survives a crash at each of %d points: %d times done, %d times as before"):format(runs, done, not_yet))

  -- The backup computer goes down while it receives one.
  at, runs = 0, 0
  while true do
    at = at + 1
    local w, s = site()
    w.victim, w.ops, w.killAt = w.bk, 0, at
    call(w, function() return w.ctl.guard:act(s, "back up now") end)
    w:run(60)
    local hit = w.killed w.victim = nil w:run(20)
    for _, n in ipairs(names(w)) do
      local text, when = inside(w, function() local b = w.ctl.core.backup local f = b:fetch(BK, n) return b.open(b.state.key, f or "") end)
      if not text or n ~= ("s%d"):format(when) then error("crash " .. at .. " (" .. tostring(hit) .. ") leaves a broken backup " .. n .. ": " .. tostring(when), 0) end
    end
    if #names(w) == 0 then error("crash " .. at .. " lost the earlier backup", 0) end
    assert(act(w, enter(w, "boss", OWN), "back up now"))
    if not hit then break end
    runs = runs + 1
  end
  check(runs > 5, "a backup computer survives a crash at each of " .. runs .. " points: every backup it has is whole")
end
