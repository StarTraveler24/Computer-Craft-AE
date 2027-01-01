-- Server-side possession only. Never accept a player name, item ID, health or inventory
-- from radio. The AP cable must be OFF (not a CSN work/public/storage cable), unexposed
-- at the controller and contain only AP managers/detectors. No player extraction API.
local P = {}
local function integer(v, lo, hi)
  return type(v) == "number" and v >= lo and v <= hi and v % 1 == 0
end
local function nameIs(a,b) return type(a) == "string" and type(b) == "string" and a:lower() == b:lower() end
local function call(f, ...)
  local ok, v, why = pcall(f, ...)
  if ok then return v, why end
  return nil, tostring(v)
end
local types = { inventory_manager = true, inventoryManager = true, player_detector = true, playerDetector = true }
local function private(core, name, kind)
  local found
  for _, n in ipairs(core.nets.list) do
    if n.modem.isPresentRemote(name) then
      if found or n.use ~= "off" or n.modem.getNameLocal() then return nil end
      found = n
    end
  end
  if not found then return nil end
  for _, other in ipairs(found.modem.getNamesRemote()) do
    if not types[found.modem.getTypeRemote(other)] then return nil end
  end
  local t = found.modem.getTypeRemote(name)
  if kind == "manager" and t ~= "inventory_manager" and t ~= "inventoryManager" then return nil end
  if kind == "detector" and t ~= "player_detector" and t ~= "playerDetector" then return nil end
  return found.modem
end

function P.read(core, binding)
  if type(binding) ~= "table" or type(binding.user) ~= "string" or type(binding.manager) ~= "string"
      or type(binding.detector) ~= "string" or not integer(binding.computer, 0, 2147483647) then
    return nil, "Bind this pocket at the controller first"
  end
  local ok, m, d = pcall(function()
    return private(core, binding.manager, "manager"), private(core, binding.detector, "detector")
  end)
  if not ok or not m or not d then return nil, "Private AP cable not verified" end
  if not nameIs(call(m.callRemote, binding.manager, "getOwner"), binding.user) then
    return nil, "Memory card owner unavailable or changed"
  end
  local pos = call(d.callRemote, binding.detector, "getPlayer", binding.user)
  if type(pos) ~= "table" or not nameIs(pos.name, binding.user) or type(pos.uuid) ~= "string"
      or type(pos.health) ~= "number" or pos.health ~= pos.health or pos.health <= 0 then
    return nil, "Player is dead, offline, or cannot be verified"
  end
  if binding.uuid and pos.uuid ~= binding.uuid then return nil, "Player UUID changed" end
  local items = call(m.callRemote, binding.manager, "getItems")
  if type(items) ~= "table" then return nil, "Cannot read player possession" end
  local count = 0
  for _, item in pairs(items) do
    if type(item) == "table" and (item.name == "computercraft:pocket_computer_advanced"
        or item.name == "computercraft:pocket_computer_normal") and type(item.components) == "table"
        and item.components["computercraft:computer_id"] == binding.computer
        and integer(item.slot, 0, 35) and item.count == 1 then count = count + 1 end
  end
  if count ~= 1 then return nil, "Pocket is no longer in the owner's inventory" end
  return m, pos.uuid
end

-- Called from the gate and link before any screen/action, not from a device.
function P.check(core, id, username)
  local links = core.links
  local d = links and links.devices[id]
  if not d or d.kind ~= "pocket" or d.locked or d.possessionLost or d.code then return nil, "Pocket locked or not enrolled" end
  local b = d.possession
  if not b then return nil, "Bind this pocket at the controller first" end
  if username and not nameIs(username, b.user) then return nil, "This pocket belongs to another account" end
  local m, why
  if type(b.uuid) == "string" and b.uuid ~= "" then m, why = P.read(core, b)
  else why = "Binding has no verified player UUID" end
  if links.devices[id] ~= d or d.locked or d.possessionLost or d.possession ~= b then return nil, "Pocket changed during check" end
  if not m then
    -- Permanently lock it: a stolen device's secret cannot resume on respawn.
    d.locked, d.possessionLost = true, true
    links:send(id, { t = "gone", locked = true })
    links:drop(id)
    links:save()
    links:tune()
    core.audit:add({d = d.name, u = b.user, a = "pocket auto-locked", w = why, ok = true})
    return nil, why
  end
  return b, m
end

-- AP can insert into a specified empty MAIN inventory slot. Do not remove anything
-- from the player, choose armor/offhand, or let radio specify a direction or slot.
-- The buffer is a dedicated station assigned only to this account.
function P.buffer(core, b)
  if type(b.buffer) ~= "string" or (b.direction ~= "up" and b.direction ~= "down" and b.direction ~= "north"
      and b.direction ~= "south" and b.direction ~= "east" and b.direction ~= "west") then return nil end
  local store, cfg = core.store, core.store.cfg
  local inv, station = store.invs[b.buffer], cfg.stations[b.buffer]
  if not inv or inv.role ~= "station" or not inv.online or not inv.items or inv.size ~= 27
      or (inv.type ~= "minecraft:chest" and inv.type ~= "minecraft:barrel") or cfg.vault[b.buffer]
      or not station or not station.users or station.users[b.user:lower()] ~= true
      or next(station.guests or {}) or next(station.depts or {}) then return nil end
  for user in pairs(station.users) do if user ~= b.user:lower() then return nil end end
  if not core.nets.main.modem.isPresentRemote(b.buffer) then return nil end
  return inv
end

-- Require a physical marker in the intended buffer at enrollment. This catches a
-- wrong direction/adjacent chest, including two otherwise empty chests.
function P.marker(core,b,m)
  if not P.buffer(core,b) then return false end
  local from = core.store:call(b.buffer,"list")
  local ap = call(m.callRemote,b.manager,"getItemsChest",b.direction)
  if type(from) ~= "table" or type(ap) ~= "table" then return false end
  local i, item = next(from)
  local j, a = next(ap)
  return i ~= nil and j ~= nil and next(from,i) == nil and next(ap,j) == nil
    and type(item) == "table" and type(a) == "table" and item.count == 1 and not item.nbt
    and a.count == 1 and a.name == item.name and a.slot == i-1
end

function P.receive(core, id, user, key, limit, session)
  local b, m = P.check(core, id, user)
  if not b then return nil, m end
  if not P.buffer(core,b) or core.store.cfg.stopped or core.guard:held() then return nil, "Private buffer unavailable or stopped" end
  local from = core.store:call(b.buffer, "list")
  local ap = call(m.callRemote, b.manager, "getItemsChest", b.direction)
  if type(from) ~= "table" or type(ap) ~= "table" then return nil, "Cannot verify buffer" end
  local n, entries = 0, {}
  for _, item in pairs(ap) do
    if type(item) ~= "table" or not integer(item.slot, 0, 1000) or not integer(item.count,1,64)
        or type(item.fingerprint) ~= "string" or item.name ~= key then return nil,"Unexpected buffer contents" end
    local actual = from[item.slot+1]
    if not actual or actual.name ~= key or actual.nbt or actual.count ~= item.count or entries[item.slot] then
      return nil, "Buffer is not the configured chest or contains custom items"
    end
    entries[item.slot] = item n = n + item.count
  end
  local actualN = 0
  for _, item in pairs(from) do
    if item.name ~= key or item.nbt then return nil, "Buffer must hold only plain requested items" end
    actualN = actualN + item.count
  end
  if actualN ~= n or n > limit then return nil, "Buffer contents changed or exceed approved amount" end
  local moved = 0
  for slot, item in pairs(entries) do
    for _ = 1, 36 do
      if item.count <= 0 then break end
      local current, mm = P.check(core,id,user)
      if current ~= b or not core.guard:may(session,"items") or core.store.cfg.stopped or core.guard:held() or not P.buffer(core,b) then
        return moved, "Locked during delivery; rest stays in buffer"
      end
      local inv = call(mm.callRemote,b.manager,"getItems")
      if type(inv) ~= "table" then return moved,"Cannot verify empty slots" end
      local occupied = {}
      for _, v in pairs(inv) do if type(v) == "table" and integer(v.slot,0,35) then occupied[v.slot] = true end end
      local target
      for i=9,35 do if not occupied[i] then target=i break end end
      if not target then return moved,"No safe empty main-inventory slot" end
      -- Exact slot, fingerprint, item and amount; AP inserts without dropping anything.
      local verified, safeModem = P.check(core,id,user)
      if verified ~= b or not core.guard:may(session,"items") or not P.buffer(core,b)
          or core.guard:held() or core.store.cfg.stopped then return moved,"Locked before insertion" end
      local got = call(safeModem.callRemote,b.manager,"addItemToPlayer",b.direction,
        {name=key, fingerprint=item.fingerprint, fromSlot=slot, toSlot=target, count=item.count})
      if not integer(got,0,item.count) or got == 0 then return moved,"Delivery incomplete; rest stays in buffer" end
      moved, item.count = moved+got, item.count-got
    end
  end
  return moved
end
return P
