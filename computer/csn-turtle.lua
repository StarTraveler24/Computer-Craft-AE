-- CSN crafting turtle. Needs a crafting table equipped and a wired modem beside it, switched on.
-- Remembers what it was doing, so being unloaded in the middle of a craft loses nothing.
local U = require("csn.util")
local Client = require("csn.client")
local PATH = "/csn/state/turtle"

local modem, me = Client.cable("turtle")
if not turtle.craft then error("Equip a crafting table: put it in slot 1 and run 'equip 1 left'", 0) end

local net = Client.new("turtle", modem, me)
local last = U.load(PATH) or {}

local function contents()
  local out, used = {}, 0
  for i = 1, 16 do
    local d = turtle.getItemDetail(i)
    if d then
      out[i] = { k = d.nbt and d.name .. "#" .. d.nbt or d.name, n = d.count }
      used = used + 1
    end
  end
  return out, used
end

local function matches(slots)
  local have = contents()
  for i = 1, 16 do
    local a, b = have[i], slots[i]
    if (a and a.k) ~= (b and b.k) or (a and a.n) ~= (b and b.n) then return false end
  end
  return true
end

local function finish(ok, err)
  last.phase, last.ok, last.err = "done", ok, err
  for i = 1, 16 do
    local d = ok and turtle.getItemDetail(i)
    if d and d.name == last.out then last.max = turtle.getItemDetail(i, true).maxCount break end
  end
  U.save(PATH, last)
end

-- Turned off mid-craft: the inventory shows whether it happened, since crafting is instant.
if last.phase == "crafting" then
  local made = false
  for _, item in pairs((contents())) do if item.k == last.out then made = true end end
  finish(made and not matches(last.slots), "restarted before crafting")
end

local function craft(msg)
  if last.task ~= msg.task then
    if not matches(msg.slots) then return { ok = false, err = "wrong items loaded" } end
    -- craft(0) only checks the recipe.
    if not turtle.craft(0) then return { ok = false, err = "the server does not accept this recipe" } end
    local new = { task = msg.task, phase = "crafting", slots = msg.slots, out = msg.out }
    if not U.save(PATH, new) then return { ok = false, err = "turtle disk is full" } end
    last = new
    turtle.select(16)
    local ok, err = turtle.craft(msg.runs)
    -- Two recipes can look alike: what came out counts, not what was meant.
    local made, other = false, nil
    for _, item in pairs((contents())) do
      if item.k:gsub("#.*", "") == msg.out then made = true else other = item.k end
    end
    local wrong = ok and not made
    if wrong then ok, err = false, "made " .. U.pretty(other or "nothing") .. " instead" end
    last.other = wrong or nil
    finish(ok, err)
  end
  return { ok = last.ok, err = last.err, max = last.max, other = last.other }
end

-- Messages carry slots as a list { slot, item, amount }; anything else in there is refused.
local function readSlots(list)
  local out = {}
  if type(list) ~= "table" or #list > 16 then return nil end
  for _, s in ipairs(list) do
    if type(s) ~= "table" or type(s[1]) ~= "number" or s[1] < 1 or s[1] > 16 or type(s[2]) ~= "string" or type(s[3]) ~= "number" then return nil end
    out[s[1]] = { k = s[2], n = s[3] }
  end
  return out
end

if net.mine then print("CSN crafting turtle " .. me .. " is ready") end
-- Obeys only the controller it was enrolled with.
net:serve(function(msg)
  if msg.t == "craft" then
    msg.slots = readSlots(msg.slots)
    if not msg.slots or type(msg.task) ~= "string" or type(msg.runs) ~= "number" or type(msg.out) ~= "string" then return end
    net:reply(msg, craft(msg))
  elseif msg.t == "inv" then
    local list = {}
    for i, s in pairs((contents())) do list[#list + 1] = { i, s.k, s.n } end
    net:reply(msg, { slots = list })
  end
end, function()
  local _, used = contents()
  return { t = "hello", v = U.VERSION, used = used }
end)
