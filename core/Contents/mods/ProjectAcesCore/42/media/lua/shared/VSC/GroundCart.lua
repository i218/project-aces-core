VSC = VSC or {}
require "VSC/Registry"
-- Native trailer and native item containers own movement, persistence and item
-- replication. This module only filters the two cradles and presents their cargo.
VSC.GroundCart={records=setmetatable({},{__mode='k'}),nextUpdate=0}
local C=VSC.GroundCart
C.script='Base.TrailerVSCAmmo'
VSC.Registry.registerTransport(C.script)
C.loads={}
local loads=C.loads
function C.register(kind,model)
    assert(type(kind)=="string" and type(model)=="string")
    loads[kind]=model;C.dirty()
end
function C.ours(v)return v and v:getScriptName()==C.script end
function C.accept(container,item)
    if not item or not loads[item:getFullType()] then return false end
    local items=container:getItems()
    return items:size()==0 or (items:size()==1 and items:get(0)==item)
end
function C.access(v,p,player)
    return C.ours(v) and player and not player:getVehicle()
        and math.abs(v:getCurrentSpeedKmHour())<=.5
        and math.abs(player:getZ()-v:getZ())<1.1 and v:isInArea(p:getArea(),player) or false
end
function C.refresh(v,force)
    if not C.ours(v) then return end
    local state=C.records[v]
    if not state then state={};C.records[v]=state end
    local changed=false
    for _,id in ipairs({'AmmoCartA','AmmoCartB'}) do
        local part=v:getPartById(id);local container=part and part:getItemContainer()
        if container then
            container:setAcceptItemFunction('VSC.GroundCart.accept')
            local items=container:getItems();local item=items:size()>0 and items:get(0)
            local kind=item and item:getFullType()
            local signature=kind and kind..':'..tostring(item:getID()) or 'empty'
            if force or state[id]~=signature then
                part:setAllModelsVisible(false)
                if loads[kind] then part:setModelVisible(loads[kind],true) end
                state[id]=signature;changed=true
            end
        end
    end
    if changed and not isClient() then v:updateTotalMass() end
end
function C.init(v)
    if not C.ours(v) then return end
    C.refresh(v,C.records[v]==nil)
end
function C.tick()
    local now=getTimestampMs()
    if now<C.nextUpdate and now>=C.nextUpdate-1000 then return end
    C.nextUpdate=now+1000
    for v in pairs(C.records) do
        if v:getSquare() then C.refresh(v,false) else C.records[v]=nil end
    end
end
-- Mechanical handling moves the actual item between world and cradle, never a backpack.
function C.handling(player,v,id,world,expected,unload)
 if id~='AmmoCartA' and id~='AmmoCartB' then return false end
 local part=v and v:getPartById(id);local container=part and part:getItemContainer()
 if not container or not C.access(v,part,player) or player:isDead() then return false end
 local square=player:getCurrentSquare();if not square then return false end
 if unload then
  local items=container:getItems();local item=items:size()==1 and items:get(0)
  return item and item:getID()==expected and loads[item:getFullType()]~=nil
   and square:TreatAsSolidFloor() and not square:isSolid() and not square:isSolidTrans() or false
 end
 if not world or not instanceof(world,'IsoWorldInventoryObject') or world:getWorldObjectIndex()<0 then return false end
 local source=world:getSquare();local item=world:getItem()
 if not source or not item or item:getID()~=expected or item:getWorldItem()~=world then return false end
 if source:getZ()~=square:getZ() or source~=square and (not square:isAdjacentTo(source) or square:isBlockedTo(source)) then return false end
 return C.accept(container,item) and container:getItems():size()==0
end
function C.handle(player,v,id,world,expected,unload)
 if isClient() or not C.handling(player,v,id,world,expected,unload) then return false end
 local container=v:getPartById(id):getItemContainer()
 if unload then
  local item=container:getItems():get(0)
  local placed=player:getCurrentSquare():AddWorldInventoryItem(item,.5,.5,0)
  if not placed then return false end
  container:Remove(item);sendRemoveItemFromContainer(container,item)
 else
  local item=world:getItem();local source=world:getSquare()
  source:transmitRemoveItemFromSquare(world);item:setWorldItem(nil)
  local ok,added=pcall(function()return container:AddItem(item)end)
  if not ok or not added then
   if container:contains(item) then container:Remove(item)end
   source:AddWorldInventoryItem(item,.5,.5,0);return false
  end
  sendAddItemToContainer(container,item)
 end
 C.refresh(v,true);triggerEvent('OnContainerUpdate');return true
end
function C.dirty()C.nextUpdate=0 end
function C.clear()C.records=setmetatable({},{__mode='k'});C.nextUpdate=0 end
Events.OnTick.Add(C.tick)
Events.OnContainerUpdate.Add(C.dirty)
Events.OnDisconnect.Add(C.clear)
Events.OnMainMenuEnter.Add(C.clear)
return C
