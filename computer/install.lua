-- wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua <part> [version]
-- part: controller, terminal, pocket, turtle, machine or diagnostic. Without one, only the recipe lookup is installed.
local part, ref = ...
part, ref = part or "recipes", ref or "main"
if not ref:match("^[%w._-]+$") then error("That is not a version name", 0) end
local BASE = "https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/" .. ref .. "/computer/"
local PARTS = {
  recipes = { "csn.lua", "csn/recipes.lua" },
  controller = { "csn.lua", "csn-controller.lua", "csn/recipes.lua", "csn/util.lua", "csn/net.lua",
    "csn/store.lua", "csn/plan.lua", "csn/jobs.lua", "csn/bench.lua", "csn/kinds.lua", "csn/ui.lua", "csn/wizard.lua", "csn/terminals.lua", "csn/stats.lua", "csn/crypt.lua", "csn/radio.lua", "csn/power.lua", "csn/discover.lua" },
  pocket = { "csn-pocket.lua", "csn/util.lua", "csn/ui.lua", "csn/wizard.lua", "csn/kinds.lua", "csn/recipes.lua", "csn/stats.lua", "csn/crypt.lua" },
  terminal = { "csn-terminal.lua", "csn/util.lua", "csn/net.lua", "csn/ui.lua", "csn/wizard.lua", "csn/kinds.lua", "csn/recipes.lua", "csn/stats.lua", "csn/crypt.lua" },
  turtle = { "csn-turtle.lua", "csn/util.lua", "csn/net.lua" },
  machine = { "csn-machine.lua", "csn/util.lua", "csn/net.lua", "csn/ui.lua", "csn/wizard.lua", "csn/kinds.lua", "csn/recipes.lua", "csn/stats.lua", "csn/crypt.lua" },
  diagnostic = { "csn-diag.lua" },
}
if not PARTS[part] then error("Choose one of: controller, terminal, pocket, turtle, machine, diagnostic", 0) end
table.insert(PARTS[part], "csn-update.lua")
local got = {}
-- Download everything first so a failed update leaves the old version working.
for _, name in ipairs(PARTS[part]) do
  local res, err = http.get(BASE .. name)
  if not res then error("Could not download " .. name .. ": " .. tostring(err), 0) end
  got[name] = res.readAll()
  res.close()
end
local role = part ~= "recipes" and part ~= "diagnostic"
-- Adding a tool to a computer that already has a job must not change what it updates to.
if role or not fs.exists("/csn/part") then got["csn/part"] = part end
if role then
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
elseif part == "diagnostic" then print("Installed. Now run: csn-diag")
elseif part == "machine" then print("Installed. Type 'reboot'. Set it up on its screen, or at the controller: Machines, Edit.")
else print("Installed. Type 'reboot' to start.") end
