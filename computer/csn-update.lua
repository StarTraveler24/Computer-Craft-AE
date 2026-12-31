-- Update CSN on this computer. Accounts, devices, settings and jobs are kept.
--   csn-update            the newest release        csn-update back     the version before
--   csn-update <version>  exactly that one          csn-update check    only look
-- Nothing is installed that is not signed (see csn/update.lua).
package.path = "/?.lua;" .. package.path
local M = require("csn.update")
local what, older = ...
if what == "back" then
  local ok, err = M.back()
  if not ok then error(err, 0) end
  print("The earlier version is back. Type 'reboot'.")
elseif what == "check" then
  local m, err = M.newest()
  if not m then error(err, 0) end
  local have = M.installed()
  print("Installed: " .. (have and have.version or "?") .. "\nNewest signed release: " .. m.version)
else
  local ok, v = M.install(nil, what and what:gsub("^v", "") or nil, older == "older", print)
  if not ok then error(v, 0) end
  print("CSN " .. v .. " is installed. Type 'reboot'.")
end
