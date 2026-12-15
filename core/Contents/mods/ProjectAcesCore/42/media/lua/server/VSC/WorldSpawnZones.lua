-- Map-aware placement policy. Metadata queries are local and bounded; never load terrain.
VSC=VSC or {};VSC.WorldSpawnZones={}
local Z=VSC.WorldSpawnZones
local function each(list,fn)
 if not list then return end
 for i=0,list:size()-1 do fn(list:get(i))end
end
function Z.reset()
 Z.guards={};Z.worlds={};Z.cache={};Z.order={};Z.recent={};Z.recentOrder={};Z.probes={};Z.probeIndex=1
end
Z.reset()
function Z.hasBaseWorld(site)
 if not site.mapGuard or not getLotDirectories then return nil end
 local directory=site.mapGuard.directory
 if Z.worlds[directory]~=nil then return Z.worlds[directory]end
 local ok,present=pcall(function()
  local found=false;each(getLotDirectories(),function(name)if name==directory then found=true end end);return found
 end)
 if not ok then return nil end
 Z.worlds[directory]=present;return present
end
function Z.allowZones(site)
 if not site.fallback then return false end
 -- An additive map (including remote vehicle interiors) is still Knox.
 -- Unknown world provenance cannot authorize military-zone placement.
 if site.fallback.onlyWithoutBaseWorld then return Z.hasBaseWorld(site)==false end
 return true
end
function Z.preferred(site)
 if not site.mapGuard then return true end
 local saved=Z.guards[site.id];if saved~=nil then return saved end
 -- Unknown provenance disables a fixed location; it never authorizes a spawn.
 local ok,result=pcall(function()
  if not getLotDirectories or not getActivatedMods or not getMapFoldersForMod or not getModInfo or not fileExists then return false end
  local active={};each(getLotDirectories(),function(name)active[name]=true end)
  if not active[site.mapGuard.directory]then return false end
  local cells={}
  for x=math.floor((site.x-site.halfWidth)/256),math.floor((site.x+site.halfWidth)/256)do
   for y=math.floor((site.y-site.halfLength)/256),math.floor((site.y+site.halfLength)/256)do cells[#cells+1]=x..'_'..y..'.lotheader' end
  end
  for _,cell in ipairs(cells)do if not fileExists('media/maps/'..site.mapGuard.directory..'/'..cell)then return false end end
  local replaced=false
  each(getActivatedMods(),function(id)
   if replaced then return end
   local info=getModInfo(id);if not info then return end
   local folders={[site.mapGuard.directory]=true}
   each(getMapFoldersForMod(id),function(folder)if active[folder]then folders[folder]=true end end)
   local dirs={};for _,dir in ipairs({info:getCommonDir()or '',info:getVersionDir()or '',info:getDir()or ''})do if dir~=''then dirs[dir]=true end end
   for folder in pairs(folders)do for dir in pairs(dirs)do for _,cell in ipairs(cells)do
    local base=dir..'/media/maps/'..folder..'/'
    local key=cell:gsub('%.lotheader$','')
    -- Raw overrides can replace base-map assets without adding a map.info.
    if fileExists(base..cell)or fileExists(base..'world_'..key..'.lotpack')or fileExists(base..'chunkdata_'..key..'.bin')then replaced=true;return end
   end end end
  end)
  return not replaced
 end)
 if not ok then print('[VSC] spawn map provenance unavailable: '..tostring(result))end
 result=ok and result==true;Z.guards[site.id]=result
 print('[VSC] spawn policy '..site.id..': '..(result and 'preferred map verified' or 'preferred location disabled'))
 return result
end
function Z.matches(zone,profile)
 if zone:getZ()~=0 or zone:getType()~='ZombiesType' then return false end
 local name=(zone:getName()or ''):lower()
 -- Accept a namespace, not arbitrary substrings such as ArmySurplus shops.
 local tag=name:match('([^_:/%.%-]+)$')or name
 for _,wanted in ipairs(profile.fallback.zoneNames)do if tag==wanted:lower()then return true end end
 return false
end
local function profiles(W)
 local result={}
 for _,site in pairs(W.sites)do
  if Z.allowZones(site) and (site.fallback.multiple or not W.completed(site.id)and not Z.preferred(site))then result[#result+1]=site end
 end
 return result
end
local function zones(x,y)
 local bx,by=math.floor(x/32),math.floor(y/32);local key=bx..':'..by
 if Z.cache[key]then return Z.cache[key]end
 local result={};local world=getWorld and getWorld();local grid=world and world:getMetaGrid()
 if not grid then return result end
 each(grid:getZonesIntersecting(bx*32,by*32,0,32,32),function(zone)result[#result+1]=zone end)
 if #Z.order>=256 then Z.cache[table.remove(Z.order,1)]=nil end
 Z.cache[key]=result;Z.order[#Z.order+1]=key;return result
end
function Z.square(W,square)
 if not square or square:getZ()~=0 then return end
 local enabled=profiles(W);if #enabled==0 then return end
 local x,y=square:getX(),square:getY();local now=getTimestampMs()
 for _,zone in ipairs(zones(x,y))do for _,profile in ipairs(enabled)do
  if Z.matches(zone,profile)and zone:contains(x,y,0)then
   -- Map geometry gives a stable identity across save/load and zone object reuse.
   -- Equal-area aliases share the marker; individual candidate squares do not.
   local id=profile.fallback.multiple and profile.id..'/zone/'..zone:getX()..':'..zone:getY()..':'..zone:getWidth()..':'..zone:getHeight()or profile.id
   if not W.zoneCompleted(profile,id,zone)then
   local w=profile.fallback.halfWidth or profile.halfWidth
   local h=profile.fallback.halfLength or profile.halfLength
   local minX,maxX=zone:getX()+w,zone:getX()+zone:getWidth()-1-w
   local minY,maxY=zone:getY()+h,zone:getY()+zone:getHeight()-1-h
   if minX<=maxX and minY<=maxY then
    local step=math.max(16,2*math.max(w,h)+4)
    local cx=math.min(maxX,minX+math.floor((x-minX)/step+.5)*step);cx=math.max(minX,cx)
    local cy=math.min(maxY,minY+math.floor((y-minY)/step+.5)*step);cy=math.max(minY,cy)
    local key=id..'@'..cx..':'..cy
    local at=Z.recent[key]
    if not at or now<at-30000 or now>=at then
     local candidate={};for k,v in pairs(profile)do candidate[k]=v end
     candidate.id=id;candidate.x=cx;candidate.y=cy;candidate.zone=zone;candidate.queueKey=key
     -- Military-zone candidates use open ground even when the Knox preset is stored indoors.
     candidate.indoor=nil;candidate.storage=nil
     candidate.halfWidth=w;candidate.halfLength=h
     if W.queue(candidate)then
      if #Z.recentOrder>=128 then Z.recent[table.remove(Z.recentOrder,1)]=nil end
      Z.recent[key]=now+30000;Z.recentOrder[#Z.recentOrder+1]=key
     end
    end
   end
   end
  end
 end end
end
function Z.start(W)
 Z.reset();if #profiles(W)==0 then return end
 local seen={}
 local function player(p)
  if not p then return end
  local x,y=math.floor(p:getX()/32)*32,math.floor(p:getY()/32)*32
  local key=x..':'..y;if seen[key]then return end;seen[key]=true
  for dx=-96,96,32 do for dy=-96,96,32 do Z.probes[#Z.probes+1]={x+dx,y+dy}end end
 end
 if getOnlinePlayers then each(getOnlinePlayers(),player)end
 if getSpecificPlayer then for i=0,3 do player(getSpecificPlayer(i))end end
 if #Z.probes>0 then W.wake()end
end
function Z.tick(W)
 if #profiles(W)==0 then Z.probes={};Z.probeIndex=1;return end
 local cell=getCell();if not cell then Z.probes={};return end
 for i=1,4 do
  local p=Z.probes[Z.probeIndex];if not p then Z.probes={};Z.probeIndex=1;return end
  Z.probeIndex=Z.probeIndex+1
  local square=cell:getGridSquare(p[1],p[2],0);if square then Z.square(W,square)end
 end
end
function Z.pending()return #Z.probes>0 end
return Z
