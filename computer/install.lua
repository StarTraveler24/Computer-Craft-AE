-- wget run https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/install.lua
local BASE = "https://raw.githubusercontent.com/StarTraveler24/Computer-Craft-AE/main/computer/"
local files = { "csn.lua", "csn/recipes.lua" }
local got = {}
-- Download everything first so a failed update leaves the old version working.
for _, name in ipairs(files) do
  local res, err = http.get(BASE .. name)
  if not res then error("Could not download " .. name .. ": " .. tostring(err), 0) end
  got[name] = res.readAll()
  res.close()
end
for _, name in ipairs(files) do
  fs.makeDir(fs.getDir("/" .. name))
  local f = assert(fs.open("/" .. name, "w"))
  f.write(got[name])
  f.close()
end
print("CSN installed. Try: csn find shaft")
