require 'VSC/PartArmour'
require 'VSC/Weapons/BombBodies'
require 'VSC/CannonDamage'
require 'VSC/MissileAuthority'
VSC.BombDamage={jobs={}}
local D,S,M=VSC.BombDamage,VSC.Bombs,VSC.Math
function D.protected(square)
 return not square or (SafeHouse.isSafeHouse(square,nil,false)and true or false)
end
function D.visible(origin,point,object,job)
 local hit=VSC.CannonWorld.trace(origin,point,job or {})
 return not hit or not hit.blocked and (object and hit.object==object or hit.t and hit.t>=.98)
end
function D.explode(shot,hit,config,direct,quiet)
 if isClient()then return end
 local c=config or shot.config;local p=shot.position;local square=hit.object and hit.object:getSquare()
 if not square then
  local x,z,y=math.floor(p.x),math.floor(p.z),math.floor((p.y+.05)/VSC.Ballistics.scale)
  square=shot.soloStream and VSC.CannonWorld.square(getCell(),x,z,y,true)or getCell():getGridSquare(x,z,y)
 end
 if D.protected(square)then return end
 -- Native world destruction/PvP/safehouse decisions remain on the authority.
 -- Never delegate a client-supplied impact, radius, victim or damage value.
 if hit.object and VSC.CannonDamage.allowed(hit.object,shot.owner,hit.face)then VSC.CannonDamage.destroy(hit.object,hit.face)end
 local radius=c.radius;local scale=VSC.Ballistics.scale
 local job={owner=shot.owner,source=shot.source,origin=p,position=M.add(p,M.v(0,.15,0)),config=c,victims={},fires=0,
  soloStream=shot.soloStream,serverStream=shot.serverStream,direct=direct,
  minX=math.floor(p.x-radius),maxX=math.floor(p.x+radius),minZ=math.floor(p.z-radius),maxZ=math.floor(p.z+radius),
  minY=math.max(-32,math.floor((p.y-radius)/scale)),maxY=math.min(63,math.floor((p.y+radius)/scale))}
 job.x=job.minX;job.z=job.minZ;job.y=job.minY
 if #D.jobs<64 then
  D.jobs[#D.jobs+1]=job
  if job.serverStream then VSC.CannonWorld.serverArea(job,p,radius)end
 end
 if not job.soloStream and not job.serverStream then D.vehicles(job)end
 if quiet then return end
 if addSound then addSound(shot.owner,p.x,p.z,math.max(0,math.floor(p.y/scale)),200,100)end
 if isServer()then sendServerCommand('VSCBombs','impact',{position=p,radius=radius})
 elseif VSC.BombHUD then VSC.BombHUD.impact(p,radius)end
end
function D.vehicles(job)
 local radius=job.config.radius
 local list=getCell():getVehicles();local count=0;local it=list:iterator()
 while it:hasNext()and count<512 do
  local v=it:next();count=count+1
  if not v:isRemovedFromWorld()and not v:getPartById('VSCBomb')and not v:getPartById('VSCMissile')then
   local point=VSC.Cannon.body(v).position;local distance=M.length(M.sub(point,job.origin))
   if distance<radius and D.visible(job.position,point,nil,job)then
    local definition=VSC.Registry.get(v);local factor=1-distance/radius
    local profile=definition and definition.damage
    local parts=profile and profile.missileParts or {Engine=1,GasTank=.6,Battery=.7,TireFrontLeft=.8,TireFrontRight=.8,TireRearLeft=.8,TireRearRight=.8}
    if v~=job.direct and VSC.Missiles.damageAllowed(job.owner,v)then for id,weight in pairs(parts)do
     local part=v:getPartById(id);local damage=math.floor(job.config.damage*factor*weight)
     if part and part:getInventoryItem()and damage>0 then
      if definition and definition.partArmour and definition.partArmour[id]then VSC.PartArmour.damage(v,definition,id,damage)
      elseif id=='Engine'and definition then VSC.EngineShield.damage(v,definition,damage)
      else
       local skin=id=='GasTank'and definition and definition.fuelShield and v:getPartById(definition.fuelShield.part)
       local target=skin and skin:getInventoryItem()and skin:getCondition()>0 and skin or part
       target:setCondition(math.max(0,target:getCondition()-damage));v:transmitPartCondition(target)
      end
     end
    end end
    for seat=0,v:getMaxPassengers()-1 do
     local person=v:getCharacter(seat)
     if person and not D.protected(person:getCurrentSquare())then D.character(job,person,job.config.damage*factor)end
    end
   end
  end
 end
end
function D.character(job,character,damage)
 if damage<1 or character:isDead()then return end
 job.victims=job.victims or {};if job.victims[character]then return end
 job.victims[character]=true
 if instanceof(character,'IsoZombie')then
  if not character:isOnDeathDone()then character:setAttackedBy(job.owner);character:Kill(job.owner);character:die()end
 elseif instanceof(character,'IsoAnimal')then
  character:setAttackedBy(job.owner)
  character:setHealth(math.max(0,character:getHealth()-damage/100))
  if character:getHealth()<=0 then character:Kill(job.owner)end
 elseif instanceof(character,'IsoPlayer')and not (character.isNpc and character:isNpc())then
  if character~=job.owner and not VSC.Missiles.playerDamageAllowed(job.owner,character)then return end
  if isServer()then sendServerCommand(character,'VSCBombs','injury',{player=character:getOnlineID(),damage=math.min(100,damage)})
  else character:getBodyDamage():ReduceGeneralHealth(damage)end
 elseif instanceof(character,'IsoGameCharacter') or instanceof(character,'IsoPlayer')then
  character:setAttackedBy(job.owner);character:getBodyDamage():ReduceGeneralHealth(damage)
 end
end
function D.square(job,square)
 if D.protected(square)then return end
 local c=job.config;local point=M.v(square:getX()+.5,square:getZ()*VSC.Ballistics.scale+.65,square:getY()+.5)
 local distance=M.length(M.sub(point,job.position))
 if distance>=c.radius then return end
 local movers=square:getMovingObjects()
 local open
 if movers:size()>0 then
  open=D.visible(job.position,point,nil,job)
  if open then for i=movers:size()-1,0,-1 do
   local victim=movers:get(i)
   if instanceof(victim,'IsoGameCharacter')then D.character(job,victim,c.damage*(1-distance/c.radius))end
  end
  end
 end
 local objects=square:getObjects();local candidates={}
 for i=objects:size()-1,0,-1 do candidates[#candidates+1]=objects:get(i)end
 for _,o in ipairs(candidates)do
  if o:getSquare()==square then
   if instanceof(o,'IsoTree')then if D.visible(job.position,point,o,job)then o:Damage((math.max(0,o:getHealth())+1)*20)end
   else
    local props=o:getProperties()
    local wall=false
    for _,face in ipairs({'N','W'})do
     local target=M.v(square:getX()+(face=='N'and .5 or 0),point.y,square:getY()+(face=='W'and .5 or 0))
     if props and props:has(face=='N'and IsoFlagType.collideN or IsoFlagType.collideW)then
      wall=true
      if D.visible(job.position,target,o,job)and VSC.CannonDamage.allowed(o,job.owner,face)then VSC.CannonDamage.destroy(o,face);break end
     end
    end
    if not wall and instanceof(o,'IsoThumpable')and D.visible(job.position,point,o,job)and VSC.CannonDamage.allowed(o,job.owner)then
     VSC.CannonDamage.destroy(o)
    end
   end
  end
 end
 if c.ignites and IsoFireManager and distance<c.radius*.55 and (job.fires or 0)<2
  and not square:isWaterSquare() and not square:haveFire() and not (isServer()and getServerOptions():getBoolean('NoFire'))
  and (open or open==nil and D.visible(job.position,point,nil,job))then
  IsoFireManager.StartFire(getCell(),square,false,45,80);job.fires=(job.fires or 0)+1
 end
end
function D.tick()
 if isClient()or isGamePaused and isGamePaused()then return end
 local budget=768;local prepared={};local cell=getCell();if not cell then return end
 local world=VSC.CannonWorld
 for _,job in ipairs(D.jobs)do
  if job.serverStream then world.serverArea(job,job.origin,job.config.radius)end
 end
 while budget>0 and #D.jobs>0 do
  local job=D.jobs[1];budget=budget-1
  local square
  if job.soloStream or job.serverStream then
   local now=getTimestampMs()
   if not prepared[job]then
    local ready=world.area(cell,job.origin,job.config.radius,job)
    if not ready then
     job.waitSince=job.waitSince or now
     if now-job.waitSince>(job.serverStream and 30000 or 15000)then
      if job.serverStream then world.release(job);print('[VSC] bomb impact could not load its area')end
      table.remove(D.jobs,1)
     end
     return
    end
    prepared[job]=true;job.waitSince=nil
    if not job.vehiclesDone then job.vehiclesDone=true;D.vehicles(job)end
   end
   square=world.square(cell,job.x,job.z,job.y,job.soloStream)
  else square=cell:getGridSquare(job.x,job.z,job.y)end
  if square then D.square(job,square)end
  job.x=job.x+1
  if job.x>job.maxX then job.x=job.minX;job.z=job.z+1 end
  if job.z>job.maxZ then job.z=job.minZ;job.y=job.y+1 end
  if job.y>job.maxY then
   if job.serverStream then world.release(job)end
   table.remove(D.jobs,1)
  end
 end
end
S.explode=D.explode
Events.OnClientCommand.Add(function(module,command,p,args)
 if module~='VSCWeapons'or type(args)~='table'or not p then return end
 if command=='target'then S.setTarget(p,args.x,args.y);return end
 if command=='clearTarget'then S.clearTarget(p,true);return end
 if command=='cycle'or command=='launch'or command=='next'or command=='select'then
  local applied
  if command=='select'then applied=VSC.Weapons.select(p,args.kind)else applied=VSC.Weapons.request(p,command)end
  local v=VSC.Missiles.pilot(p)or S.pilot(p)
  if v and isServer()then sendServerCommand(p,'VSCWeapons','selection',{id=v:getId(),kind=VSC.Weapons.mode(v),released=applied==true and command=='launch'})end
 end
end)
Events.OnTick.Add(S.tick);Events.OnTick.Add(D.tick)
local function reset()
 local world=VSC.CannonWorld
 for _,shot in ipairs(S.shots)do if shot.serverStream then world.release(shot)end end
 for _,job in ipairs(D.jobs)do if job.serverStream then world.release(job)end end
 S.shots={};S.controllers=setmetatable({},{__mode='k'});S.targets=setmetatable({},{__mode='k'})
 S.at=nil;S.nextTargetCheck=nil;D.jobs={};VSC.Weapons.selected=setmetatable({},{__mode='k'})
end
Events.OnGameStart.Add(reset)
if Events.OnServerStarted then Events.OnServerStarted.Add(reset)end
return D
