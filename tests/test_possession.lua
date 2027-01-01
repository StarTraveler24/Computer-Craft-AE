-- Standalone security unit tests (Lua 5.4 or CC Lua with the source tree available).
-- No actual player inventory is touched. AP method shapes follow release/1.21.1.
package.path = "computer/?.lua;" .. package.path
local P = require("csn.possession")
package.loaded["csn.crypt"] = {} -- password policy only, not the separate cryptographic tests
local A = require("csn.accounts")
local checks=0
local function check(v,why) assert(v,why) checks=checks+1 end
check(A.goodPassword("StarTraveler24","W9a!"),"4 accepted")
check(not A.goodPassword("StarTraveler24","abc"),"3 denied")
check(not A.goodPassword("StarTraveler24","1234"),"obvious PIN denied")
check(not A.goodPassword("StarTraveler24","aaaa"),"repeated characters denied")
check(not A.goodPassword("StarTraveler24",string.rep("a",65)),"max length retained")
local b={user="StarTraveler24",manager="inventory_manager_0",detector="player_detector_0",computer=17,uuid="uuid",buffer="minecraft:chest_7",direction="up"}
local pocket={name="computercraft:pocket_computer_advanced",slot=1,count=1,components={["computercraft:computer_id"]=17}}
local inventory,health,owner,uuid={pocket},20,b.user,"uuid"
local connected,red,merged,extra=true,false,false,false
local contents,added={},0
local ap={}
function ap.isPresentRemote(n) return connected and (n==b.manager or n==b.detector) end
function ap.getNameLocal() return red and "computer_0" or nil end
function ap.getNamesRemote() return extra and {b.manager,b.detector,"computer_20"} or {b.manager,b.detector} end
function ap.getTypeRemote(n) return n==b.manager and "inventory_manager" or n==b.detector and "player_detector" or "computer" end
function ap.callRemote(_,method,...)
  local dir,f=...
  if method=="getOwner" then return owner end
  if method=="getPlayer" then return {name=owner,uuid=uuid,health=health} end
  if method=="getItems" then return inventory end
  if method=="getItemsChest" then
    local out={}
    for i,s in pairs(contents) do out[#out+1]={slot=i-1,count=s.count,name=s.name,fingerprint="exact"} end
    return out
  end
  if method=="addItemToPlayer" then
    assert(dir=="up" and f.fromSlot==0 and f.toSlot>=9 and f.toSlot<=35 and f.name=="minecraft:stone" and f.fingerprint=="exact")
    added=added+f.count
    contents[f.fromSlot+1]=nil
    return f.count
  end
  error("UNEXPECTED OR UNSAFE METHOD: "..method)
end
local main={isPresentRemote=function(n) return n==b.buffer or merged and ap.isPresentRemote(n) end}
local links={devices={},drop=function() end,save=function() return true end,tune=function() end,send=function() end}
local inv={role="station",online=true,items=true,size=27,type="minecraft:chest"}
local st={users={[b.user:lower()]=true}}
local core={nets={list={{use="off",modem=ap},{use="main",modem=main}},main={modem=main}},links=links,
  store={cfg={stations={[b.buffer]=st},vault={}},invs={[b.buffer]=inv},call=function(_,n,method) assert(n==b.buffer and method=="list") return contents end},
  audit={add=function() end},guard={held=function() return false end,may=function() return true end}}
local function reset()
  links.devices.p={kind="pocket",possession=b,name="p"}
  inventory,health,owner,uuid={pocket},20,b.user,"uuid"
  connected,red,merged,extra=true,false,false,false
  contents,added={},0
  core.store.cfg.stopped=false
end
reset();check(P.check(core,"p",b.user)==b,"correct physical item")
check(not P.check(core,"p","Different"),"another account")
check(not links.devices.p.locked,"wrong username alone must not lock owner")
inventory={};check(not P.check(core,"p",b.user) and links.devices.p.locked and links.devices.p.possessionLost,"missing pocket locks")
inventory={pocket};check(not P.check(core,"p",b.user),"respawn or recovery cannot unlock")
reset();health=0;check(not P.check(core,"p") and links.devices.p.locked,"death locks")
reset();health=nil;check(not P.check(core,"p"),"missing health fails closed")
reset();uuid=nil;check(not P.check(core,"p"),"missing UUID fails closed")
reset();owner="Other";check(not P.check(core,"p"),"changed card locks")
reset();uuid="replacement";check(not P.check(core,"p"),"changed UUID")
reset();connected=false;check(not P.check(core,"p"),"unavailable fails closed")
reset();red=true;check(not P.check(core,"p"),"controller exposed on AP wire")
reset();merged=true;check(not P.check(core,"p"),"joined cables")
reset();extra=true;check(not P.check(core,"p"),"unknown device on AP wire")
reset();inventory={{name=pocket.name,slot=1,count=1,components={["computercraft:computer_id"]=18}}}; check(not P.check(core,"p"),"wrong ID")
reset();inventory={{name=pocket.name,slot=1,count=1}};check(not P.check(core,"p"),"no components")
reset();inventory={pocket,pocket};check(not P.check(core,"p"),"duplicate ID")
reset();links.devices.p.possession=nil;check(not P.check(core,"p") and not links.devices.p.locked,"unbound cannot act, can still bind")
reset();check(P.buffer(core,b)==inv,"exclusive buffer")
st.users.other=true;check(not P.buffer(core,b),"shared buffer refused");st.users.other=nil
check(not P.marker(core,b,ap),"empty chest cannot be verified")
contents[1]={name="minecraft:stone",count=1}
check(P.marker(core,b,ap),"one physical marker")
contents[1]={name="minecraft:stone",count=5}
check(not P.marker(core,b,ap),"multiple marker items refused")
check(P.receive(core,"p",b.user,"minecraft:stone",5,{})==5 and added==5 and not next(contents),"exact receive")
reset();contents[1]={name="minecraft:stone",count=6};check(not P.receive(core,"p",b.user,"minecraft:stone",5,{}) and added==0,"excess refused")
reset();contents[1]={name="minecraft:stone",count=5,nbt="custom"};check(not P.receive(core,"p",b.user,"minecraft:stone",5,{}) and added==0,"custom items refused")
reset();contents[1]={name="minecraft:stone",count=5};core.store.cfg.stopped=true
check(not P.receive(core,"p",b.user,"minecraft:stone",5,{}) and added==0,"stop respected")
reset();contents[1]={name="minecraft:stone",count=5}; for i=9,35 do inventory[#inventory+1]={name="minecraft:dirt",count=64,slot=i} end
check(P.receive(core,"p",b.user,"minecraft:stone",5,{})==0 and added==0 and contents[1].count==5,"full pack leaves items in buffer")
print("PASS "..checks.." password and possession assertions")
