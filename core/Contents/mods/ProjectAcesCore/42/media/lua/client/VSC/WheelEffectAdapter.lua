require 'VSC/WheelEffects'
require 'VSC/WorldParticles'
require 'VSC/AircraftScan'
require 'VSC/Registry'
require 'VSC/Surface'
require 'VSC/RetractableGear'
VSC.WheelEffectAdapter={records=setmetatable({},{__mode='k'}),range=220,maxAircraft=8}
local A,W,P,M=VSC.WheelEffectAdapter,VSC.WheelEffects,VSC.WorldParticles,VSC.Math
local function vector(v)return M.v(v:x(),v:y(),v:z())end
function A.floor(vehicle,d,point)
 local cell=getCell();if not cell then return end
 local relief=VSCAircraftReliefOffset and VSCAircraftReliefOffset(vehicle,point.x,point.z) or 0;relief=M.number(relief) or 0
 local scale=d.physics.heightScale;local level=math.floor((point.y-relief)/scale+.5)
 for z=level,level-3,-1 do
  local square=cell:getGridSquare(math.floor(point.x),math.floor(point.z),z)
  if VSC.Surface.supports(square)then return square,z*scale+relief,z*scale end
 end
end
function A.sample(v,d,old,dt)
 local temp=Vector3f.new();local origin=vector(v:getWorldPos(0,0,0,temp))
 local position=M.v(origin.x,origin.z*d.physics.heightScale,origin.y)
 local forward=M.unit(vector(v:getForwardVector(temp)));local up=M.unit(vector(v:getUpVector(temp)))
 local right=M.unit(M.cross(up,forward));local velocity=vector(v:getLinearVelocity(temp))
 local speed=math.sqrt(velocity.x^2+velocity.z^2)
 local gap=old and M.length(M.sub(position,old.position)) or 0
 local broken=old and gap>math.max(10,speed*dt*3)
 local travel=old and math.sqrt((position.x-old.position.x)^2+(position.z-old.position.z)^2)/dt or 0
 local snapshot={position=position,wheels={}}
 local movement=VSC.MotionAdapter and VSC.MotionAdapter.targets(v,getTimestampMs())
 local brake=movement and (movement.brake==true or type(movement.brake)=='number' and movement.brake>.1)or false
 local skid=v.getMinWheelSkid and M.clamp(1-(M.number(v:getMinWheelSkid())or 1),0,1)or 0
 for _,wheel in ipairs(d.gear.wheels)do
  local tire=v:getPartById('Tire'..wheel.id);local leg=v:getPartById('Suspension'..wheel.id)
  local present=tire and tire:getInventoryItem() and leg and leg:getInventoryItem() and tire:getCondition()>0 and leg:getCondition()>0
  local offset=M.add(M.scale(right,wheel.point.x),M.add(M.scale(up,wheel.point.y),M.scale(forward,wheel.point.z)))
  local point=M.add(position,offset);local square,height,base=A.floor(v,d,point)
  local clearance=height and point.y-height or math.huge
  local known=present and square and up.y>=.7 and not broken
  local floor=square and square:getFloor();local sprite=floor and floor:getSprite();local props=sprite and sprite:getProperties()
  local material=VSC.Surface.classify(props and props:get('FootstepMaterial'),sprite and sprite:getName())
  snapshot.wheels[wheel.id]={known=known and true or false,contact=known and clearance>=-d.gear.maxCompression and clearance<=(d.ground.touchTolerance or .02) or false,
   clearance=clearance,speed=speed,travel=travel,brake=brake,skid=skid,hard=material=='hard',
   wet=square and square.getPuddlesInGround and M.clamp(M.number(square:getPuddlesInGround())or 0,0,1)or 0,
   point=M.v(point.x,base or point.y,point.z),velocity=velocity,discontinuous=broken}
 end
 if VSCSetAircraftWheelTracks then
  local points={};local contact=true
  for _,wheel in ipairs(d.gear.wheels)do
   local p=wheel.point;points[#points+1]=p.x..':'..p.y..':'..p.z
   contact=contact and snapshot.wheels[wheel.id].contact==true
  end
  VSCSetAircraftWheelTracks(v,table.concat(points,';'),contact)
 end
 return snapshot
end
function A.reset()A.records=setmetatable({},{__mode='k'});A.at=nil;A.cell=nil;P.items={}end
function A.tick()
 local now=getTimestampMs();if isGamePaused()then A.at=now;return end
 if A.at and now>=A.at and now-A.at<50 then return end
 local dt=A.at and (now-A.at)/1000 or .05;A.at=now
 if dt<=0 or dt>.25 then A.reset();A.at=now;return end
 local cell=getCell();local player=getPlayer();if not cell or not player then A.reset();return end
 if A.cell and A.cell~=cell then A.reset();A.at=now end;A.cell=cell;P.step(dt)
 local candidates={}
 for _,v in ipairs(VSC.AircraftScan.list())do local d=VSC.Registry.get(v)
  if d and d.wheelEffects and d.gear and d.ground and d.physics and not v:isRemovedFromWorld()then
   local distance=(v:getX()-player:getX())^2+(v:getY()-player:getY())^2
   if distance<A.range^2 then candidates[#candidates+1]={v=v,d=d,distance=distance}end
  end
 end
 table.sort(candidates,function(a,b)return a.distance<b.distance end)
 local seen={}
 for i=1,math.min(A.maxAircraft,#candidates)do local c=candidates[i];local v,d=c.v,c.d;seen[v]=true
  if not VSC.RetractableGear.locked(v,d)then A.records[v]=nil;if VSCSetAircraftWheelTracks then VSCSetAircraftWheelTracks(v,nil,false)end
  else
   local old=A.records[v];local s=A.sample(v,d,old and old.sample,dt);local record={sample=s,wheels={}}
   for id,wheel in pairs(s.wheels)do local state,events=W.step(old and old.wheels[id],wheel,d.wheelEffects,dt);record.wheels[id]=state
    for _,event in ipairs(events)do for n=1,event.count do P.add(wheel.point,wheel.velocity,event.kind,event.strength)end end
   end
   A.records[v]=record
  end
 end
 for v in pairs(A.records)do if not seen[v]then A.records[v]=nil end end
end
Events.OnTick.Add(A.tick);Events.OnGameStart.Add(A.reset)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(A.reset)end
return A
