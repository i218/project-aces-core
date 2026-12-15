require 'VSC/Weapons/Infrared'
require 'VSC/Weapons/Cannon'
require 'VSC/Identification'
require 'VSC/AircraftSystems'
require 'VSC/DetachedAdapter'
require 'VSC/RadarWarning'
require 'VSC/SeatAccess'
VSC.Missiles={controllers=setmetatable({},{__mode='k'}),shots={},limit=24,sequence=0}
local S,M,I=VSC.Missiles,VSC.Math,VSC.Infrared
S.modes={'fox2','fox1','fox3'}
local labels={fox1='FOX 1',fox2='FOX 2',fox3='FOX 3'}
function S.label(mode)return labels[mode]end
function S.mode(v)
 local mode=VSC.Weapons and VSC.Weapons.selected and VSC.Weapons.selected[v]
 return labels[mode] and mode or 'fox2'
end
function S.cone(v,c)
 return c.acquireCone*(.5+.5*S.radar(v,c))
end
function S.config(v,mode)
 local d=v and VSC.Registry.get(v);local root=d and d.weapons and d.weapons.missiles
 if not root then return end
 mode=mode or S.mode(v)
 return mode=='fox2' and root or root.modes and root.modes[mode]
end
function S.crewed(v)
 if not v or v:isRemovedFromWorld()or VSC.SeatAccess.detached(v)then return false end
 local driver=v:getDriver()
 return driver~=nil and not driver:isDead()
end
function S.pilot(p)
 local v=p and p:getVehicle();local c=S.config(v)
 if not c or p:isDead()or v:getDriver()~=p or v:isRemovedFromWorld()or v:getBatteryCharge()<=0 then return end
 return v,c
end
function S.loaded(v,c)
 local result={};local systems=VSC.AircraftSystems.get(v);local stores=systems and systems.stores
 for _,spec in ipairs(c.stations)do
  local part=v:getPartById(spec.part);local item=part and part:getInventoryItem();local kind=item and item:getFullType()
  local support=spec.pylon and v:getPartById(spec.pylon)
  local mounted=not spec.pylon or support and support:getInventoryItem()and support:getCondition()>0
  if mounted and c.types[kind] and part:getCondition()>0 and (not stores or stores.accepts(v,part,kind))then
   result[#result+1]={part=part,item=item,spec=spec,kind=kind}
  end
 end
 return result
end
function S.contacts(v)
 local result={};local cell=getCell();local vehicles=cell and cell:getVehicles();if not vehicles then return result end
 local iterator=vehicles:iterator();local visited=0
 while iterator:hasNext()and visited<512 do
  local target=iterator:next();visited=visited+1
  if target~=v and not VSC.SeatAccess.detached(target) and (S.crewed(target)or VSC.Identification.aircraft(target))and not target:isRemovedFromWorld()then
   result[#result+1]=target;if #result>=64 then break end
  end
 end
 table.sort(result,function(a,b)return a:getId()<b:getId()end);return result
end
function S.eligible(v,target,owner)
 if not target or target==v or target:isRemovedFromWorld()or getVehicleById(target:getId())~=target then return false end
 if not S.crewed(target)or VSC.Identification.classify(v,target)=='friendly'then return false end
 return not S.damageAllowed or S.damageAllowed(owner or v:getDriver(),target)
end
function S.radar(v,c)
 local config=c.radar;if not config then return 1 end
 local part=v:getPartById(config.part)
 local health=part and part:getInventoryItem()and part:getCondition()or 0
 if health<(config.minimum or 10)then return 0 end
 return M.clamp(health/100,0,1)
end
function S.track(v,c,target)
 local quality=S.radar(v,c)
 if quality<=0 or not S.eligible(v,target)then return end
 local body=VSC.Cannon.body(v);local other=VSC.Cannon.body(target)
 local score,distance=I.score(body.position,M.rotate(body.orientation,M.v(0,0,1)),other.position,1,c.range*(.25+.75*quality),S.cone(v,c))
 if not score then return end
 -- Loaded terrain is authoritative. Unknown chunks never grant a lock through a wall.
 local hit=VSC.CannonWorld.trace(body.position,other.position,{vehicle=v})
 if hit then return end
 return other.position,distance
end
function S.select(p)
 if isClient()or isGamePaused and isGamePaused()then return false end
 local v,c=S.pilot(p);if not v then return false end
 local current=S.controllers[v];local candidates={}
 local now=getTimestampMs()
 if current and now>=(current.selectedAt or 0)and now-(current.selectedAt or 0)<150 then return false end
 for _,target in ipairs(S.contacts(v))do if S.track(v,c,target)then candidates[#candidates+1]=target end end
 local selected=1
 for i,target in ipairs(candidates)do if current and current.target==target then selected=i%#candidates+1;break end end
 S.controllers[v]={player=p,target=candidates[selected],progress=0,at=now,selectedAt=now,mode=S.mode(v)}
 S.publish(v);return #candidates>0
end
function S.status(v)
 local c=S.config(v);if not c then return end
 if isClient()then
  local mode=S.mode(v);local id=v:getId();local remote=S.remote
  local count=VSC.CockpitState and VSC.CockpitState.count(v,mode)
  if remote and remote.id==id and (remote.mode or 'fox2')==mode and getTimestampMs()-(remote.at or 0)<1000 then
   return {id=id,mode=mode,count=count or remote.count,progress=remote.progress,target=remote.target,locked=remote.locked,distance=remote.distance,at=remote.at}
  end
  return {id=id,mode=mode,count=count or #S.loaded(v,c),progress=0}
 end
 local r=S.controllers[v];local valid=r and r.player==v:getDriver()and (r.mode or 'fox2')==S.mode(v)
 return {id=v:getId(),mode=S.mode(v),target=valid and r.target and r.target:getId()or -1,progress=valid and r.progress or 0,
  locked=valid and S.radar(v,c)>0 and r.progress>=c.lockSeconds or false,count=#S.loaded(v,c),distance=valid and r.distance or 0}
end
function S.publish(v)
 local controller=S.controllers[v]
 local config=S.config(v)
 if config and config.radar and controller and controller.distance and controller.progress>0 and S.radar(v,config)>0 then
  VSC.RadarWarning.track(v,controller.target)
 end
 if isServer()and v:getDriver()then sendServerCommand(v:getDriver(),'VSCMissiles','status',S.status(v))end
end
function S.launch(p)
 if isClient()or isGamePaused and isGamePaused()then return false end
 local v,c=S.pilot(p);local r=v and S.controllers[v];local now=getTimestampMs()
 if not r or r.player~=p or (r.mode or 'fox2')~=S.mode(v)or r.progress<c.lockSeconds or not S.track(v,c,r.target)or #S.shots>=S.limit then return false end
 if r.lastLaunch and now-r.lastLaunch<c.cooldownMs then return false end
 local loaded=S.loaded(v,c);local selected=loaded[1];if not selected then return false end
 -- Alternate wings when possible, without assuming both carry the same load.
 for _,entry in ipairs(loaded)do if entry.spec.side~=r.lastSide then selected=entry;break end end
 local body=VSC.Cannon.body(v)
 local launch=VSC.WeaponGeometry.shot(body,{position=selected.spec.point,direction=M.v(0,0,1),muzzleVelocity=c.launchSpeed})
 local shot={source=v,sourceId=v:getId(),owner=p,target=r.target,position=launch.position,orientation=body.orientation,age=0,config=c,
  velocity=M.add(launch.velocity,M.rotate(body.orientation,M.v(0,-1,0))),token=tostring(now)..':'..tostring(S.sequence+1)}
 if c.guidance=='semiActiveRadar' then shot.illumination=r end
 if c.guidance=='activeRadar' then
  local tracked=VSC.Cannon.body(r.target)
  shot.memory={position=M.v(tracked.position.x,tracked.position.y,tracked.position.z),velocity=M.v(tracked.velocity.x,tracked.velocity.y,tracked.velocity.z),at=0}
 end
 local kind=c.types[selected.kind]
 local body=S.spawn and S.spawn(shot,type(kind)=='table'and kind.projectile or c.projectile);if not body then return false end
 shot.body=body;S.sequence=S.sequence+1
 -- Consumption follows successful projectile preparation. Racks and pylons remain installed.
 selected.part:setInventoryItem(nil);selected.part:setCondition(0);v:transmitPartItem(selected.part);v:transmitPartCondition(selected.part)
 v:updateTotalMass();local systems=VSC.AircraftSystems.get(v);if systems and systems.stores then systems.stores.visible(v,true)end
 S.shots[#S.shots+1]=shot;r.lastLaunch=now;r.lastSide=selected.spec.side
 if v.getEmitter then v:getEmitter():playSound('VSCMissileLaunch')end
 S.publish(v);return true
end
function S.request(p,action)
 if action~='next'and action~='launch'then return false end
 if not S.pilot(p)then return false end
 if isClient()then sendClientCommand(p,'VSCMissiles',action,{});return true end
 return action=='next'and S.select(p)or action=='launch'and S.launch(p)or false
end
-- Active-radar rounds use only their last datalink sample until the onboard
-- seeker can see the target. Losing the launcher's track does not reveal a new
-- target position through terrain, or turn an IR flare into a radar contact.
function S.radarAim(shot)
 local c=shot.config;local memory=shot.memory;if not memory then return end
 local direction=M.unit(shot.velocity)
 local estimated=M.add(memory.position,M.scale(memory.velocity,math.max(0,shot.age-memory.at)))
 if M.length(M.sub(estimated,shot.position))<=(c.activeRange or 1500) then shot.active=true end
 if not shot.active then
  local r=S.controllers[shot.source]
  if not shot.linkAt or shot.age-shot.linkAt>=.2 then
   shot.linkAt=shot.age
   if r and r.target==shot.target and (r.mode or 'fox2')=='fox3'and r.progress>=c.lockSeconds and S.track(shot.source,c,shot.target)then
    local body=VSC.Cannon.body(shot.target)
    memory.position=M.v(body.position.x,body.position.y,body.position.z)
    memory.velocity=M.v(body.velocity.x,body.velocity.y,body.velocity.z);memory.at=shot.age
   end
  end
  if shot.age-memory.at>(c.inertialSeconds or 8)then return end
  return M.add(memory.position,M.scale(memory.velocity,math.max(0,shot.age-memory.at)))
 end
 if not S.eligible(shot.source,shot.target,shot.owner)then return end
 -- Native world rays are much more expensive than the 50Hz steering step.
 -- Sample the seeker at 5Hz and extrapolate its measured target between scans.
 local seen=shot.radarSample
 if not seen or shot.age-seen.at>=.2 then
  local body=VSC.Cannon.body(shot.target)
  seen={at=shot.age};shot.radarSample=seen
  if I.score(shot.position,direction,body.position,1,c.activeRange or 1500,c.seekerCone)
   and not VSC.CannonWorld.trace(shot.position,body.position,{vehicle=shot.source})then
   seen.position=M.v(body.position.x,body.position.y,body.position.z)
   seen.velocity=M.v(body.velocity.x,body.velocity.y,body.velocity.z)
  end
 end
 if not seen.position then return end
 local position=M.add(seen.position,M.scale(seen.velocity,shot.age-seen.at))
 if not I.score(shot.position,direction,position,1,c.activeRange or 1500,c.seekerCone)then return end
 if VSC.RadarWarning.missile then VSC.RadarWarning.missile(shot)end
 local lead=math.min(c.leadSeconds or 2,M.length(M.sub(position,shot.position))/math.max(1,M.length(shot.velocity)))
 return M.add(position,M.scale(seen.velocity,lead))
end
-- The launcher already samples its track at 5 Hz. Share that sample across
-- shots, and latch a lost illumination so an old round cannot retarget.
function S.illuminatedAim(shot)
 if shot.illuminationLost then return end
 local source,target=shot.source,shot.target
 local controller=S.controllers[source];local config=shot.config
 if not controller or controller~=shot.illumination or controller.player~=shot.owner
  or source:getDriver()~=shot.owner or source:isRemovedFromWorld() or shot.owner:isDead()
  or controller.target~=target or S.mode(source)~='fox1'
  or not controller.distance or controller.progress<config.lockSeconds
  or S.radar(source,config)<=0 or not S.eligible(source,target,shot.owner)then
  shot.illuminationLost=true
  return
 end
 return VSC.Cannon.body(target).position
end
function S.aim(shot)
 local c=shot.config;local direction=M.unit(shot.velocity);local point
 if c.guidance=='activeRadar' then return S.radarAim(shot)end
 if c.guidance=='semiActiveRadar' then return S.illuminatedAim(shot)end
 if shot.decoy then
  for _,f in ipairs(VSC.CountermeasureBodies and VSC.CountermeasureBodies.sources()or {})do
   if f.vehicle==shot.decoy and I.score(shot.position,direction,f.position,f.strength,c.range,c.seekerCone)then return f.position end
  end
  return -- A burnt-out decoy does not magically restore the original lock.
 end
 if S.eligible(shot.source,shot.target,shot.owner)then
  point=VSC.Cannon.body(shot.target).position
  local score=I.score(shot.position,direction,point,1,c.range,c.seekerCone)
  if not score then point=nil else
   for _,f in ipairs(VSC.CountermeasureBodies and VSC.CountermeasureBodies.sources()or {})do
    local decoy=I.score(shot.position,direction,f.position,f.strength*c.flareAttraction,c.range,c.seekerCone)
    if decoy and decoy>score then shot.decoy=f.vehicle;return f.position end
   end
  end
 end
 return point
end
function S.tick()
 if isClient()then return end
 local now=getTimestampMs();local dt=S.at and (now-S.at)/1000 or 0;S.at=now
 if isGamePaused and isGamePaused()or dt<=0 or dt>.25 then return end
 for v,r in pairs(S.controllers)do
  local current,c=S.pilot(r.player)
  if current~=v or (r.mode or 'fox2')~=S.mode(v)then S.controllers[v]=nil
  else
   if now-(r.checkedAt or 0)>=200 then r.checkedAt=now;local _,distance=S.track(v,c,r.target);r.distance=distance end
   local quality=S.radar(v,c)
   r.progress=r.distance and quality>0 and math.min(c.lockSeconds,r.progress+dt*quality)or 0
   if now-(r.sentAt or 0)>=200 then r.sentAt=now;S.publish(v)end
  end
 end
 local bodies={}
 if #S.shots>0 then
  for _,v in ipairs(S.contacts(nil))do
   local d=VSC.Registry.get(v);local radius=d and d.damage and d.damage.targetRadius or 4
   bodies[#bodies+1]={vehicle=v,position=VSC.Cannon.body(v).position,radius=radius}
  end
 end
 local slots=#S.shots;local cursor=(S.streamCursor or 0)%math.max(1,slots)
 S.streamCursor=(cursor+3)%math.max(1,slots)
 for i=#S.shots,1,-1 do
  local shot=S.shots[i];local c=shot.config;local remaining=dt;local dead=false
  local stream=isServer()and VSCRequestOrdnanceTile
  local requests=stream and (i-1-cursor)%slots<3
  if requests then stream(shot.position.x,shot.position.z)end
  while remaining>1e-6 and not dead do
   local step=math.min(.02,remaining);remaining=remaining-step;local old=shot.position
   local age,velocity,q=shot.age,shot.velocity,shot.orientation
   I.step(shot,S.aim(shot),c,step)
   local hit=VSC.CannonWorld.trace(old,shot.position,{vehicle=shot.source})
   if hit and hit.reason=='unloaded'and stream then
    if requests then stream(hit.x,hit.z)end
    shot.position=old;shot.age=age;shot.velocity=velocity;shot.orientation=q
    shot.loadWait=(shot.loadWait or 0)+dt;dead=shot.loadWait>10
    break
   end
   shot.loadWait=nil
   local target,fraction
   for _,body in ipairs(bodies)do
    local v=body.vehicle
    if v~=shot.source and not v:isRemovedFromWorld()and getVehicleById(v:getId())==v then
     local radius=body.radius+(not shot.illuminationLost and c.proximityRadius or 0);local r=M.v(radius,radius,radius)
     local t=VSC.Ballistics.box(old,shot.position,M.sub(body.position,r),M.add(body.position,r))
     if t and (not fraction or t<fraction)then fraction=t;target=v end
    end
   end
   if fraction and (not hit or not hit.blocked and fraction<(hit.t or 1))then
    shot.position=M.add(old,M.scale(M.sub(shot.position,old),fraction))
    if S.explode and S.eligible(shot.source,target,shot.owner)then S.explode(shot,target)end
    dead=true -- protected/friendly aircraft still stop the projectile without taking damage
   elseif hit or shot.age>=c.lifeSeconds then
    if hit and not hit.blocked and shot.age>=c.dropSeconds and S.worldImpact then
     shot.position=hit.position or M.add(old,M.scale(M.sub(shot.position,old),hit.t or 1));S.worldImpact(shot,hit)
    end
    dead=true
   end
  end
  if dead then if S.removeBody then S.removeBody(shot.body)end;table.remove(S.shots,i)
  elseif S.moveBody then S.moveBody(shot)end
 end
end
return S
