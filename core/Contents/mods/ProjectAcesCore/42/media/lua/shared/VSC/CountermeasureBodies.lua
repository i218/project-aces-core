require "VSC/ModelVisibility"
require "VSC/CountermeasureFlight"
require "VSC/DetachedAdapter"
require "VSC/CountermeasureFire"
VSC.CountermeasureBodies={records={},limit=96,serial=0}
local B,F,A,M=VSC.CountermeasureBodies,VSC.CountermeasureFlight,VSC.DetachedAdapter,VSC.Math
function B.init(v)
 if v:getScriptName()~='Base.VSCIRDecoy' then return end
 v:setCollidable(false);v:setPhysicsActive(false,false)
 B.records[v]={at=getTimestampMs(),packet=-1}
 local part=v:getPartById('VSCFlare');if part then VSC.ModelVisibility.all(part,false) end
end
function B.remove(v)
 B.records[v]=nil
 if not isClient() then v:permanentlyRemove() end
end
function B.capacity(count)
 local n=0;for _ in pairs(B.records)do n=n+1 end
 return count>0 and n+count<=B.limit
end
function B.launch(source,spec)
 if isClient() then return end
 local position,q,up,velocity=A.point(source,spec.point)
 local square=getCell():getGridSquare(math.floor(position.x),math.floor(position.z),0)
 if not square or not M.validVector(position) or not M.validVector(velocity) then return end
 local v=addVehicleDebug('Base.VSCIRDecoy',IsoDirections.N,0,square)
 if not v then return end
 local part=v:getPartById('VSCFlare');if not part then v:permanentlyRemove();return end
 B.serial=B.serial+1
 local state={schema=1,token=tostring(getTimestampMs())..':'..tostring(B.serial),age=0,seq=1,orientation=q,
  position=position,velocity=M.add(velocity,M.rotate(q,spec.velocity))}
 if not F.valid(state) then v:permanentlyRemove();return end
 B.init(v);part:getModData().VSCIR=state;v:transmitPartModData(part);A.apply(v,state);B.visual(v,state,B.records[v])
 return v
end
-- Future IR seekers read decoys here; a light is not treated as an engine temperature.
function B.sources()
 local result={}
 for v,record in pairs(B.records)do
  local part=v:getPartById('VSCFlare');local s=record.predicted or part and part:getModData().VSCIR
  if s and F.heat(s)>0 then result[#result+1]={vehicle=v,position=s.position,strength=F.heat(s),kind='flare'} end
 end
 return result
end
function B.visual(v,s,record)
 local part=v:getPartById('VSCFlare');if not part then return end
 local frame=s and F.heat(s)>0 and (s.age>5 and 3 or math.floor(s.age*12)%3) or -1
 if frame~=record.frame then
  for i=0,3 do VSC.ModelVisibility.set(part,'burn'..tostring(i),i==frame) end
  record.frame=frame
 end
end
function B.tick()
 local now=getTimestampMs()
 if isGamePaused and isGamePaused() then B.at=now;return end
 local dt=B.at and (now-B.at)/1000 or .01;B.at=now
 if dt<=0 or dt>.25 then return end
 for v,record in pairs(B.records)do
  local part=v:getPartById('VSCFlare');local s=part and part:getModData().VSCIR
  if not F.valid(s) then if not isClient() and now-record.at>2000 then B.remove(v) end
  elseif s.age>=F.lifetime then B.remove(v)
  elseif not isClient() then
   local old=s;s=F.step(s,dt)
   if record.landed or old.grounded then s.position=record.landed or old.position;s.velocity=M.v();s.grounded=true
   else
    local hit=VSC.CountermeasureFire.contact(old.position,s.position)
    if hit then
     record.landed=hit.position;s.position=hit.position;s.velocity=M.v();s.grounded=true
     VSC.CountermeasureFire.ignite(hit,old.age+(s.age-old.age)*hit.fraction)
    end
   end
   if s.position.y<.04 then s.position.y=.04;s.velocity=M.v();s.grounded=true;record.landed=s.position end
   part:getModData().VSCIR=s
   if s.age>=F.lifetime then B.remove(v)
   else
    A.apply(v,s)
    if now-record.at>=200 then s.seq=s.seq+1;v:transmitPartModData(part);record.at=now end
   end
  else
   if record.packet~=s.seq then record.predicted=s;record.packet=s.seq;record.stale=0 end
   record.stale=(record.stale or 0)+dt
   if record.predicted and record.stale<.4 then record.predicted=F.step(record.predicted,dt);A.apply(v,record.predicted) end
   if record.predicted and record.predicted.age>=F.lifetime or record.stale>F.lifetime-s.age+.5 then
    B.visual(v,nil,record);B.records[v]=nil
   end
  end
  if B.records[v] then B.visual(v,record.predicted or part and part:getModData().VSCIR,record) end
 end
end
Events.OnTick.Add(B.tick)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()B.records={};B.at=nil end)end
return B
