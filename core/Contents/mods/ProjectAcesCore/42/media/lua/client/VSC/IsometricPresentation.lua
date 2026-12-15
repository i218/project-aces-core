require "VSC/AircraftScan"
require "VSC/CoreEvents"
require "VSC/AircraftSurface"
VSC.IsometricPresentation={held={},cache={}}
local P=VSC.IsometricPresentation
-- B42.22 chunks contain 8x8 squares. Check both the cell lookup and the
-- owning chunk: pooled square objects can survive a streaming-window move.
function P.square(cell,square,x,y,z)
 if not cell or not square or square:getX()~=x or square:getY()~=y or square:getZ()~=z then return nil end
 if cell:getGridSquare(x,y,z)~=square then return nil end
 local chunk=square:getChunk()
 if not chunk or cell:getChunkForGridSquare(x,y,z)~=chunk
  or chunk:getGridSquare(x%8,y%8,z)~=square then return nil end
 return square
end
local function stamp(square)
 return square and {x=square:getX(),y=square:getY(),z=square:getZ()}
end
local function checked(cell,square,at)
 return at and P.square(cell,square,at.x,at.y,at.z)
end
local function loaded(cell,x,y,z)
 return cell and P.square(cell,cell:getGridSquare(x,y,z),x,y,z)
end
function P.validSample(cell,sample)
 return sample and checked(cell,sample.base,sample.baseAt) and checked(cell,sample.light,sample.lightAt)
end
-- NearestWalls also looks up three neighbouring chunks in each cardinal
-- direction. A mismapped neighbour caused the recorded 590/256 audio failure.
-- Validate chunk origin via its own squares; Lua does not expose chunk.wx/wy.
local axes={{1,0},{-1,0},{0,1},{0,-1}}
function P.soundSafe(cell,square)
 local x,y,z=square:getX(),square:getY(),square:getZ()
 local cx,cy=math.floor(x/8),math.floor(y/8)
 for _,axis in ipairs(axes)do
  for distance=1,3 do
   local wx,wy=cx+axis[1]*distance,cy+axis[2]*distance
   local chunk=cell:getChunk(wx,wy)
   if chunk then
    local anchor=chunk:getGridSquare(0,0,z)or chunk:getGridSquare(0,0,0)
    if not anchor or anchor:getChunk()~=chunk or anchor:getX()~=wx*8 or anchor:getY()~=wy*8 then return false end
   end
  end
 end
 return true
end
function P.isometric()
 if VSCIsIsometricView then return VSCIsIsometricView() end
 if not Viewpoint then return true end
 local view=Viewpoint.View
 if not view or not view.next then return false end
 local ok,nextView=pcall(view.next)
 return ok and nextView=="first"
end
local function outdoor(square)
 return square and square:isOutside() and square:getRoom()==nil
end
local function brightness(square,index)
 local sum=0
 for corner=0,3 do
  local packed=square:getVertLight(corner,index)
  if packed<0 then packed=packed+4294967296 end
  for channel=1,3 do
   local rest=math.floor(packed/256)
   sum=sum+packed-rest*256;packed=rest
  end
 end
 return sum
end
-- Bounded loaded-square sampling. No square creation, chunk requests, world
-- lighting edits, or artificial daylight. Cache expiry also refreshes at rest.
function P.sample(vehicle,cell,height,index,now)
 local x,y=math.floor(vehicle:getX()),math.floor(vehicle:getY())
 local saved=P.cache[vehicle]
 if saved and saved.x==x and saved.y==y and saved.index==index
  and now>=saved.at and now-saved.at<250 and P.validSample(cell,saved) then return saved end
 local chunk=cell:getChunkForGridSquare(x,y,0)
 if not chunk then return nil end
 local top=math.min(math.floor(height),chunk:getMaxLevel(),32)
 local base
 for z=top,0,-1 do
  local square=loaded(cell,x,y,z)
  if outdoor(square) then base=square;break end
 end
 if not base then
  for dx=-2,2 do for dy=-2,2 do
   local square=loaded(cell,x+dx,y+dy,0)
   if not base and outdoor(square) then base=square end
  end end
 end
 if not base then return nil end
 local best,score=base,brightness(base,index)
 local level=base:getZ()
 for dx=-2,2 do for dy=-2,2 do
  local square=loaded(cell,x+dx,y+dy,level)
  if outdoor(square) then
   local value=brightness(square,index)
   if value>score then best,score=square,value end
  end
 end end
 if saved and checked(cell,saved.light,saved.lightAt) and saved.light:getZ()==level
  and math.abs(saved.light:getX()-x)<=2 and math.abs(saved.light:getY()-y)<=2
  and cell:getGridSquare(saved.light:getX(),saved.light:getY(),level)==saved.light
  and outdoor(saved.light) and brightness(saved.light,index)>=score*.9 then best=saved.light end
 local result={x=x,y=y,index=index,at=now,base=base,light=best,baseAt=stamp(base),lightAt=stamp(best)}
 P.cache[vehicle]=result
 return result
end
function P.report(err)
 local message=tostring(err)
 if P.error~=message then P.error=message;print("[VSC] isometric presentation: "..message) end
end
function P.releaseFacing()
 local f=P.facing;P.facing=nil
 if f and f.player:getVehicle()==f.vehicle
  and math.abs(f.player:getForwardDirectionX()-f.dx)<.0001
  and math.abs(f.player:getForwardDirectionY()-f.dy)<.0001 then
  f.player:setTargetAndCurrentDirection(f.x,f.y)
 end
end
local function finite(n)return type(n)=='number'and n==n and math.abs(n)<math.huge end
function P.face()
 local player=getPlayer();local vehicle=player and player:getVehicle()
 local sample=vehicle and P.cache[vehicle]
 if not player or player:isDead() or player:isAiming() or not P.isometric()
  or not P.validSample(getCell(),sample) then P.releaseFacing();return end
 P.origin=P.origin or Vector3f.new();P.nose=P.nose or Vector3f.new()
 local index=player:getPlayerNum();local origin=vehicle:getWorldPos(0,0,0,P.origin)
 local nose=vehicle:getWorldPos(0,0,1,P.nose)
 local fx,fy=nose:x()-origin:x(),nose:y()-origin:y();local length=math.sqrt(fx*fx+fy*fy)
 if length<.0001 then P.releaseFacing();return end
 local level=origin:z()
 local overlay=VSC.IsometricOverlay
 if overlay and overlay.active and overlay.vehicle==vehicle and VSC.IsometricOcclusion then
  level=VSC.IsometricOcclusion.presentationHeight(level*2.44949)/2.44949
 end
 local sx,sy=isoToScreenX(index,vehicle:getX(),vehicle:getY(),level),isoToScreenY(index,vehicle:getX(),vehicle:getY(),level)
 local gx,gy=screenToIsoX(index,sx,sy,0),screenToIsoY(index,sx,sy,0)
 if not finite(gx) or not finite(gy) then P.releaseFacing();return end
 local dx,dy=gx+6*fx/length-player:getX(),gy+6*fy/length-player:getY()
 local distance=math.sqrt(dx*dx+dy*dy)
 if not finite(distance) or distance<.5 then P.releaseFacing();return end
 if not P.facing or P.facing.player~=player or P.facing.vehicle~=vehicle then
  P.releaseFacing()
  P.facing={player=player,vehicle=vehicle,x=player:getForwardDirectionX(),y=player:getForwardDirectionY()}
 end
 P.facing.dx,P.facing.dy=dx/distance,dy/distance
 player:setTargetAndCurrentDirection(P.facing.dx,P.facing.dy)
end
function P.restore()
 local pending=P.held;P.held={}
 for _,entry in ipairs(pending) do
  local ok,err=pcall(function()
   -- A character that exited owns its new location; never transplant an old
   -- roof square onto it after an exit/death/network update.
   if not entry.player or entry.object:getVehicle()==entry.vehicle
    or entry.player=="standing" and not entry.object:getVehicle() then
    entry.object:setZ(entry.z)
    local cell=getCell()
    local square=checked(cell,entry.square,entry.squareAt)
    if math.floor(entry.object:getX())~=entry.x or math.floor(entry.object:getY())~=entry.y then square=nil end
    -- Re-resolve the original location, never the recycled object's new one.
    if not square then square=loaded(cell,math.floor(entry.object:getX()),math.floor(entry.object:getY()),math.floor(entry.z)) end
    entry.object:setCurrent(square)
   end
  end)
  if not ok then P.held[#P.held+1]=entry;P.report(err) end
 end
 return #P.held==0
end
local function borrow(object,vehicle,square,z,player)
 -- Record before either write, allowing a failed setter to unwind too.
 local original=object:getCurrentSquare()
 P.held[#P.held+1]={object=object,vehicle=vehicle,square=original,squareAt=stamp(original),
  borrowed=square,borrowedAt=stamp(square),x=math.floor(object:getX()),y=math.floor(object:getY()),z=object:getZ(),player=player}
 object:setZ(z);object:setCurrent(square)
end
function P.prepare()
 if not P.restore() then return end
 if isServer() or not P.isometric() then P.cache={};return end
 local viewer=getPlayer();local cell=getCell()
 if not viewer or viewer:isDead() or not cell then P.cache={};return end
 local index=viewer:getPlayerNum();local now=getTimestampMs();local live={}
 P.temp=P.temp or Vector3f.new()
 for _,vehicle in ipairs(VSC.AircraftScan.list()) do
  local systems=VSC.AircraftSystems.get(vehicle)
  if systems and (systems.pilotVisibility or systems.isometric) and not vehicle:isRemovedFromWorld() then
   local height=vehicle:getWorldPos(0,0,0,P.temp):z()
   local own=viewer:getVehicle()==vehicle
   local definition=VSC.Registry and VSC.Registry.get(vehicle)
   local roof=not own and VSC.AircraftSurface.supported(viewer,vehicle,definition)
   if roof then
    local sample=P.sample(vehicle,cell,roof,index,now)
    if P.validSample(cell,sample) then
     borrow(viewer,vehicle,sample.base,roof,"standing")
    end
   end
   local runtime=VSC.Runtime
   local grounded=own and runtime and runtime.vehicleId==vehicle:getId() and runtime.body and runtime.body.grounded
   if height==height and height<math.huge and height-vehicle:getZ()>1 and not grounded then
    live[vehicle]=true
    local sample=P.sample(vehicle,cell,height,index,now)
    if P.validSample(cell,sample) then
     -- Java already supplies outdoor model ambient and tracks actual draws.
     -- Lua-only native rendering borrows a light square and shadow floor.
     if not VSCRegisterAircraftRender or (VSC.CockpitDebug and VSC.CockpitDebug.luaPresentation) then borrow(vehicle,vehicle,sample.light,own and 0 or vehicle:getZ(),false) end
     if own and height>sample.base:getZ()+1 then
      -- A null listener square makes stock wall acoustics return its documented
      -- open-air value (127), without muting sound or changing world/physics.
      local listener=P.soundSafe(cell,sample.base)and sample.base or nil
      borrow(viewer,vehicle,listener,sample.base:getZ(),true)
     end
    end
   end
  end
 end
 for vehicle in pairs(P.cache) do if not live[vehicle] then P.cache[vehicle]=nil end end
end
function P.update()
 local ok,err=pcall(P.prepare)
 if not ok then P.restore();P.cache={};P.report(err) end
 local faceOk,faceError=pcall(P.face)
 if not faceOk then P.releaseFacing();P.report(faceError) end
end
function P.reset()P.restore();P.releaseFacing();P.cache={} end
function P.beforeWorld()
 -- Paused frames have no OnTick to repin. Retain only while the same living
 -- local occupant and isometric view still own this presentation.
 local viewer=getPlayer()
 if P.facing and (not viewer or viewer:isDead() or viewer:isAiming() or not P.isometric()
  or viewer:getVehicle()~=P.facing.vehicle) then P.releaseFacing() end
 if isGamePaused() and P.isometric() and viewer and not viewer:isDead() then
  local retained=true
  for _,entry in ipairs(P.held) do
   if entry.vehicle:isRemovedFromWorld() or entry.player and entry.player~="standing" and viewer:getVehicle()~=entry.vehicle
    or entry.player=="standing" and viewer:getVehicle()~=nil
    or entry.borrowed and not checked(getCell(),entry.borrowed,entry.borrowedAt) then retained=false end
   if entry.player and entry.borrowed and checked(getCell(),entry.borrowed,entry.borrowedAt)
    and not P.soundSafe(getCell(),entry.borrowed) then
    entry.object:setCurrent(nil);entry.borrowed=nil;entry.borrowedAt=nil
   end
  end
  if retained then return end
 end
 P.restore()
end
function P.draw()
 if isServer() or not P.isometric() then return end
 local viewer=getPlayer();if not viewer or viewer:isDead() then return end
 local index=viewer:getPlayerNum();local overlay=VSC.IsometricOverlay
 for _,vehicle in ipairs(VSC.AircraftScan.list()) do
  local systems=VSC.AircraftSystems.get(vehicle)
  local sample=P.cache[vehicle]
   if not P.validSample(getCell(),sample) then sample=nil;P.cache[vehicle]=nil end
  if systems and (systems.pilotVisibility or systems.isometric) and not vehicle:isRemovedFromWorld()
   and not (sample and VSCRegisterAircraftRender and not (VSC.CockpitDebug and VSC.CockpitDebug.luaPresentation)) then
   local own=viewer:getVehicle()==vehicle
   local square=sample and sample.base or vehicle:getCurrentSquare()
   square=checked(getCell(),square,stamp(square))
   if square and (own or square:isCouldSee(index)) then
    local replaced=overlay and overlay.active and overlay.vehicle==vehicle
    local light=(sample and sample.light or square):getLightInfo(index)
    if sample and not replaced and not vehicle:isOnScreen() then
     vehicle:render(vehicle:getX(),vehicle:getY(),vehicle:getZ(),light,true,false,nil)
    end
    for seat=0,vehicle:getMaxPassengers()-1 do
     local character=vehicle:getCharacter(seat)
     if character and vehicle:showPassenger(seat) and not character:isOnScreen() then
      character:render(character:getX(),character:getY(),character:getZ(),light,true,false,nil)
     end
    end
   end
  end
 end
end
Events.OnTickEvenPaused.Add(P.beforeWorld)
Events.OnPostRender.Add(function()
 local ok,err=pcall(P.draw)
 if not ok then P.report(err) end
end)
-- Register after aircraft/controller loading. Borrowed coordinates must never
-- enter our own physics callbacks; restore before the next world update.
Events.OnGameStart.Add(function()
 P.reset()
 if not P.registered then
  VSC.CoreEvents.add('OnTick','VSC/IsometricPresentation',P.update)
  P.registered=true
 end
end)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(P.reset) end
if Events.OnDisconnect then Events.OnDisconnect.Add(P.reset) end
if Events.OnPlayerDeath then Events.OnPlayerDeath.Add(P.reset) end
return P
