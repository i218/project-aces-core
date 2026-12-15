require 'VSC/Registry'
require 'VSC/AircraftIndex'
require 'VSC/CoreEvents'
VSC.AircraftVersioning={seen=setmetatable({},{__mode='k'}),next=0}
local V=VSC.AircraftVersioning
V.errors=setmetatable({},{__mode='k'})
function V.supported(version,policy)return type(version)=='number' and version>=policy.minimumSupported and version<=policy.current end
function V.access(v,part,player)return player and not player:getVehicle() and math.abs(v:getCurrentSpeedKmHour())<=.5 and v:isInArea(part:getArea(),player)or false end
local function occupied(v)
 for i=0,v:getMaxPassengers()-1 do if v:getCharacter(i)then return true end end
 return false
end
local function remember(v,p)
 if not isClient()then
  v:getModData().VSCAircraftVersion=p.current
  local seat=v:getPartById(p.statePart or 'SeatFrontLeft')
  if seat then seat:getModData().VSCAircraftVersion=p.current;v:transmitPartModData(seat)end
  if v.transmitModData then v:transmitModData()end
 end
 V.seen[v]=p.current
end
function V.ensure(v,d)
 local policy=d and d.scriptVersion
 if not policy then return true end
 local md=v:getModData();local saved=tonumber(md.VSCAircraftVersion)
 local state=v:getPartById(policy.statePart or 'SeatFrontLeft')
 if not saved and state then saved=tonumber(state:getModData().VSCAircraftVersion)end
 if V.seen[v]==policy.current or saved==policy.current then V.seen[v]=policy.current;return true end
 if saved and saved>policy.current then return false,'newer aircraft schema' end
 if not v:getSquare()then return false,'aircraft not loaded' end
 local source=getScriptManager():getVehicle(d.script)
 if not source then return false,'canonical script unavailable' end
 if v:getMaxPassengers()~=source:getPassengerCount() and occupied(v)then return false,'seat topology change waits for occupants to exit' end
 local original={};local retired={};local unique={};local ids={}
 local function keep(item)
  if item and not unique[item]then
   local id=item:getID();assert(not ids[id]or ids[id]==item,'duplicate item identity before schema refresh');ids[id]=item
   unique[item]=true;original[#original+1]=item
  end
 end
 for i=0,v:getPartCount()-1 do local part=v:getPartByIndex(i);local target=source:getPartById(part:getId());local container=part:getItemContainer()
  keep(part:getInventoryItem())
  if not target then retired[part:getId()]={condition=part:getCondition(),data=part:getModData(),amount=part:getContainerContentAmount()}end
  if container then local items=container:getItems();for j=0,items:size()-1 do keep(items:get(j))end end
 end
 if not policy.recoveryPart or not source:getPartById(policy.recoveryPart)then return false,'recovery hold unavailable' end
 local contact=VSC.ContactAdapter;local record=contact and contact.records[v]
 if record and VSC.PrivateContactScript then VSC.PrivateContactScript.release(record);contact.records[v]=nil end
 -- Native setScript reuses matching parts and does not rebuild Bullet, unlike scriptReloaded.
 v:setScript(d.script)
 if not isClient()then
  local retained={}
  for i=0,v:getPartCount()-1 do local part=v:getPartByIndex(i);local item=part:getInventoryItem();if item then retained[item]=true end
   local c=part:getItemContainer();if c then local items=c:getItems();for j=0,items:size()-1 do retained[items:get(j)]=true end end
  end
  local hold=v:getPartById(policy.recoveryPart):getItemContainer();assert(hold,'missing schema recovery container')
  for _,item in ipairs(original)do if not retained[item]then
   local origin=item:getContainer();if origin then origin:Remove(item)end
   local added=hold:AddItem(item)
   if added~=item then
    -- Native AddItem can reject an otherwise owned item. Preserve its exact identity
    -- in the recovery container rather than dropping a detached part's contents.
    local items=hold:getItems();local present=false;for i=0,items:size()-1 do if items:get(i)==item then present=true end end
    if not present then items:add(item)end;item:setContainer(hold)
   end
   if isServer()then sendAddItemToContainer(hold,item)end
  end end
 end
 if not isClient()then md.VSCRetiredPartData=md.VSCRetiredPartData or {};for id,data in pairs(retired)do md.VSCRetiredPartData[id]=data end end
 if d.restoreVisuals and not isServer()then d.restoreVisuals(v)end
 if VSC.MotionAdapter then VSC.MotionAdapter.records[v:getId()]=nil;VSC.MotionAdapter.failed[v:getId()]=nil end
 if contact then contact.failed[v]=nil;contact.nextScan=0 end
 if not isClient()then v:updateTotalMass()end
 if not isClient()then md.VSCAircraftPreviousVersion=saved or 0;md.VSCAircraftRefreshReason=V.supported(saved,policy)and'revision'or'unsupported' end
 remember(v,policy);return true
end
function V.tick()
 local now=getTimestampMs();if now<V.next and V.next-now<1000 then return end;V.next=now+500
 for _,v in ipairs(VSC.AircraftScan.list())do
  local d=VSC.Registry.get(v)
  if d and d.scriptVersion and V.seen[v]~=d.scriptVersion.current then
   local ok,err=pcall(V.ensure,v,d)
   if not ok and V.errors[v]~=tostring(err)then V.errors[v]=tostring(err);print('[VSC] aircraft schema refresh failed; version unchanged: '..tostring(err))elseif ok and err then V.errors[v]=nil end
  end
 end
end
function V.reset()V.seen=setmetatable({},{__mode='k'});V.errors=setmetatable({},{__mode='k'});V.next=0 end
VSC.CoreEvents.add('OnTick','VSC/AircraftVersioning',V.tick)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(V.reset)end
if Events.OnDisconnect then Events.OnDisconnect.Add(V.reset)end
return V
