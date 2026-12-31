-- CSN crafting turtle. Needs a crafting table equipped and a wired modem beside it, switched on.
-- Remembers what it was doing, so being unloaded in the middle of a craft loses nothing.
local U = require("csn.util")
local Net = require("csn.net")
local PATH = "/csn/state/turtle"

local modem = U.wiredModem()
if not modem then error("Place a wired modem next to this turtle", 0) end
while not modem.getNameLocal() do
  print("Right-click the wired modem so it turns red...")
  sleep(3)
end
if not turtle.craft then error("Equip a crafting table: put it in slot 1 and run 'equip 1 left'", 0) end

local net = Net.new(modem, modem.getNameLocal())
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
    finish(ok, err)
  end
  return { ok = last.ok, err = last.err, max = last.max }
end

print("CSN crafting turtle " .. net.me .. " is ready")
parallel.waitForAny(function()
  net:listen(function(msg)
    if msg.t == "craft" then net:reply(msg, craft(msg))
    elseif msg.t == "inv" then net:reply(msg, { slots = (contents()) }) end
  end)
end, function()
  while true do
    local _, used = contents()
    net:send("all", { t = "hello", v = U.VERSION, role = "turtle", used = used })
    sleep(4)
  end
end)
