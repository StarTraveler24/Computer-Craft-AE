-- wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/v0.7.3-alpha/computer/install.lua <part>
-- part: controller, terminal, pocket, turtle, machine, backup or diagnostic. Without one, only the recipe lookup is installed.
-- This first download is trusted because it comes from GitHub over HTTPS. It brings the public key of
-- CSN with it; from then on only what is signed with that key gets in. No secret is in here.
local part, ref = ...
part, ref = part or "recipes", ref or "main"
if not ref:match("^[%w._-]+$") then error("That is not a version name", 0) end
local BASE = "https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/" .. ref .. "/computer/"
local loaded = {}
local env = setmetatable({}, { __index = _ENV })
function env.require(name)
  if not loaded[name] then
    local res, err = http.get(BASE .. name:gsub("%.", "/") .. ".lua")
    if not res then error("Could not download " .. name .. ": " .. tostring(err), 0) end
    local text = res.readAll()
    res.close()
    loaded[name] = assert(load(text, "@" .. name, "t", env))(name)
  end
  return loaded[name]
end
local update = env.require("csn.update")
print("Key of CSN: " .. update.KEY:sub(1, 16) .. "... (compare it with docs/SECURITY.md)")
local ok, version = update.install(part, ref:match("^v(.+)"), true, print)
if not ok then error(version, 0) end
if part == "recipes" then print("CSN recipes installed. Try: csn find shaft")
elseif part == "diagnostic" then print("Installed. Now run: csn-diag")
elseif part == "controller" then print("CSN " .. version .. " is installed. Type 'reboot', then register the owner on this screen.")
else print("CSN " .. version .. " is installed. Type 'reboot', then enroll it: Security, Devices at the controller.") end
