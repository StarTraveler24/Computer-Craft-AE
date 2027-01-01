-- CSN backup computer: keeps encrypted backups of the controller. It has no key for them and cannot
-- read them. Put it on the storage cable, best in another chunk or room than the controller.
local U = require("csn.util")
local C = require("csn.crypt")
local Client = require("csn.client")
local modem, me = Client.cable("computer")
local net = Client.new("backup", modem, me)
local DIR = "/csn/backups/"
local PIECE, MOST, SPARE = 3000, 4000000, 60000
fs.makeDir(DIR)

local function read(path)
  local f = fs.exists(path) and fs.open(path, "rb")
  if not f then return nil end
  local s = f.readAll()
  f.close()
  return s
end
local function names(kind)
  local out = {}
  for _, n in ipairs(fs.list(DIR)) do if n:match("^" .. kind .. "%d+$") then out[#out + 1] = n end end
  table.sort(out, function(a, b) return tonumber(a:sub(2)) > tonumber(b:sub(2)) end)
  return out
end
-- Keep the last 12, the newest of each of the last 14 days, and the newest of each of 8 weeks before.
-- The oldest go first when the disk is full, but never the last three.
local function thin(need)
  local all, days, weeks = names("s"), {}, {}
  local first = all[1] and tonumber(all[1]:sub(2)) or 0
  local kept = {}
  for i, n in ipairs(all) do
    local t = tonumber(n:sub(2))
    local day, week = math.floor(t / 86400000), math.floor(t / 604800000)
    local keep = i <= 12 or first - t < 14 * 86400000 and not days[day] or first - t < 70 * 86400000 and not weeks[week]
    days[day], weeks[week] = true, true
    if keep then kept[#kept + 1] = n else fs.delete(DIR .. n) end
  end
  while #kept > 3 and fs.getFreeSpace("/") < need do fs.delete(DIR .. table.remove(kept)) end
  local logs = names("a")
  while #logs > 20 or #logs > 1 and fs.getFreeSpace("/") < need do fs.delete(DIR .. table.remove(logs)) end
end

local coming -- { name =, i =, size = }: one at a time
local TMP = DIR .. "coming"
local function put(m)
  local name = type(m.name) == "string" and m.name:match("^[sa]%d+$") and #m.name < 20 and m.name
  if not name or type(m.i) ~= "number" or type(m.n) ~= "number" or type(m.d) ~= "string" or #m.d > PIECE * 2 or m.d:find("%X") then return { err = "makes no sense" } end
  if m.i == 1 then
    if m.n * PIECE > MOST then return { err = "too large" } end
    thin(m.n * PIECE * 2 + SPARE)
    if fs.getFreeSpace("/") < m.n * PIECE * 2 + SPARE then return { err = "its disk is full" } end
    coming = { name = name, i = 0, n = m.n }
    if fs.exists(TMP) then fs.delete(TMP) end
  end
  if not coming or coming.name ~= name or coming.n ~= m.n then return { err = "start again" } end
  if m.i == coming.i then if m.i < m.n then return { ok = true } end -- the answer was lost
  elseif m.i ~= coming.i + 1 then return { err = "start again" }
  else
    local f = fs.open(TMP, "ab")
    if not f then return { err = "cannot write" } end
    local ok = pcall(f.write, C.bytes(m.d))
    f.close()
    if not ok then return { err = "its disk is full" } end
    coming.i = m.i
  end
  if m.i < m.n then return { ok = true } end
  -- Whole: only now does it get its name, after it was read back.
  local have = read(TMP) or read(DIR .. name)
  local sum = have and C.hex(C.sha256(have))
  if sum ~= m.sum then coming = nil return { err = "it arrived damaged" } end
  if fs.exists(TMP) then
    if fs.exists(DIR .. name) then fs.delete(DIR .. name) end
    fs.move(TMP, DIR .. name)
  end
  return { ok = true, sum = sum }
end

local open -- the last file read, so that a restore does not read it a hundred times
local function handle(m)
  local r
  if m.t == "put" then open = nil r = put(m)
  elseif m.t == "list" then
    local list = {}
    for _, n in ipairs(names(m.log and "a" or "s")) do if #list < 60 then list[#list + 1] = { name = n, size = fs.getSize(DIR .. n) } end end
    r = { list = list }
  elseif m.t == "get" then
    local name = type(m.name) == "string" and m.name:match("^[sa]%d+$")
    if name and (not open or open.name ~= name) then local s = read(DIR .. name) open = s and { name = name, s = s } or nil end
    if not name or not open or type(m.i) ~= "number" then r = { err = "It does not have that" }
    else r = { d = C.hex(open.s:sub((m.i - 1) * PIECE + 1, m.i * PIECE)), n = math.ceil(#open.s / PIECE) } end
  end
  if r and m.ask then net:reply(m, r) end
end

local function page()
  term.setBackgroundColour(colours.black) term.setTextColour(colours.white)
  term.clear() term.setCursorPos(1, 1)
  local all = names("s")
  print("CSN backup computer " .. me)
  print("")
  print(#all .. " backups, " .. U.count(fs.getFreeSpace("/") / 1000) .. " KB free")
  if all[1] then print("Newest: " .. os.date("%d.%m.%Y %H:%M", math.floor(tonumber(all[1]:sub(2)) / 1000))) end
  print("")
  print("They are encrypted. This computer cannot read them. To use one: at the controller, Security, Backups.")
  print("")
  print("New controller? Press N once contact is lost, and type the code it shows. The backups stay.")
end
page()
net:serve(function(m) handle(m) if m.t == "put" and m.i == m.n then page() end end, function() return { t = "hello", v = U.VERSION, free = fs.getFreeSpace("/"), count = #names("s") } end)
