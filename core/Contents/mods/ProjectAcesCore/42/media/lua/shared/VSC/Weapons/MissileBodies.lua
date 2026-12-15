require 'VSC/Weapons/Missiles'
require 'VSC/DetachedAdapter'
VSC.MissileBodies={scripts={},records={}}
local B,S,A,M=VSC.MissileBodies,VSC.Missiles,VSC.DetachedAdapter,VSC.Math
function B.register(script)B.scripts[script]=true end
function B.init(v)
 if not B.scripts[v:getScriptName()]then return end
 v:setCollidable(false);v:setPhysicsActive(false,false);B.records[v]={at=getTimestampMs()}
 local part=v:getPartById('VSCMissile')
 if part then part:setModelVisible('body',true);part:setModelVisible('motor',false)end
end
function B.remove(v)
 B.records[v]=nil
 if v and not v:isRemovedFromWorld()and not isClient()then v:permanentlyRemove()end
end
function B.valid(s)
 return type(s)=='table'and M.validVector(s.position)and M.validVector(s.velocity)and M.length(s.velocity)<2000
  and math.abs(s.position.x)<10000000 and math.abs(s.position.z)<10000000 and math.abs(s.position.y)<1000000
  and M.finite(s.age)and s.age>=0 and s.age<60 and type(s.orientation)=='table'
  and M.finite(s.orientation.w)and M.finite(s.orientation.x)and M.finite(s.orientation.y)and M.finite(s.orientation.z)
end
function B.spawn(shot,script)
 if isClient()or not B.scripts[script]then return end
 local square=getCell():getGridSquare(math.floor(shot.position.x),math.floor(shot.position.z),0)
 if not square then return end
 local v=addVehicleDebug(script,IsoDirections.N,0,square)
 if not v then return end
 if not v:getPartById('VSCMissile')then v:permanentlyRemove();return end
 B.init(v);B.records[v].owned=true;B.records[v].at=getTimestampMs()-100
 shot.body=v;B.move(shot);return v
end
function B.move(shot)
 local v=shot.body;local part=v and v:getPartById('VSCMissile');if not part then return end
 A.apply(v,shot);local now=getTimestampMs();local record=B.records[v]
 if record then record.visual=shot end
 part:setModelVisible('motor',shot.age>shot.config.dropSeconds and shot.age<shot.config.burnSeconds)
 if record and now-record.at>=100 then
  record.at=now
  part:getModData().VSCMissile={position=shot.position,velocity=shot.velocity,orientation=shot.orientation,age=shot.age,burning=shot.age>shot.config.dropSeconds and shot.age<shot.config.burnSeconds,
   guidance=shot.config.guidance,active=shot.active==true,illuminationLost=shot.illuminationLost==true,sourceId=shot.sourceId}
  v:transmitPartModData(part)
 end
end
function B.tick()
 local now=getTimestampMs()
 if isGamePaused and isGamePaused()then for _,r in pairs(B.records)do r.at=now end;return end
 for v,record in pairs(B.records)do
  if v:isRemovedFromWorld()then B.records[v]=nil
  elseif isClient()then
   local p=v:getPartById('VSCMissile');local s=p and p:getModData().VSCMissile
   if B.valid(s)then
    if record.packet~=s.age then record.packet=s.age;record.at=now end
    local elapsed=math.max(0,math.min(.15,(now-record.at)/1000))
    record.visual={position=M.add(s.position,M.scale(s.velocity,elapsed)),orientation=s.orientation,age=s.age+elapsed,
     guidance=s.guidance,active=s.active==true,illuminationLost=s.illuminationLost==true,sourceId=s.sourceId}
    A.apply(v,record.visual);p:setModelVisible('motor',s.burning==true)
   end
  elseif not record.owned and now-record.at>2000 then B.remove(v)end -- saved orphans expire; live weapons retain their simulation clock
 end
end
S.spawn=B.spawn;S.moveBody=B.move;S.removeBody=B.remove
Events.OnTick.Add(B.tick)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()B.records={};S.controllers=setmetatable({},{__mode='k'});S.shots={};S.at=nil end)end
return B
