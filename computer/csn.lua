-- csn: look up recipes and switch between servers' recipe packs.
local lib = require("csn.recipes")
local args = { ... }
local cmd = table.remove(args, 1)
local rest = table.concat(args, " ")

local function fail(msg) printError(msg) end

local function open()
  local pack, err = lib.open()
  if not pack then fail(err) return end
  if pack.stale then print("(offline copy: " .. pack.stale .. ")") end
  return pack
end

local function show(r)
  local lines = { r.m .. (r.heat and " [" .. r.heat .. "]" or "") }
  for _, o in ipairs(r.o) do
    local n = o.f and (o.n > 0 and o.n .. " mB" or "?") or o.n .. "x"
    lines[#lines + 1] = "  = " .. n .. " " .. lib.describe(r, o) ..
      (o.c and " " .. (math.floor(o.c * 1000 + 0.5) / 10) .. "%" or "")
  end
  for k, i in ipairs(r["in"]) do
    local letter = r.grid and string.char(k <= 26 and 64 + k or 70 + k) .. ": " or ""
    local n = i.f and (i.n > 0 and i.n .. " mB" or "?") or i.n .. "x"
    lines[#lines + 1] = "  " .. letter .. n .. " " .. lib.describe(r, i) .. (i.keep and " (not used up)" or "")
  end
  if r.grid then lines[#lines + 1] = "  grid " .. table.concat(r.grid, " / ") end
  if r.loops and r.loops > 1 then lines[#lines + 1] = "  steps repeat " .. r.loops .. " times" end
  if r.note then lines[#lines + 1] = "  note: " .. r.note end
  textutils.pagedPrint(table.concat(lines, "\n"))
end

if cmd == "find" and rest ~= "" then
  local pack = open()
  if not pack then return end
  local hits = pack:search(rest)
  if #hits == 0 then return print("Nothing craftable matches '" .. rest .. "'.") end
  local lines = {}
  for _, h in ipairs(hits) do lines[#lines + 1] = h.id .. (h.kind == "fluid" and " (fluid)" or "") end
  textutils.pagedPrint(table.concat(lines, "\n"))
elseif cmd == "recipe" and rest ~= "" then
  local pack = open()
  if not pack then return end
  local id = rest:find(":", 1, true) and rest or "minecraft:" .. rest
  local total = 0
  for _, kind in ipairs({ "item", "fluid" }) do
    local list, err = pack:make(id, kind)
    if not list then return fail("Could not get recipes: " .. err) end
    for _, r in ipairs(list) do show(r) end
    total = total + #list
  end
  if total == 0 then print("No recipe for " .. id .. " in this pack. Try: csn find <name>") end
elseif cmd == "packs" then
  local index, err = lib.packs()
  if not index then return fail("Could not list packs: " .. err) end
  local current = settings.get("csn.pack", "warzone")
  for name, p in pairs(index.packs) do
    print((name == current and "* " or "  ") .. name .. " - " .. p.name .. " (" .. p.recipes .. " recipes)")
  end
elseif cmd == "use" and args[1] then
  local base = args[2] or settings.get("csn.base", lib.DEFAULT_BASE)
  local pack, err = lib.open({ pack = args[1], base = base })
  if not pack then return fail(err) end
  settings.set("csn.pack", args[1])
  settings.set("csn.base", base)
  settings.save()
  print("Now using " .. pack.manifest.name .. " (" .. pack.manifest.recipes .. " recipes)")
elseif cmd == "sync" then
  local pack = open()
  if not pack then return end
  local _, y = term.getCursorPos()
  local ok, err = pack:sync(function(n, total)
    term.setCursorPos(1, y)
    term.clearLine()
    term.write("Saving " .. n .. "/" .. total)
  end)
  print()
  if not ok then return fail("Stopped: " .. err) end
  print("All recipes saved. CSN can now work without internet.")
else
  print("csn find <words>       search craftable items")
  print("csn recipe <item id>   show how to make it")
  print("csn packs              list server packs")
  print("csn use <pack> [url]   switch server")
  print("csn sync               save all for offline use")
end
