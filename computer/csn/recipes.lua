-- CSN recipe reader. Fetches recipes from a GitHub recipe pack when they are needed
-- and remembers them on disk, so the server's recipe list never has to be installed.
--
--   local recipes = require("csn.recipes").open()
--   for _, r in ipairs(recipes:make("create:shaft")) do print(r.id) end
--
-- See docs/RECIPE-PACKS.md for the recipe format.

local M = {}

M.DEFAULT_BASE = "https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main"
M.FORMAT = 1
local CACHE = "/csn/cache"
local KEEP_IN_MEMORY = 6
-- Never fill the disk: the controller must always be able to save its jobs.
M.RESERVE = 400000

local function download(url)
  if not http then return nil, "HTTP is turned off on this server" end
  local res, err, failed = http.get({ url = url, binary = true, timeout = 20 })
  if not res then
    local code = failed and failed.getResponseCode and failed.getResponseCode()
    if failed and failed.close then failed.close() end
    return nil, (err or "request failed") .. (code and " (" .. code .. ")" or "")
  end
  local body = res.readAll()
  res.close()
  if not body then return nil, "empty response" end
  return body
end

local function decode(text)
  local ok, value = pcall(textutils.unserialiseJSON, text)
  if ok and type(value) == "table" then return value end
  return nil, "damaged data"
end

local function readFile(path)
  if not fs.exists(path) or fs.isDir(path) then return nil end
  local f = fs.open(path, "rb")
  if not f then return nil end
  local s = f.readAll()
  f.close()
  return s
end

-- Saving is only an optimisation: a full disk must never break a lookup.
local function saveFile(path, body)
  local tmp = path .. ".tmp"
  local ok = pcall(function()
    fs.makeDir(fs.getDir(path))
    local f = assert(fs.open(tmp, "wb"))
    local wrote, err = pcall(f.write, body)
    f.close()
    if not wrote then error(err, 0) end
    if fs.exists(path) then fs.delete(path) end
    fs.move(tmp, path)
  end)
  if not ok then pcall(fs.delete, tmp) end
  return ok
end

local function trim(url) return (url:gsub("/+$", "")) end

--- List the packs a repository offers: { default = name, packs = { [name] = {name=, recipes=} } }
function M.packs(base)
  local body, err = download(trim(base or settings.get("csn.base", M.DEFAULT_BASE)) .. "/packs/index.json")
  if not body then return nil, err end
  local index, why = decode(body)
  if not index or type(index.packs) ~= "table" then return nil, why or "not a recipe pack list" end
  return index
end

-- The release that is installed here lists the recipe packs that belong to it, with the SHA-256 of
-- every file. Such a pack is taken from exactly that release and checked. Packs from elsewhere work
-- as well, but nobody vouches for them.
local function pinned(name)
  local release = decode(readFile("/csn/release") or "")
  local p = release and type(release.packs) == "table" and release.packs[name]
  if type(p) == "table" and type(p.list) == "table" and type(p.files) == "table" and type(release.ref) == "string" then return p, release.ref end
end
local function sha(body) local C = require("csn.crypt") return C.hex(C.sha256(body)) end

local Pack = {}
Pack.__index = Pack

--- Open a pack. opts: base, pack, offline (never use the network).
function M.open(opts)
  opts = opts or {}
  local self = setmetatable({}, Pack)
  self.base = trim(opts.base or settings.get("csn.base", M.DEFAULT_BASE))
  self.name = opts.pack or settings.get("csn.pack", "warzone")
  if not self.name:match("^[%w_-]+$") then return nil, "bad pack name: " .. self.name end
  self.url = self.base .. "/packs/" .. self.name
  self.dir = CACHE .. "/" .. self.name
  if self.base == M.DEFAULT_BASE then
    local pin, ref = pinned(self.name)
    if pin then self.pin, self.signed, self.url = pin, true, M.DEFAULT_BASE:gsub("[^/]+$", ref) .. "/packs/" .. self.name end
  end
  self.offline = opts.offline or false
  self.loaded, self.recent = {}, {}
  local ok, err = self:refresh()
  if not ok then return nil, err end
  return self
end

function Pack:use(manifest)
  self.manifest = manifest
  self.loaded, self.recent = {}, {}
end

--- Check for a newer version of the pack; falls back to the saved copy when offline.
function Pack:refresh()
  local path, source = self.dir .. "/pack.json", self.dir .. "/source"
  local err = "offline"
  if self.pin then
    -- It can never change, so a saved copy is as good as a new one.
    local body = readFile(path)
    if body and sha(body) == self.pin.list[2] then self:use(decode(body)) self.stale = nil return true end
  end
  if not self.offline then
    local body
    body, err = download(self.url .. "/pack.json")
    if body and self.pin and sha(body) ~= self.pin.list[2] then body, err = nil, "it is not the list that was signed" end
    if body then
      local m, why = decode(body)
      if m and m.format == M.FORMAT and type(m.files) == "table" then
        self:use(m)
        self.stale = nil
        -- The saved list belongs to one address; never mix two repositories.
        if saveFile(source, self.url) then saveFile(path, body) end
        self:clean()
        return true
      end
      err = m and "pack needs a different CSN version" or why
    end
  end
  local saved = not self.pin and readFile(source) == self.url and readFile(path)
  local m = saved and decode(saved)
  if m and m.format == M.FORMAT then
    self:use(m)
    self.stale = err
    return true
  end
  return nil, "Cannot load recipe pack '" .. self.name .. "': " .. tostring(err)
end

-- Delete saved recipe files that the current version no longer uses.
function Pack:clean()
  local dir = self.dir .. "/recipes"
  if not fs.isDir(dir) then return end
  local wanted = {}
  for _, f in ipairs(self.manifest.files) do wanted[f[1]] = true end
  for _, name in ipairs(fs.list(dir)) do
    if not wanted[name] then pcall(fs.delete, dir .. "/" .. name) end
  end
end

-- Save a recipe file, making room by dropping other saved ones (they can be fetched again).
function Pack:keep(name, body, strict)
  local dir = self.dir .. "/recipes"
  local function fits() return fs.getFreeSpace("/") - #body - 1000 >= M.RESERVE end
  if not fits() and not strict and fs.isDir(dir) then
    for _, old in ipairs(fs.list(dir)) do
      if fits() then break end
      pcall(fs.delete, dir .. "/" .. old)
    end
  end
  return fits() and saveFile(dir .. "/" .. name, body)
end

-- File names contain a hash of their contents, so a saved file can never be out of date.
function Pack:fetch(n, strict)
  local file = self.manifest.files[n]
  local path = self.dir .. "/recipes/" .. file[1]
  local body = readFile(path)
  if body and #body == file[2] then return body end
  if self.offline then return nil, "recipe file is not saved on this computer" end
  local err
  body, err = download(self.url .. "/recipes/" .. file[1])
  if not body then return nil, err end
  if #body ~= file[2] then return nil, "incomplete download" end
  if self.pin and sha(body) ~= self.pin.files[file[1]] then return nil, "a recipe file is not the one that was signed" end
  self:keep(file[1], body, strict)
  return body
end

function Pack:load(n)
  if self.loaded[n] then return self.loaded[n] end
  local body, err = self:fetch(n)
  if not body then return nil, err end
  local data
  data, err = decode(body)
  if not data then
    pcall(fs.delete, self.dir .. "/recipes/" .. self.manifest.files[n][1])
    return nil, err
  end
  for _, r in ipairs(data.recipes) do
    r.groups = data.groups
  end
  self.loaded[n] = data
  table.insert(self.recent, n)
  if #self.recent > KEEP_IN_MEMORY then self.loaded[table.remove(self.recent, 1)] = nil end
  return data
end

local function where(tbl, id)
  local ns, path = id:match("^([^:]+):(.+)$")
  return ns and tbl[ns] and tbl[ns][path]
end

local function outputKey(o) return o.f or (o.v and o.i .. "@" .. o.v) or o.i end
M.outputKey = outputKey

--- Every recipe that makes this item (or fluid). Returns {} when there is none,
--- or nil and a message when the recipes could not be fetched.
--- Recipes that only give it as a lucky extra are left out unless extras is true
--- or there is no other way to get it.
function Pack:make(id, kind, extras)
  if not id:find(":", 1, true) then id = "minecraft:" .. id end
  local fluid = kind == "fluid"
  local function gather(wantExtra, found)
    for _, n in ipairs(where(fluid and self.manifest.fluids or self.manifest.items, id) or {}) do
      if (n < 0) == wantExtra then
        local data, err = self:load(math.abs(n))
        if not data then return nil, err end
        for _, r in ipairs(data.recipes) do
          local main, extra = false, false
          for at, o in ipairs(r.o) do
            if (o.f ~= nil) == fluid and outputKey(o) == id then
              if at > 1 and o.c then extra = true else main = true end
            end
          end
          if wantExtra and extra and not main or not wantExtra and main then found[#found + 1] = r end
        end
      end
    end
    return found
  end
  local function look()
    local found, err = gather(false, {})
    if found and (extras or #found == 0) then return gather(true, found) end
    return found, err
  end
  local found, err = look()
  if not found and not self.offline then
    -- The pack may have been updated while this program was running.
    local rev = self.manifest.rev
    if self:refresh() and self.manifest.rev ~= rev then found, err = look() end
  end
  return found, err
end

--- Craftable things whose ID contains every word of text. Returns { {id=, kind=}, ... }.
function Pack:search(text, limit)
  local words = {}
  for w in text:lower():gmatch("%S+") do words[#words + 1] = w end
  local out = {}
  for _, kind in ipairs({ "item", "fluid" }) do
    for ns, paths in pairs(self.manifest[kind .. "s"]) do
      for path in pairs(paths) do
        local id, all = ns .. ":" .. path, true
        for _, w in ipairs(words) do
          if not id:find(w, 1, true) then all = false break end
        end
        if all then out[#out + 1] = { id = id, kind = kind } end
      end
    end
  end
  table.sort(out, function(a, b)
    if #a.id ~= #b.id then return #a.id < #b.id end
    if a.id ~= b.id then return a.id < b.id end
    return a.kind < b.kind
  end)
  for i = #out, (limit or #out) + 1, -1 do out[i] = nil end
  return out
end

--- The item IDs that satisfy an ingredient, any one of which will do.
function M.options(recipe, ing)
  if ing.i then return { ing.i } end
  if ing.g then return recipe.groups[ing.g].items end
  return {}
end

--- A short readable name for an ingredient or output.
function M.describe(recipe, x)
  if x.f then return x.f .. " (fluid)" end
  if x.i then return outputKey(x) end
  local g = recipe.groups[x.g]
  return "any " .. (g.tag or (g.items[1] .. " +" .. (#g.items - 1)))
end

--- Save every recipe on this computer, for use without internet.
function Pack:sync(progress)
  for n = 1, #self.manifest.files do
    local body, err = self:fetch(n, true)
    if not body then return nil, err end
    if not fs.exists(self.dir .. "/recipes/" .. self.manifest.files[n][1]) then
      return nil, "not enough disk space"
    end
    if progress then progress(n, #self.manifest.files) end
  end
  return true
end

return M
