-- CSN diagnostics: lists what this computer can reach and what each block can do.
-- Only looks; never moves, switches or changes anything. Writes csn-report.txt.
local lines = {}
local function out(s) lines[#lines + 1] = s end

local function try(fn, ...)
  local r = table.pack(pcall(fn, ...))
  if r[1] then return table.unpack(r, 2, r.n) end
  return nil, tostring(r[2])
end

out("CSN diagnostic report")
out("Computer " .. os.getComputerID() .. ", " .. tostring(_HOST))
out("Kind: " .. (turtle and "turtle" or pocket and "pocket computer" or "computer") .. ", " .. (term.isColour() and "advanced" or "basic"))
out(("Disk: %d of %s bytes free"):format(fs.getFreeSpace("/"), tostring(fs.getCapacity and fs.getCapacity("/") or "?")))
if turtle then out("Crafting table equipped: " .. (turtle.craft and "yes" or "NO")) end
if http then
  local res, err = http.get("https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/packs/index.json")
  if res then res.close() end
  out("Recipes from GitHub: " .. (res and "reachable" or "NOT reachable: " .. tostring(err)))
else out("Recipes from GitHub: HTTP is turned off on this server") end

local kinds, slots, fluid = {}, 0, 0
local function describe(name, how, types, methods, call)
  out("")
  out(name .. "  (" .. how .. ")")
  out("  types: " .. table.concat(types, ", "))
  table.sort(methods)
  out("  methods: " .. table.concat(methods, ", "))
  kinds[types[1]] = (kinds[types[1]] or 0) + 1
  local has = {}
  for _, m in ipairs(methods) do has[m] = true end
  if has.list and has.size then
    local size, list = try(call, "size"), try(call, "list")
    if size and list then
      local used, items, first = 0, 0, nil
      for i, s in pairs(list) do used, items, first = used + 1, items + s.count, first or i end
      slots = slots + size
      out(("  inventory: %d slots, %d used, %d items"):format(size, used, items))
      local limit = has.getItemLimit and size > 0 and try(call, "getItemLimit", 1)
      if limit then out("  slot 1 holds up to " .. limit) end
      if first then
        local d = has.getItemDetail and try(call, "getItemDetail", first)
        out("  first item: " .. list[first].name .. (list[first].nbt and " with item data" or "") .. (d and d.maxCount and ", stacks to " .. d.maxCount or ""))
      end
    else out("  inventory: cannot be read") end
  end
  if has.tanks then
    local tanks, err = try(call, "tanks")
    if not tanks then out("  fluids: cannot be read (" .. tostring(err) .. ")") end
    local any = false
    for i, t in pairs(tanks or {}) do
      if t.name and (t.amount or 0) > 0 then any = true fluid = fluid + t.amount out(("  tank %s: %s, %d mB"):format(tostring(i), t.name, t.amount)) end
    end
    if tanks and not any then out("  fluids: empty (ComputerCraft does not report a tank's capacity)") end
  end
  -- Harmless readings, only where the block really has them.
  for _, m in ipairs({ "getSpeed", "getStress", "getStressCapacity", "getTargetSpeed", "getEnergy", "getEnergyCapacity", "isWireless", "getNameLocal", "getSize" }) do
    if has[m] then
      local a, b = try(call, m)
      out("  " .. m .. " = " .. tostring(a) .. (m == "getSize" and " x " .. tostring(b) or ""))
    end
  end
end

local wired = 0
for _, side in ipairs(peripheral.getNames()) do
  local remote = false
  for _, other in ipairs(peripheral.getNames()) do
    if peripheral.hasType(other, "peripheral_hub") and try(peripheral.call, other, "isPresentRemote", side) then remote = true end
  end
  if peripheral.hasType(side, "peripheral_hub") then wired = wired + 1 end
  describe(side, remote and "on the cable" or "touching this computer", { peripheral.getType(side) }, peripheral.getMethods(side) or {},
    function(m, ...) return peripheral.call(side, m, ...) end)
end

out("")
out("SUMMARY")
for t, n in pairs(kinds) do out(("  %3d  %s"):format(n, t)) end
out("  " .. slots .. " inventory slots, " .. fluid .. " mB of fluid")
if wired == 0 then out("  No wired modem touches this computer: CSN needs one.") end

local f = fs.open("csn-report.txt", "w")
if f then f.write(table.concat(lines, "\n")) f.close() end
textutils.pagedPrint(table.concat(lines, "\n"))
print("Saved as csn-report.txt. To share it: pastebin put csn-report.txt")
