-- wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua [part]
-- part: controller, turtle or machine. Without one, only the recipe lookup is installed.
local BASE = "https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/"
local PARTS = {
  recipes = { "csn.lua", "csn/recipes.lua" },
  controller = { "csn.lua", "csn-controller.lua", "csn/recipes.lua", "csn/util.lua", "csn/net.lua",
    "csn/store.lua", "csn/plan.lua", "csn/jobs.lua", "csn/ui.lua" },
  turtle = { "csn-turtle.lua", "csn/util.lua", "csn/net.lua" },
  machine = { "csn-machine.lua", "csn/util.lua", "csn/net.lua" },
}
local part = ... or "recipes"
if not PARTS[part] then error("Choose one of: controller, turtle, machine", 0) end
local got = {}
-- Download everything first so a failed update leaves the old version working.
for _, name in ipairs(PARTS[part]) do
  local res, err = http.get(BASE .. name)
  if not res then error("Could not download " .. name .. ": " .. tostring(err), 0) end
  got[name] = res.readAll()
  res.close()
end
if part ~= "recipes" then
  got["startup/csn.lua"] = ([[
-- Starts CSN when this computer loads. Hold Ctrl+T to stop it.
while true do
  local ok = shell.run("/csn-%s.lua")
  print("CSN stopped. Restarting in 10 seconds (Ctrl+T to cancel)")
  sleep(10)
end
]]):format(part)
end
for name, text in pairs(got) do
  fs.makeDir(fs.getDir("/" .. name))
  local f = assert(fs.open("/" .. name, "w"))
  f.write(text)
  f.close()
end
if part == "recipes" then print("CSN recipes installed. Try: csn find shaft")
elseif part == "machine" then print("Installed. Now run: csn-machine setup")
else print("Installed. Type 'reboot' to start.") end
