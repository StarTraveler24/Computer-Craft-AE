-- Installing CSN safely. A release is a list of files with their SHA-256, signed with Ed25519. This
-- computer knows the public key below; the private one is on no server and not on GitHub. So neither
-- a changed download, nor somebody who gets into the GitHub account, can make it run other programs.
-- Everything is fetched and checked first, then switched in one go that survives a restart.
local U = require("csn.util")
local C = require("csn.crypt")
local Sign = require("csn.sign")
local Boot = require("csn.boot")
local M = {}
M.KEY = "fa8c5336314be9459be92c089e39e052d8c8c773b0220813e4514889d9872d2c"
M.REPO = "https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/"
local PREFIX = "CSN release 1\n"

local function get(url, most)
  if not http then return nil, "HTTP is turned off on this server" end
  local res, err = http.get({ url = url, binary = true, timeout = 20 })
  if not res then return nil, tostring(err) end
  local s = res.readAll()
  res.close()
  if not s or #s > most then return nil, "too large" end
  return s
end
local function read(path)
  local f = fs.exists(path) and not fs.isDir(path) and fs.open(path, "rb")
  if not f then return nil end
  local s = f.readAll()
  f.close()
  return s
end
local function write(path, s)
  local ok, err = pcall(function()
    fs.makeDir(fs.getDir(path))
    local f = assert(fs.open(path, "wb"))
    local wrote, why = pcall(f.write, s)
    f.close()
    if not wrote then error(why, 0) end
  end)
  if ok and read(path) ~= s then return nil, "it was not written completely" end
  return ok, err
end
local function yield() os.queueEvent("csn_yield") os.pullEvent("csn_yield") end

--- Check a list of files. Returns it as a table, or nil and why not.
function M.open(text, sig, key)
  sig = type(sig) == "string" and sig:gsub("%s", "") or ""
  if #sig ~= 128 or sig:find("%X") then return nil, "the signature is missing" end
  if not Sign.verify(C.bytes(key or M.KEY), PREFIX .. text, C.bytes(sig), yield) then return nil, "NOT signed by the maker of CSN" end
  local ok, m = pcall(textutils.unserialiseJSON, text)
  if not ok or type(m) ~= "table" or m.format ~= 1 or m.name ~= "CSN" or type(m.serial) ~= "number" or type(m.version) ~= "string"
    or type(m.files) ~= "table" or type(m.parts) ~= "table" or m.ref ~= "v" .. m.version then return nil, "the list makes no sense" end
  return m
end
--- What is installed here: { version=, serial=, ... } or nil before v0.6.0.
function M.installed()
  local s = read("/csn/release")
  local ok, m = pcall(textutils.unserialiseJSON, s or "")
  return ok and type(m) == "table" and m or nil
end

local function fetch(ref)
  local text, err = get(M.REPO .. ref .. "/release.json", 200000)
  local sig = text and get(M.REPO .. ref .. "/release.sig", 1000)
  if not text then return nil, "Could not get the release: " .. tostring(err) end
  local m, why = M.open(text, sig)
  if not m then return nil, "Refused: " .. why end
  return m, text
end
function M.newest()
  local m, err = fetch("main")
  if not m then return nil, err end
  m.newer = m.serial > ((M.installed() or {}).serial or 0)
  return m
end

local STARTUP = [[
-- Starts CSN when this computer loads. Written by the installer.
for _, p in ipairs({ "/csn/boot.lua", "/csn/new/csn/boot.lua", "/csn/old/csn/boot.lua" }) do
  if fs.exists(p) then return assert(loadfile(p, nil, _ENV))("start") end
end
print("CSN is incomplete. Install it again.")
]]
local OLD = { "csn/net.lua", "csn/radio.lua" } -- files of earlier versions

--- Install a release. part = nil: what this computer already is. version = nil: the newest.
--- older = true allows going back to an earlier release on purpose. Returns true, or nil and why.
function M.install(part, version, older, say)
  say = say or function() end
  part = part or read("/csn/part")
  if not part then return nil, "CSN is not installed here" end
  if version and not version:match("^[%w.-]+$") then return nil, "That is not a version" end
  say("Checking the signature...")
  local m, text = fetch(version and "v" .. version or "main")
  if not m then return nil, text end
  if version and m.version ~= version then return nil, "Refused: this is " .. m.version .. ", not " .. version end
  local have = M.installed()
  if have and m.serial < (have.serial or 0) and not older then return nil, m.version .. " is older than " .. tostring(have.version) .. ". Old versions have old holes; csn-update " .. m.version .. " older" end
  local names = m.parts[part]
  if type(names) ~= "table" then return nil, "No such part: " .. part end
  local role = part ~= "recipes" and part ~= "diagnostic"
  local need, files = #text, {}
  for _, f in ipairs(names) do
    local e = m.files[f]
    if type(f) ~= "string" or not f:match("^[%w_/-]+%.lua$") or type(e) ~= "table" or type(e[1]) ~= "number" or type(e[2]) ~= "string" then return nil, "the list makes no sense" end
    need = need + e[1] + 500
  end
  pcall(fs.delete, "/csn/new")
  if fs.getFreeSpace("/") < need + 20000 then pcall(fs.delete, "/csn/old") end
  if fs.getFreeSpace("/") < need + 20000 then pcall(fs.delete, "/csn/cache") end -- recipes can be fetched again
  if fs.getFreeSpace("/") < need + 20000 then return nil, "Not enough disk space" end
  local function put(f, body)
    local ok, err = write("/csn/new/" .. f, body)
    if ok then files[#files + 1] = f return true end
    pcall(fs.delete, "/csn/new")
    return nil, "Could not save " .. f .. ": " .. tostring(err)
  end
  for i, f in ipairs(names) do
    say(("%d/%d %s"):format(i, #names, f))
    local body, err = get(M.REPO .. m.ref .. "/computer/" .. f, m.files[f][1] + 1)
    if not body or #body ~= m.files[f][1] or C.hex(C.sha256(body)) ~= m.files[f][2] then
      pcall(fs.delete, "/csn/new")
      return nil, body and "Refused: " .. f .. " is not the file that was signed" or "Could not get " .. f .. ": " .. tostring(err)
    end
    yield()
    local ok, why = put(f, body)
    if not ok then return nil, why end
  end
  -- Adding a tool to a computer that already has a job must not change what it updates to.
  for f, body in pairs({ ["csn/release"] = text, ["csn/part"] = (role or not fs.exists("/csn/part")) and part or nil, ["startup/csn.lua"] = role and STARTUP or nil }) do
    local ok, why = put(f, body)
    if not ok then return nil, why end
  end
  -- Keep what is here now.
  pcall(fs.delete, "/csn/old")
  local kept, gone, size = {}, {}, 0
  local all = {}
  for _, f in ipairs(files) do all[#all + 1] = f end
  for _, f in ipairs(OLD) do if fs.exists("/" .. f) then all[#all + 1], gone[#gone + 1] = f, f end end
  for _, f in ipairs(all) do size = size + #(read("/" .. f) or "") + 500 end
  if fs.getFreeSpace("/") > size + 20000 then
    local ok = true
    for _, f in ipairs(all) do
      local body = read("/" .. f)
      if body then ok = ok and write("/csn/old/" .. f, body) kept[#kept + 1] = f end
    end
    ok = ok and U.save("/csn/old/list", { kept = kept, all = all })
    if not ok then pcall(fs.delete, "/csn/old") end
  else say("Little disk space: the old version is not kept") end
  -- A floppy disk must not be able to start something else instead of CSN.
  if role and settings then pcall(function() settings.set("shell.allow_disk_startup", false) settings.save() end) end
  -- From here on it happens completely, whatever interrupts it: boot.lua finishes it.
  local ok, err = U.save("/csn/switch", { files = files, remove = gone })
  if not ok then pcall(fs.delete, "/csn/new") return nil, "Could not save: " .. tostring(err) end
  Boot.apply()
  return true, m.version
end

--- Put back the version that was here before. It was checked when it was installed.
function M.back()
  local list = U.load("/csn/old/list")
  if not list then return nil, "No earlier version is kept here" end
  pcall(fs.delete, "/csn/new")
  local files, was, gone = {}, {}, {}
  for _, f in ipairs(list.kept) do
    local body = read("/csn/old/" .. f)
    if not body then return nil, "The old version is incomplete" end
    local ok, err = write("/csn/new/" .. f, body)
    if not ok then pcall(fs.delete, "/csn/new") return nil, tostring(err) end
    files[#files + 1], was[f] = f, true
  end
  for _, f in ipairs(list.all) do if not was[f] and fs.exists("/" .. f) then gone[#gone + 1] = f end end
  local ok, err = U.save("/csn/switch", { files = files, remove = gone })
  if not ok then return nil, tostring(err) end
  Boot.apply()
  return true
end

return M
