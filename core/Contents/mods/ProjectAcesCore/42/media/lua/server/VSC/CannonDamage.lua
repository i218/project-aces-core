require "BuildingObjects/ISDestroyCursor"
require "VSC/Weapons/Cannon"
VSC.CannonDamage={}
local D=VSC.CannonDamage
-- The real vanilla eligibility routine retains basement/void, door-frame,
-- vegetation, stairs and protected-sprite restrictions. Aircraft fire replaces
-- only the ground player's visibility test; ballistics already proved contact.
local cursor=setmetatable({player=0,dismantle=false,couldSeeOpposite=function(self,o)
 local p=o:getProperties()
 if not p then return false end
 if instanceof(o,'IsoThumpable')and (not p:has(IsoFlagType.solidfloor)or o:getZ()>0)then return true end
 return p:has(IsoFlagType.cutN)or p:has(IsoFlagType.cutW)or p:has(IsoFlagType.collideN)or p:has(IsoFlagType.collideW)
end},{__index=ISDestroyCursor})
function D.allowed(object,player,face)
 if not object or not object:getSquare() or (face~='N' and face~='W' and not (face==nil and instanceof(object,'IsoThumpable')))then return false end
 local options=getServerOptions();local square=object:getSquare()
 if isServer() and not options:getBoolean('AllowDestructionBySledgehammer')then return false end
 local safe=SafeHouse.isSafeHouse(square,nil,false)
 if safe and not safe:playerAllowed(player)then return false end
 if isServer() and options:getBoolean('SledgehammerOnlyInSafehouse')and not safe then return false end
 return cursor:canDestroy(object)==true
end
local function remove(o)
 local square=o and o:getSquare();if square then square:transmitRemoveItemFromSquare(o)end
end
function D.destroy(object,face)
 if not face then object:dumpContentsInSquare();remove(object);return end
 local square=object:getSquare();local props=object:getProperties()
 -- Remove only attachments and windows belonging to the struck wall face.
 for i=square:getObjects():size()-1,0,-1 do
  local o=square:getObjects():get(i)
  local attached=o:hasProperty(face=='N' and IsoFlagType.attachedN or IsoFlagType.attachedW)
  if o~=object and (attached or instanceof(o,'IsoWindow') and o:getNorth()==(face=='N'))then remove(o)end
 end
 local opposite=square:getAdjacentSquare(face=='N' and IsoDirections.N or IsoDirections.W)
 if opposite then for i=opposite:getObjects():size()-1,0,-1 do
  local o=opposite:getObjects():get(i)
  if o:hasProperty(face=='N' and IsoFlagType.attachedS or IsoFlagType.attachedE)then remove(o)end
 end end
 if instanceof(object,'IsoDoor') or instanceof(object,'IsoWindow') or instanceof(object,'IsoThumpable') and object:isDoor() then
  remove(object:getBarricadeOnSameSquare());remove(object:getBarricadeOnOppositeSquare())
 end
 local remaining=props:has('CornerNorthWall') and props:get(face=='N' and 'CornerWestWall' or 'CornerNorthWall')
 local index=object:getObjectIndex();local data=object:getModData()
 object:dumpContentsInSquare();remove(object)
 if remaining then
  local replacement=IsoObject.getNew(square,remaining,remaining,false)
  local hits=data.VSCCannonHits or {};hits[face]=nil
  replacement:getModData().VSCCannonHits=hits
  local kept={};for _,p in ipairs(data.VSCCannonMarks or {})do if p.face~=face then kept[#kept+1]=p end end
  replacement:getModData().VSCCannonMarks=kept
  square:transmitAddObjectToSquare(replacement,index)
 end
end
function D.hit(shot,hit)
 local o=hit.object
 if hit.face=='zombie'then
  if not o:isDead()and not o:isOnDeathDone()then o:setAttackedBy(shot.owner);o:Kill(shot.owner);o:die()end
  return
 end
 if hit.face=='tree' then
  local square=o and o:getSquare();if not square or not instanceof(o,'IsoTree') then return end
  local safe=SafeHouse.isSafeHouse(square,nil,false)
  if safe and not safe:playerAllowed(shot.owner)then return end
  local data=o:getModData();data.VSCCannonTreeHits=(data.VSCCannonTreeHits or 0)+1
  if data.VSCCannonTreeHits>=2 then o:Damage((math.max(0,o:getHealth())+1)*20)
  else o:transmitModData() end
  return
 end
 if not D.allowed(o,shot.owner,hit.face)then return end
 local data=o:getModData();data.VSCCannonHits=data.VSCCannonHits or {}
 local n=(data.VSCCannonHits[hit.face] or 0)+1;data.VSCCannonHits[hit.face]=n
 if n>=5 then D.destroy(o,hit.face);return end
 local p=hit.position;data.VSCCannonMarks=data.VSCCannonMarks or {}
 local marks=data.VSCCannonMarks
 -- At most four permanent marks per surviving face. Bounded save/network size.
 marks[#marks+1]={x=p.x,y=p.y,z=p.z,face=hit.face}
 while #marks>8 do table.remove(marks,1)end
 o:transmitModData()
 if isServer() then local square=o:getSquare();sendServerCommand('VSCCannon','marks',{
  x=square:getX(),y=square:getY(),z=square:getZ(),index=o:getObjectIndex(),sprite=o:getSprite():getName(),marks=marks})end
 if VSC.CannonMarks then VSC.CannonMarks.remember(o)end
end
return D
