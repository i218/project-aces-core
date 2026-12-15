require 'VSC/Weapons/BombTrajectory'
require 'VSC/Weapons/Missiles'
require 'VSC/Weapons/GuidedBombs'
VSC.Bombs={shots={},controllers=setmetatable({},{__mode='k'}),targets=setmetatable({},{__mode='k'}),limit=32}
local S,T,M=VSC.Bombs,VSC.BombTrajectory,VSC.Math
function S.config(v)local d=v and VSC.Registry.get(v);return d and d.weapons and d.weapons.bombs end
function S.pilot(p)
 local v=p and p:getVehicle();local c=S.config(v)
 if c and not p:isDead()and v:getDriver()==p and not v:isRemovedFromWorld()and v:getBatteryCharge()>0 then return v,c end
end
function S.loaded(v,c,kind)
 -- Reuse the generic mounted-store eligibility checks, including racks/pylons.
 local result={}
 for _,entry in ipairs(VSC.Missiles.loaded(v,c))do
  if (not kind or entry.kind==kind or c.types[entry.kind].group==kind)and (not entry.spec.points or entry.spec.points[entry.kind])then
   if entry.spec.points then local spec={};for key,value in pairs(entry.spec)do spec[key]=value end;spec.point=spec.points[entry.kind];entry.spec=spec end
   result[#result+1]=entry
  end
 end
 return result
end
function S.next(v,c,kind)
 local loaded=S.loaded(v,c,kind);local selected=loaded[1];local r=S.controllers[v]or {}
 for _,entry in ipairs(loaded)do if entry.spec.side~=r.side then return entry end end
 return selected
end
function S.airborne(v,body)
 local runtime=VSC.Runtime
 local state=runtime and runtime.vehicleId==v:getId()and runtime.body
 if state and state.grounded~=nil then return not state.grounded and not (state.wheelContact and (state.wheelContact.count or 0)>0)end
 local avionics=VSC.AvionicsAdapter and VSC.AvionicsAdapter.get(v)
 if avionics and avionics.grounded~=nil then return avionics.grounded==false end
 local adapter=VSC.DetachedAdapter
 if not adapter then return false end
 local point=(body or VSC.Cannon.body(v)).position
 local support,known=adapter.surface(point,M.add(point,M.v(0,-3,0)),{clearance=0,settleOnSurface=true})
 return known==true and not support
end

function S.target(p,v)
 local row=S.targets[p]
 return row and row.vehicle==v and row.point or nil
end
function S.hasTargets()
 for _ in pairs(S.targets)do return true end
 return false
end

function S.clearTarget(p,notify)
 local old=p and S.targets[p]
 if not old then return end
 S.targets[p]=nil
 if notify and isServer()then sendServerCommand(p,'VSCWeapons','targetState',{id=old.vehicle:getId()})end
end

function S.setTarget(p,x,y)
 if isClient()or isGamePaused and isGamePaused()then return false end
 local v,c=S.pilot(p);local kind=v and VSC.Weapons.mode(v)
 if not kind or not c.types[kind]or not c.types[kind].guided or not S.airborne(v)or #S.loaded(v,c,kind)==0 then return false end
 local point=VSC.GuidedBombs.point(x,y);if not point then return false end
 local old=S.targets[p];local now=getTimestampMs()
 if old and now>=old.at and now-old.at<200 then return false end
 S.targets[p]={vehicle=v,kind=kind,point=point,at=now}
 if isServer()then sendServerCommand(p,'VSCWeapons','targetState',{id=v:getId(),kind=kind,x=x,y=y})end
 return true
end

function S.pruneTargets()
 local online
 if isServer()and getOnlinePlayers then
  online={};local players=getOnlinePlayers()
  for i=0,players:size()-1 do online[players:get(i)]=true end
 end
 for p,row in pairs(S.targets)do
  local v,c=S.pilot(p)
  if online and not online[p]then S.clearTarget(p,false)
  elseif v~=row.vehicle or not S.airborne(v)or #S.loaded(v,c,row.kind)==0 then S.clearTarget(p,true)end
 end
end
function S.release(p,kind)
 if isClient()or isGamePaused and isGamePaused()then return false end
 local v,c=S.pilot(p);local config=c and c.types[kind];if not config then return false end
 if config.cluster and (not S.deploy or not S.clusterReady())then return false end
 local now=getTimestampMs();local r=S.controllers[v]or {}
 if r.at and now-r.at<c.cooldownMs then return false end
 local selected=S.next(v,c,kind);if not selected then return false end
 local systems=VSC.AircraftSystems.get(v)
 if config.inert then
  local release=systems and systems.separations
  if not release or not release.release(v,p,selected.spec.part,selected.item:getID())then return false end
  S.controllers[v]={at=now,side=selected.spec.side}
  if v.getEmitter then v:getEmitter():playSound('VSCBombRelease')end
  return true
 end
 if #S.shots>=S.limit or VSC.BombDamage and #VSC.BombDamage.jobs>=32 then return false end
 local body=VSC.Cannon.body(v)
 local target=config.guided and S.target(p,v)
 if config.guided and (not target or not S.airborne(v,body)or VSC.GuidedBombs.distance(body,target)>VSC.GuidedBombs.range(body))then return false end
 local shot=T.launch(body,selected.spec,config);shot.source=v;shot.owner=p;shot.kind=kind;shot.wallTime=0
 local world=VSC.CannonWorld
 shot.soloStream=world.solo and world.solo()or false
 shot.serverVisual=isServer()
 shot.serverStream=shot.serverVisual and world.server and world.server()or false
 if target then VSC.GuidedBombs.prepare(shot,body,target);shot.config=config end
 if shot.serverVisual then
  if S.canPresent and not S.canPresent(config.projectile)then return false end
  if S.updateServerBody then S.updateServerBody(shot)end
 else
  local carrier=S.spawn and S.spawn(shot,config.projectile);if not carrier then return false end
  shot.body=carrier
 end
 selected.part:setInventoryItem(nil);selected.part:setCondition(0)
 v:transmitPartItem(selected.part);v:transmitPartCondition(selected.part);v:updateTotalMass()
 if systems and systems.stores then systems.stores.visible(v,true)end
 S.shots[#S.shots+1]=shot;S.controllers[v]={at=now,side=selected.spec.side}
 if config.guided and #S.loaded(v,c,kind)==0 then S.clearTarget(p,true) end
 if v.getEmitter then v:getEmitter():playSound('VSCBombRelease')end
 return true
end
function S.tick()
 if isClient()then return end
 local now=getTimestampMs();local dt=S.at and (now-S.at)/1000 or 0;S.at=now
 if now>=(S.nextTargetCheck or 0)and S.hasTargets()then S.nextTargetCheck=now+250;S.pruneTargets()end
 if isGamePaused and isGamePaused()or dt<=0 or dt>.25 then return end
 -- Rotate the request budget through live bombs. A map pin alone never loads territory.
 local slots=#S.shots;local cursor=(S.streamCursor or 0)%math.max(1,slots)
 S.streamCursor=(cursor+4)%math.max(1,slots)
 for i=#S.shots,1,-1 do
  local shot=S.shots[i];shot.wallTime=shot.wallTime+dt
  local advance=shot.guide and VSC.GuidedBombs.advance or T.advance
  local hit,expired=advance(shot,dt,VSC.CannonWorld.trace)
  if shot.serverStream or shot.soloStream and (i-1-cursor)%slots<4 then
   local at=shot.position
   local direction=shot.guide and M.sub(shot.guide.point,at)or shot.velocity
   local horizontal=M.v(direction.x,0,direction.z)
   local length=math.min(24,M.length(horizontal))
   local nextPoint=M.add(at,M.scale(M.unit(horizontal),length))
   nextPoint.y=nextPoint.y+math.min(0,shot.velocity.y)*.15
   local cluster=shot.config.cluster
   if shot.serverStream then
    if hit and hit.reason=='unloaded' then
     nextPoint=M.v(hit.x+.5,nextPoint.y,hit.z+.5)
    end
    VSC.CannonWorld.serverCorridor(shot,at,nextPoint,cluster and cluster.height)
   else VSC.CannonWorld.corridor(at,nextPoint,cluster and cluster.height)end
  elseif isServer()and VSCRequestOrdnanceTile and (i-1-cursor)%slots<4 then
   VSCRequestOrdnanceTile(shot.position.x,shot.position.z)
   if hit and hit.reason=='unloaded'then VSCRequestOrdnanceTile(hit.x,hit.z)
   elseif shot.guide then
    local nextPoint=M.add(shot.position,M.scale(M.unit(M.sub(shot.guide.point,shot.position)),64))
    VSCRequestOrdnanceTile(nextPoint.x,nextPoint.z)
   end
  end
  if hit and not hit.blocked then
   if hit.cluster then if S.deploy then S.deploy(shot,hit)end
   elseif not shot.config.cluster and shot.age>=shot.config.armSeconds and S.explode then S.explode(shot,hit)end
  end
  if hit and not hit.blocked or expired or shot.wallTime>shot.config.lifeSeconds+60
   or not shot.soloStream and not shot.serverVisual and shot.body:isRemovedFromWorld()then
   if shot.serverStream then VSC.CannonWorld.release(shot)end
   if S.removeBody and shot.body then S.removeBody(shot.body)end;table.remove(S.shots,i)
  elseif shot.serverVisual then if S.updateServerBody then S.updateServerBody(shot)end
  elseif shot.soloStream and S.updateSoloBody then S.updateSoloBody(shot)
  elseif S.moveBody then S.moveBody(shot)end
 end
end
return S
