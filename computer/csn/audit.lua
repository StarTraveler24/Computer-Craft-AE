-- The security log: who did what, from where, and what really moved. Each line carries a hash of
-- everything before it, so a line that was changed or taken out shows. Whoever can edit files on
-- this computer could still write the whole log anew: compare the last hash with one noted elsewhere.
local U = require("csn.util")
local C = require("csn.crypt")
local L = {}
L.__index = L
local DIR = "/csn/audit"
local PER = 400 -- lines in one file

local function lines(path)
  local f = fs.exists(path) and fs.open(path, "r")
  local text = f and f.readAll() or ""
  if f then f.close() end
  local out = {}
  for l in text:gmatch("[^\n]+") do out[#out + 1] = l end
  return out
end
local function split(l) return l:sub(1, 32), l:sub(34) end
local function link(before, body) return C.hex(C.sha256(before .. "\n" .. body)):sub(1, 32) end

--- keep() = how many files of 400 lines may be used
function L.new(keep)
  local self = setmetatable({ keep = keep, many = {} }, L)
  self.first, self.file = nil, 0
  for _, n in ipairs(fs.isDir(DIR) and fs.list(DIR) or {}) do
    n = tonumber(n)
    if n then self.first, self.file = math.min(self.first or n, n), math.max(self.file, n) end
  end
  self.first = self.first or 1
  local last = self.file > 0 and lines(DIR .. "/" .. self.file) or {}
  self.count, self.head = #last, last[#last] and split(last[#last]) or ("0"):rep(32)
  -- Cut short by a crash: the half line stays as it is and is reported by check().
  if #last > 0 and #last[#last] < 34 then self.head = ("0"):rep(32) end
  return self
end

--- e: { u = who, d = where from, a = action, w = what, n = how many really moved, ok = bool, y = why not }
--- Never give this a password, a code or a key.
function L:add(e)
  local t = math.floor(os.epoch("utc") / 1000)
  if not e.ok then
    -- The same refusal over and over is one line with a number, or a flood would push out the rest.
    local key = table.concat({ tostring(e.u), tostring(e.d), tostring(e.a), tostring(e.y) }, "|")
    local m = self.many[key]
    if m and t - m.at < 60 then m.n = m.n + 1 return end
    if m and m.n > 0 then e.x = m.n end -- so many more since the last line
    local n = 0
    for k, v in pairs(self.many) do if t - v.at > 600 then self.many[k] = nil else n = n + 1 end end
    if n > 50 then
      self.lost = (self.lost or 0) + 1
      if self.lost % 50 ~= 1 then return end
    end
    self.many[key] = { at = t, n = 0 }
  end
  local r = { t = t }
  for _, k in ipairs({ "u", "d", "a", "w", "y" }) do if e[k] ~= nil then r[k] = tostring(e[k]):gsub("[%c]", " "):sub(1, 120) end end
  r.n, r.x, r.ok = e.n, e.x, e.ok and 1 or 0
  local body = textutils.serialiseJSON(r)
  if self.file == 0 or self.count >= PER then
    self.file, self.count = self.file + 1, 0
    while self.file - self.first >= math.max(1, self.keep()) do pcall(fs.delete, DIR .. "/" .. self.first) self.first = self.first + 1 end
  end
  if fs.getFreeSpace("/") < 60000 then self.problem = "Little disk space left: the security log is not written" return end
  local head = link(self.head, body)
  local ok, err = pcall(function()
    fs.makeDir(DIR)
    local f = assert(fs.open(DIR .. "/" .. self.file, "a"))
    f.write(head .. " " .. body .. "\n")
    f.close()
  end)
  self.problem = not ok and "The security log cannot be written: " .. tostring(err) or nil
  if ok then self.head, self.count = head, self.count + 1 end
end

--- The newest first: { { t=, u=, ... }, ... }. match(entry) picks, most limits.
function L:find(match, most)
  local out = {}
  for n = self.file, self.first, -1 do
    local all = lines(DIR .. "/" .. n)
    for i = #all, 1, -1 do
      local _, body = split(all[i])
      local ok, e = pcall(textutils.unserialiseJSON, body)
      if ok and type(e) == "table" and (not match or match(e)) then
        out[#out + 1] = e
        if #out >= most then return out end
      end
    end
  end
  return out
end

--- Is the chain whole? Returns true and the last hash, or false and where it breaks.
function L:check()
  local before
  for n = self.first, self.file do
    for i, l in ipairs(lines(DIR .. "/" .. n)) do
      local head, body = split(l)
      -- The oldest line that is left has nothing before it to compare with, except at the very start.
      if before == nil and self.first == 1 then before = ("0"):rep(32) end
      if before and link(before, body) ~= head then return false, "line " .. i .. " of file " .. n .. " was changed, or one before it is missing" end
      before = head
      if i % 50 == 0 then os.queueEvent("csn_yield") os.pullEvent("csn_yield") end
    end
  end
  if before and before ~= self.head then return false, "the end is missing" end
  return true, before or self.head
end

function L.show(e)
  return ("%s %s%s: %s%s%s%s%s"):format(os.date and os.date("%d.%m %H:%M", e.t) or tostring(e.t), e.u or "?", e.d and " @" .. e.d or "", e.a or "?",
    e.w and " " .. e.w or "", e.n and " (" .. e.n .. " moved)" or "", e.ok == 1 and "" or " REFUSED: " .. tostring(e.y), e.x and " (and " .. e.x .. " more times)" or "")
end

--- Write everything into one text file.
function L:export(path)
  local all = self:find(nil, 1e9)
  local f, err = fs.open(path, "w")
  if not f then return nil, err end
  f.write("CSN security log, newest first. Last hash: " .. self.head .. "\n")
  for _, e in ipairs(all) do f.write(L.show(e) .. "\n") end
  f.close()
  return #all
end

return L
