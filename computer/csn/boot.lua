-- Starts CSN and keeps it running. Finishes an update that was interrupted. On a computer that is
-- part of the network holding Ctrl+T does nothing: the shell of such a computer is the key to every
-- chest. The ways into the shell: Security, Settings (controller); Security, Devices (all others).
-- Uses nothing else while starting, so that a half finished update cannot stop it.
local B = {}

local function read(path)
  local f = fs.exists(path) and not fs.isDir(path) and fs.open(path, "r")
  if not f then return nil end
  local s = f.readAll()
  f.close()
  return s
end

--- Move a checked update into place. Safe to repeat: what has been moved is no longer in /csn/new.
function B.apply()
  local s = textutils.unserialise(read("/csn/switch") or read("/csn/switch.new") or "")
  if type(s) ~= "table" or type(s.files) ~= "table" then return false end
  for _, f in ipairs(s.files) do
    local new = "/csn/new/" .. f
    if fs.exists(new) then
      if fs.exists("/" .. f) then fs.delete("/" .. f) end
      fs.makeDir(fs.getDir("/" .. f))
      fs.move(new, "/" .. f)
    end
  end
  for _, f in ipairs(s.remove or {}) do if fs.exists("/" .. f) then fs.delete("/" .. f) end end
  fs.delete("/csn/new")
  if fs.exists("/csn/switch.new") then fs.delete("/csn/switch.new") end
  if fs.exists("/csn/switch") then fs.delete("/csn/switch") end
  return true
end

--- Is this computer worth guarding?
function B.guarded(part)
  if part == "controller" then
    -- With both copies damaged nobody could log in ever again. Only somebody who already had the
    -- files can cause that, so then the shell is open, as before there was an owner.
    for _, f in ipairs({ "accounts", "accounts.new", "accounts.bak" }) do
      if type(textutils.unserialise(read("/csn/state/" .. f) or "")) == "table" then return true end
    end
    return false
  end
  return part ~= "pocket" and fs.exists("/csn/state/link")
end

--- Run fn. With closed() true it never notices Ctrl+T. Ends early when somebody opens the shell.
function B.run(fn, closed)
  local co = coroutine.create(fn)
  local ev, filter = { n = 0 }, nil
  while true do
    if _G.csnExit then return true end
    if ev[1] == "terminate" and closed() then -- not passed on
    elseif filter == nil or ev.n == 0 or ev[1] == filter or ev[1] == "terminate" then
      local ok, r = coroutine.resume(co, table.unpack(ev, 1, ev.n))
      if not ok then return false, r end
      if coroutine.status(co) == "dead" then return true end
      filter = r
    end
    ev = table.pack(os.pullEventRaw(filter))
  end
end

-- CSN stopped by itself. Wait a little; somebody who has the right may get into the shell.
local function stopped(part)
  term.setBackgroundColour(colours.black) term.setTextColour(colours.white)
  print("")
  print("CSN stopped. Restarting in 10 seconds.")
  print(part == "controller" and "S: open the shell (owner's password)" or "S: forget this computer's secret and open the shell")
  local timer = os.startTimer(10)
  while true do
    local e, a = os.pullEvent()
    if e == "timer" and a == timer then return false
    elseif e == "char" and a:lower() == "s" then
      if part ~= "controller" then
        -- Without the secret it is a computer like any other. It has to be enrolled again.
        fs.delete("/csn/state/link")
        if fs.exists("/csn/state/link.new") then fs.delete("/csn/state/link.new") end
        return true
      end
      local accounts = require("csn.accounts").new()
      if accounts.damaged then return true end
      write("Owner's name: ")
      local name = _G.read()
      write("Password, or recovery code: ")
      local pw = _G.read("*")
      local u = accounts:get(name)
      if u and u.role == "owner" and (accounts:check(name, pw) == u or accounts:isRecovery(pw)) then return true end
      print("Wrong.")
      sleep(15)
      return false
    end
  end
end

function B.main()
  _G.csnExit = nil
  package.path = "/?.lua;" .. package.path
  B.apply()
  local part = read("/csn/part")
  if not part or not part:match("^%l+$") then print("CSN is not installed completely") return end
  local function closed() return B.guarded(part) end
  while true do
    local ok, err = B.run(function() shell.run("/csn-" .. part .. ".lua") end, closed)
    if not ok then print(tostring(err)) end
    if _G.csnExit then break end
    if closed() then
      local open
      B.run(function() open = stopped(part) end, closed)
      if open then break end
    else
      print("CSN stopped. Restarting in 10 seconds (Ctrl+T to cancel)")
      sleep(10)
    end
  end
  _G.csnExit = nil
  term.setBackgroundColour(colours.black) term.setTextColour(colours.white)
  term.clear() term.setCursorPos(1, 1)
  print("The shell is open. Type 'reboot' when you are done: anyone here can reach every chest now.")
end

if ... == "start" then return B.main() end
return B
