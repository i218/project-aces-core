require 'VSC/Weapons/Selection'
require 'VSC/DetachedAdapter'
VSC.BombBodies={scripts={},records={}}
local B,S,M=VSC.BombBodies,VSC.Bombs,VSC.Math
function B.register(script)B.scripts[script]=true end
function B.canPresent(script)return B.scripts[script]==true end
function B.init(v)
 if not B.scripts[v:getScriptName()]then return end
 v:setCollidable(false);v:setPhysicsActive(false,false)
 B.records[v]=B.records[v]or {at=getTimestampMs()}
 local p=v:getPartById('VSCBomb');if p then p:setModelVisible('body',true);p:setModelVisible('retarder',false)end
end
function B.remove(v)
 B.records[v]=nil
 if v and not v:isRemovedFromWorld()and not isClient()then v:permanentlyRemove()end
end
function B.spawn(s,script)
 if isClient()or not B.scripts[script]then return end
 local square=getCell():getGridSquare(math.floor(s.position.x),math.floor(s.position.z),0)
 if not square then return end
 local v=addVehicleDebug(script,IsoDirections.N,0,square);if not v then return end
 if not v:getPartById('VSCBomb')then v:permanentlyRemove();return end
 B.init(v);B.records[v].owned=true;B.records[v].at=getTimestampMs()-100
 s.body=v;B.move(s);return v
end
function B.move(s)
 local v=s.body;local p=v and v:getPartById('VSCBomb');if not p then return end
 VSC.DetachedAdapter.apply(v,s)
 local retarded=s.config.retardSeconds and s.age>=s.config.retardSeconds or false
 p:setModelVisible('retarder',retarded)
 local r=B.records[v];local now=getTimestampMs()
 if r and now-r.at>=100 then
  r.at=now;r.sequence=(r.sequence or 0)+1
  p:getModData().VSCBomb={position=s.position,velocity=s.velocity,orientation=s.orientation,age=s.age,waiting=s.waiting==true,retarded=retarded,sequence=r.sequence}
  v:transmitPartModData(p)
 end
end
function B.updateVisible(s)
 local cell=getCell();local x,y=math.floor(s.position.x),math.floor(s.position.z)
 local visible=cell and cell:getChunkForGridSquare(x,y,0)
 if visible and s.serverVisual and VSCServerBombVisible then visible=VSCServerBombVisible(s.position.x,s.position.z)end
 if s.body and (not visible or s.body:isRemovedFromWorld())then B.remove(s.body);s.body=nil end
 if not visible then return end
 if not s.body then s.body=B.spawn(s,s.config.projectile)else B.move(s)end
end
function B.valid(s)
 return type(s)=='table'and M.validVector(s.position)and M.validVector(s.velocity)and M.length(s.velocity)<2000
  and math.abs(s.position.x)<10000000 and math.abs(s.position.z)<10000000 and math.abs(s.position.y)<1000000
  and M.finite(s.age)and s.age>=0 and s.age<=3600 and type(s.orientation)=='table'
  and M.finite(s.orientation.w)and M.finite(s.orientation.x)and M.finite(s.orientation.y)and M.finite(s.orientation.z)
end
function B.tick()
 local now=getTimestampMs()
 if isGamePaused and isGamePaused()then for _,r in pairs(B.records)do r.at=now end;return end
 for v,r in pairs(B.records)do
  if v:isRemovedFromWorld()then B.records[v]=nil
  elseif isClient()then
   local p=v:getPartById('VSCBomb');local s=p and p:getModData().VSCBomb
   if B.valid(s)then
    if r.packet~=s.sequence then r.packet=s.sequence;r.at=now end
    local elapsed=s.waiting and 0 or math.max(0,math.min(.15,(now-r.at)/1000))
    VSC.DetachedAdapter.apply(v,{position=M.add(s.position,M.scale(s.velocity,elapsed)),orientation=s.orientation})
    p:setModelVisible('retarder',s.retarded==true)
   end
  elseif not r.owned and now-r.at>2000 then B.remove(v)end
 end
end
S.spawn=B.spawn;S.moveBody=B.move;S.removeBody=B.remove;S.canPresent=B.canPresent
S.updateSoloBody=B.updateVisible;S.updateServerBody=B.updateVisible
Events.OnTick.Add(B.tick)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()
 B.records={};S.shots={};S.controllers=setmetatable({},{__mode='k'});S.at=nil;VSC.Weapons.selected=setmetatable({},{__mode='k'})
end)end
return B
