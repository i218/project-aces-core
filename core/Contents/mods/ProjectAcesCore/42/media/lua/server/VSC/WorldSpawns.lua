-- Server/SP-only, persistent one-time placements; map replacements use semantic zones.
VSC=VSC or {};VSC.WorldSpawns=VSC.WorldSpawns or {sites={},pending={}}
local W=VSC.WorldSpawns
if isClient()then return W end
if W.loaded then return W end
W.loaded=true
require 'VSC/WorldSpawnZones'
require 'VSC/AircraftStorage'
local ticking=false
local listening=false
local creating={}
local buckets={}
local function ledger()return ModData.getOrCreate('VSCWorldSpawns')end
local function placement(id)
 local states=ledger();local saved=states[id]
 -- Native creation can return a rejected object with ID -1. Such a marker
 -- never represented a placed vehicle; valid removed/moved vehicles stay done.
 if type(saved)=='table'and (saved.status=='spawned'or saved.status=='migrated')and type(saved.vehicleId)=='number'and saved.vehicleId<0 then
  states[id]=nil;print('[VSC] discarded failed spawn marker '..id);return nil
 end
 return saved
end
function W.completed(id)return placement(id)~=nil end
-- Opt-in profiles keep one durable marker per semantic site instead of one
-- global marker. Adopt a known old placement so upgrading cannot refill it.
function W.zoneCompleted(profile,id,zone)
 local states=ledger()
 if W.completed(id)then return true end
 local old=placement(profile.id)
 if profile.fallback.multiple and old and type(old.x)=='number'and type(old.y)=='number'
  and zone:contains(old.x,old.y,old.z or 0)then
  states[id]={status='migrated',vehicleId=old.vehicleId,x=old.x,y=old.y,z=old.z or 0}
  return true
 end
 return false
end
local function close(a,b)return math.abs(a-b)end
function W.try(site)
 local states=ledger();if W.completed(site.id)then return true end
 if creating[site.id]then return false end
 if site.mapGuard and not site.zone and not VSC.WorldSpawnZones.preferred(site)then return false end
 local cell=getCell();if not cell then return false end
 local square=cell:getGridSquare(site.x,site.y,site.z);if not square then return false end
 local room=site.indoor and square:getRoom() or nil
 if site.indoor and not room then return false end
 local storage=site.storage
 if storage and not VSC.AircraftStorage.presentation(site.script,storage) then return false end
 local vehicles=cell:getVehicles()
 local iterator=vehicles:iterator()
 while iterator:hasNext()do local v=iterator:next()
  if v:getScriptName()==site.script and close(v:getZ(),site.z)<.5 and close(v:getX(),site.x)<site.halfWidth+3 and close(v:getY(),site.y)<site.halfLength+3 then
   states[site.id]={status='present',vehicleId=v:getId(),x=v:getX(),y=v:getY(),z=v:getZ()};return true
  end
 end
 -- The complete footprint must be loaded and free of solid obstacles/open water.
 for x=site.x-site.halfWidth,site.x+site.halfWidth do for y=site.y-site.halfLength,site.y+site.halfLength do
  local sq=cell:getGridSquare(x,y,site.z)
  if not sq or not sq:TreatAsSolidFloor()or sq:isSolid()or sq:isSolidTrans()or sq:getProperties():has(IsoFlagType.water)then return false end
  if site.indoor then
   if sq:getRoom()~=room then return false end
  elseif not sq:isOutside()or sq:getRoom()then return false end
  if site.zone and not site.zone:contains(x,y,site.z)then return false end
  local props=sq:getProperties()
  if props:has(IsoFlagType.collideN)or props:has(IsoFlagType.collideW)then return false end
  local objects=sq:getObjects()
  for i=0,objects:size()-1 do if instanceof(objects:get(i),'IsoTree')then return false end end
  local moving=sq:getMovingObjects()
  for i=0,moving:size()-1 do local o=moving:get(i);if instanceof(o,'IsoPlayer')or instanceof(o,'IsoZombie')then return false end end
 end end
 iterator=vehicles:iterator()
 while iterator:hasNext()do local v=iterator:next()
  if close(v:getZ(),site.z)<.5 and close(v:getX(),site.x)<site.halfWidth+8 and close(v:getY(),site.y)<site.halfLength+8 then return false end
 end
 -- Reserve before native creation: part callbacks/grid loading may re-enter this function.
 creating[site.id]=true
 local ok,v
 if storage then
  ok,v=VSC.AircraftStorage.spawn(site.script,storage,addVehicleDebug,site.script,IsoDirections[site.direction],site.skin,square)
 else
  ok,v=pcall(addVehicleDebug,site.script,IsoDirections[site.direction],site.skin,square)
 end
 creating[site.id]=nil
 if ok and v and v:getId()>=0 and v:getSquare()==square then
  site.lastError=nil;states[site.id]={status='spawned',vehicleId=v:getId(),x=site.x,y=site.y,z=site.z,zone=site.zone and site.zone:getName()or nil}
  if storage then VSC.AircraftStorage.initialize(v,storage)end
  print('[VSC] placed '..site.id..' at '..site.x..','..site.y);return true
 end
 states[site.id]=nil
 local reason=not ok and tostring(v)or v and 'native object was not placed (ID/square)'or 'native creation returned nil'
 if site.lastError~=reason then site.lastError=reason;print('[VSC] fixed spawn failed '..site.id..': '..reason)end
 return false
end
function W.tick()
 if isGamePaused and isGamePaused()then return end
 local now=getTimestampMs()
 if VSC.WorldSpawnZones then VSC.WorldSpawnZones.tick(W)end
 for id,entry in pairs(W.pending)do
  if not entry.at or now>=entry.at or entry.at-now>1000 then
   entry.at=now+(entry.site.zone and 500 or 100);entry.attempts=entry.attempts+1
   if W.try(entry.site)or entry.attempts>=(entry.site.zone and 24 or 120)then W.pending[id]=nil end
  end
 end
 local pending=false;for _ in pairs(W.pending)do pending=true;break end
 if not pending and not(VSC.WorldSpawnZones and VSC.WorldSpawnZones.pending())then Events.OnTick.Remove(W.tick);ticking=false end
end
function W.wake()if not ticking then Events.OnTick.Add(W.tick);ticking=true end end
function W.queue(site)
 if W.completed(site.id)then return false end
 local key=site.queueKey or site.id
 if not W.pending[key]then
  if site.zone then local count=0;for _ in pairs(W.pending)do count=count+1 end;if count>=8 then return false end end
  W.pending[key]={site=site,attempts=0}
 end
 W.wake();return true
end
function W.register(site)
 assert(type(site.id)=='string'and type(site.script)=='string'and site.direction and IsoDirections[site.direction],'Invalid fixed spawn identity')
 for _,key in ipairs({'x','y','z','halfWidth','halfLength'})do assert(type(site[key])=='number'and site[key]==math.floor(site[key]),'Invalid fixed spawn '..key)end
 assert(site.halfWidth>=0 and site.halfWidth<=20 and site.halfLength>=0 and site.halfLength<=30 and site.z>=0,'Invalid fixed spawn bounds')
 if site.fallback then
  assert(site.fallback.onlyWithoutBaseWorld==nil or type(site.fallback.onlyWithoutBaseWorld)=='boolean','Invalid base-world fallback policy')
  assert(site.fallback.multiple==nil or type(site.fallback.multiple)=='boolean','Invalid multi-site policy')
  assert(type(site.fallback.zoneNames)=='table'and #site.fallback.zoneNames>0 and #site.fallback.zoneNames<=32,'Missing fallback zone selectors')
  for _,name in ipairs(site.fallback.zoneNames)do assert(type(name)=='string'and #name>0 and #name<=64,'Invalid fallback zone selector')end
 end
 if site.mapGuard then assert(type(site.mapGuard.directory)=='string'and #site.mapGuard.directory>0 and not site.mapGuard.directory:find('[/\\]'),'Invalid preferred map directory')end
 W.sites[site.id]=site
 for x=math.floor((site.x-site.halfWidth)/32),math.floor((site.x+site.halfWidth)/32)do for y=math.floor((site.y-site.halfLength)/32),math.floor((site.y+site.halfLength)/32)do
  local key=x..":"..y;local bucket=buckets[key]or {};buckets[key]=bucket;bucket[site.id]=site
 end end
 if not listening then
  Events.LoadGridsquare.Add(W.square);Events.OnGameStart.Add(W.start);Events.OnServerStarted.Add(W.start);listening=true
 end
end
function W.start()
 if ticking then Events.OnTick.Remove(W.tick);ticking=false end
 W.pending={}
 if VSC.WorldSpawnZones then VSC.WorldSpawnZones.start(W)end
 for _,site in pairs(W.sites)do
  if not W.completed(site.id)and(not site.mapGuard or VSC.WorldSpawnZones.preferred(site))and getCell()and getCell():getGridSquare(site.x,site.y,site.z)then W.queue(site)end
 end
end
function W.square(square)
 local x,y,z=square:getX(),square:getY(),square:getZ()
 local bucket=buckets[math.floor(x/32)..":"..math.floor(y/32)]
 if bucket then
  for _,site in pairs(bucket)do
   if z==site.z and close(x,site.x)<=site.halfWidth and close(y,site.y)<=site.halfLength and not W.completed(site.id)and(not site.mapGuard or VSC.WorldSpawnZones.preferred(site))then W.queue(site)end
  end
 end
 if VSC.WorldSpawnZones then VSC.WorldSpawnZones.square(W,square)end
end
return W
