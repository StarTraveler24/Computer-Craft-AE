-- Machines nobody has set up yet: what is on the cable and what it can only be.
-- Looks, never moves anything. What cannot be known (what hangs above a basin) is asked.
local U = require("csn.util")
local K = require("csn.kinds")
local D = {}

--- host: { blocks(), call(...) } as for the set-up screen; stock(key) -> how much is stored.
--- Returns { { block =, sure = settings }, { block =, ask = { { text, settings } } }, { block =, kind = } }, others.
function D.find(host, stock)
  local out, others = {}, {}
  local blocks, free = host.blocks(), {}
  for _, b in ipairs(blocks) do if not b.used and b.types[1] then free[#free + 1] = b end end
  local function like(pattern) local l = {} for _, b in ipairs(free) do if b.types[1]:find(pattern) then l[#l + 1] = b.name end end return l end
  for _, b in ipairs(free) do
    local type, fits, item = b.types[1], {}, { block = b.name }
    for _, k in ipairs(K.list) do
      local d = k.direct
      if d and type:find(d.block) then
        if k.mode then item.kind = k
        elseif d.below then
          local under = like(d.below[1])
          if #under == 1 then fits[#fits + 1] = { k.name .. ", products on " .. under[1], K.settings(k, b.name, under[1]), sure = true }
          else item.kind = k end
        else fits[#fits + 1] = { k.name, K.settings(k, b.name), sure = not d.block:find("^basin") and not d.block:find("^depot"), size = d.size } end
      end
      if k.bench and type:find("deployer$") then item.kind = k end
      if k.supply and not k.boiler then
        for pattern, burns in pairs(k.supply) do
          if type:find(pattern) then
            local best = burns[1]
            for _, f in ipairs(burns) do if stock("~" .. f) > stock("~" .. best) then best = f end end
            fits[#fits + 1] = { "Keep filled with " .. U.pretty(best), { m = {}, supply = true, input = b.name, feed = "~" .. best }, sure = true }
          end
        end
      end
    end
    local good = {}
    for _, f in ipairs(fits) do
      -- The same check as on the set-up screen: another layout is another machine.
      if not f.size or tonumber((host.call(b.name, "size"))) == f.size then good[#good + 1] = f end
    end
    if #good == 1 and good[1].sure then item.sure, item.text = good[1][2], good[1][1] out[#out + 1] = item
    elseif #good > 0 then item.ask = good out[#out + 1] = item
    elseif item.kind then out[#out + 1] = item
    elseif K.GAUGES[type] or type == "redstone_relay" or type == "speaker" then others[#others + 1] = b.name end
  end
  return out, others
end

return D
