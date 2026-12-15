require 'VSC/Weapons/BombBodies'
require 'VSC/Weapons/SensorPattern'
require 'VSC/MissileAuthority'
require 'VSC/BombAuthority'
VSC.SensorBombs={jobs={},limit=8}
local C,S,M=VSC.SensorBombs,VSC.Bombs,VSC.Math
function C.ready()return #C.jobs+#S.shots<C.limit end
function C.notify(position,radius)
 if isServer()then sendServerCommand('VSCBombs','cluster',{position=position,radius=radius})
 elseif VSC.BombHUD then VSC.BombHUD.cluster(position,radius)end
end
local function candidates(owner,source,point,radius)
 local targets={};local it=getCell():getVehicles():iterator();local count=0
 while it:hasNext()and count<512 and #targets<128 do
  local v=it:next();count=count+1
  if v~=source and not v:getPartById('VSCBomb')and not v:getPartById('VSCMissile')
   and not (VSC.DetachedBodies and VSC.DetachedBodies.profile(v))
   and not v:isRemovedFromWorld()and VSC.Missiles.damageAllowed(owner,v)then
   local p=VSC.Cannon.body(v).position;local delta=M.sub(p,point)
   if delta.x*delta.x+delta.z*delta.z<radius*radius then targets[#targets+1]=v end
  end
 end
 return targets
end
function C.deploy(shot,hit)
 if isClient()or #C.jobs>=C.limit then return false end
 local config=shot.config.cluster;local targets={}
 local points=VSC.SensorPattern.points(hit.ground,config.radius)
 if config.blastRadius then
  -- One terrain impact per group of visual bomblets keeps world work bounded.
  local impacts={};for index=1,#points,4 do impacts[#impacts+1]=points[index]end
  points=impacts
 elseif not shot.soloStream and not shot.serverStream then
  targets=candidates(shot.owner,shot.source,hit.ground,config.radius+config.searchRadius)
 end
 local job={owner=shot.owner,source=shot.source,config=config,points=points,
  targets=targets,soloStream=shot.soloStream,serverStream=shot.serverStream,age=0,index=1,hits={},burst=shot.position}
 C.jobs[#C.jobs+1]=job
 if job.serverStream then VSC.CannonWorld.serverArea(job,points[1],config.searchRadius or config.blastRadius)end
 C.notify(shot.position,config.radius);return true
end
function C.resolve(job,point)
 if isClient()then return true end
 local c=job.config;local from=M.add(point,M.v(0,c.height,0))
 local world=VSC.CannonWorld
 if job.serverStream and not world.area(getCell(),point,c.searchRadius or c.blastRadius,job)then return false end
 local ground=world.trace(from,M.add(point,M.v(0,-c.height,0)),job)
 -- Missing chunks are not targets or ground. Retry briefly, then discard safely.
 if ground and ground.blocked then
  if ground.reason=='unloaded'and isServer()and not job.serverStream and VSCRequestOrdnanceTile then VSCRequestOrdnanceTile(ground.x,ground.z)end
  return false
 end
 if not ground or not ground.position then return true end
 if c.blastRadius then
  if #VSC.BombDamage.jobs>=48 then return false end
  VSC.BombDamage.explode({owner=job.owner,source=job.source,position=ground.position,soloStream=job.soloStream,serverStream=job.serverStream},ground,
   {radius=c.blastRadius,damage=c.damage,ignites=c.ignites})
  return true
 end
 local targets=job.targets
 if job.soloStream or job.serverStream then
  if job.soloStream and not world.area(getCell(),point,c.searchRadius,job)then return false end
  targets=candidates(job.owner,job.source,point,c.searchRadius)
 end
 local selected,best
 for _,v in ipairs(targets)do
  if not v:isRemovedFromWorld()and (job.hits[v]or 0)<c.hitsPerTarget and VSC.Missiles.damageAllowed(job.owner,v)then
   local p=VSC.Cannon.body(v).position;local dx,dz=p.x-point.x,p.z-point.z;local distance=dx*dx+dz*dz
   if distance<c.searchRadius^2 and (not best or distance<best)then
    -- Only surface vehicles: never lock an aircraft high above the search area.
    local roof=M.add(p,M.v(0,.8,0));local start=M.v(roof.x,math.max(from.y,roof.y+1),roof.z)
    local below=VSC.CannonWorld.trace(start,M.add(p,M.v(0,-c.height,0)),job)
    local cover=VSC.CannonWorld.trace(start,roof,job)
    if below and not below.blocked and below.position and p.y-below.position.y>=-1 and p.y-below.position.y<4
     and not cover then selected=v;best=distance end
   end
  end
 end
 if selected then
  job.hits[selected]=(job.hits[selected]or 0)+1
  -- Reuse authoritative PvP/safehouse and part-armour policy, including shields.
  VSC.Missiles.explode({owner=job.owner,source=job.source,position=M.add(VSC.Cannon.body(selected).position,M.v(0,.8,0)),
   soloStream=job.soloStream,serverStream=job.serverStream,
   config={damage=c.damage,blastRadius=2,ignites=false}},selected)
 end
 return true
end
function C.tick()
 if isClient()or #C.jobs==0 then C.at=nil;return end
 local now=getTimestampMs();local dt=C.at and (now-C.at)/1000 or 0;C.at=now
 if isClient()or isGamePaused and isGamePaused()or dt<=0 or dt>.25 then return end
 for _,job in ipairs(C.jobs)do
  job.age=job.age+dt
  if job.serverStream then VSC.CannonWorld.serverArea(job,job.points[job.index],job.config.searchRadius or job.config.blastRadius)end
 end
 local budget=4
 for i=#C.jobs,1,-1 do
  local job=C.jobs[i]
  while budget>0 and job.index<=#job.points and job.age>=job.config.delay+(job.index-1)*.025 do
   budget=budget-1
   if C.resolve(job,job.points[job.index])then job.index=job.index+1;job.waitedAt=nil
   else
    if job.serverStream then
     job.waitedAt=job.waitedAt or job.age
     if job.age-job.waitedAt<=30 then break end
     job.index=#job.points+1;print('[VSC] cluster impact could not load its area')
    elseif job.age>job.config.delay+5 then job.index=job.index+1 else break end
   end
  end
  if job.index>#job.points then
   if job.serverStream then VSC.CannonWorld.release(job)end
   table.remove(C.jobs,i)
  end
 end
end
S.deploy=C.deploy;S.clusterReady=C.ready
Events.OnTick.Add(C.tick)
local function reset()
 for _,job in ipairs(C.jobs)do if job.serverStream then VSC.CannonWorld.release(job)end end
 C.jobs={};C.at=nil
end
Events.OnGameStart.Add(reset)
if Events.OnServerStarted then Events.OnServerStarted.Add(reset)end
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(reset)end
return C
