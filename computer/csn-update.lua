-- Update CSN on this computer. Settings and jobs are kept. "csn-update <tag>" picks a version.
local f = fs.open("/csn/part", "r")
if not f then error("CSN is not installed here", 0) end
local part = f.readAll()
f.close()
local ref = ... or "main"
if not ref:match("^[%w._-]+$") then error("That is not a version name", 0) end
local res, err = http.get("https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/" .. ref .. "/computer/install.lua")
if not res then error("Could not reach GitHub: " .. tostring(err), 0) end
local text = res.readAll()
res.close()
assert(load(text, "@install", "t", _ENV))(part, ref)
