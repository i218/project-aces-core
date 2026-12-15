require "VSC/Weapons/Ballistics"
VSC.CannonWorld={}
local W,B,M=VSC.CannonWorld,VSC.Ballistics,VSC.Math
function W.solo()
 return VSCOrdnanceChunk~=nil and not isClient()and not isServer()
end
function W.server()
 return VSCServerBombCorridor~=nil and VSCServerBombImpactArea~=nil and VSCReleaseServerBombArea~=nil and isServer()
end
function W.serverLease(job)
 if not job.serverLease then
  W.nextLease=(W.nextLease or 0)%2147483646+1
  job.serverLease=W.nextLease
 end
 return job.serverLease
end
function W.release(job)
 if job.serverLease then
  VSCReleaseServerBombArea(job.serverLease);job.serverLease=nil
 end
end
function W.serverCorridor(job,a,b,margin)
 if W.aboveGeometry(a,b,margin)then W.release(job);return end
 VSCServerBombCorridor(W.serverLease(job),a.x,a.z,b.x,b.z)
end
function W.serverArea(job,point,radius)
 VSCServerBombImpactArea(W.serverLease(job),point.x,point.z,radius)
end
function W.chunk(cell,x,z,stream)
 local chunk=cell:getChunkForGridSquare(x,z,0)
 if not chunk and stream then chunk=VSCOrdnanceChunk(x,z,true)end
 return chunk
end
function W.square(cell,x,z,y,stream)
 local square=cell:getGridSquare(x,z,y)
 if not square and stream then
  local chunk=VSCOrdnanceChunk(x,z,false)
  if chunk and y>=chunk:getMinLevel()and y<=chunk:getMaxLevel()then square=chunk:getGridSquare(x%8,z%8,y)end
 end
 return square
end
function W.aboveGeometry(a,b,margin)
 local maxLevel=IsoCell and IsoCell.getMaxHeight and IsoCell.getMaxHeight()or 64
 -- The trace includes trunks rooted below the current storey.
 return math.min(a.y,b.y)>(maxLevel+6)*B.scale+(margin or 0)
end
function W.corridor(a,b,margin)
 if W.aboveGeometry(a,b,margin)then return true end
 local cell=getCell();if not cell then return false end
 local x,z=math.floor(a.x/8)*8,math.floor(a.z/8)*8
 local endX,endZ=math.floor(b.x/8)*8,math.floor(b.z/8)*8
 local ready=true
 B.walk(M.v(a.x/8,0,a.z/8),M.v(b.x/8,0,b.z/8),function(cx,_,cz)
  if not W.chunk(cell,cx*8,cz*8,true)then ready=false end
 end)
 -- Include exact endpoints on an 8-square boundary.
 return W.chunk(cell,x,z,true)and W.chunk(cell,endX,endZ,true)and ready or false
end
function W.area(cell,point,radius,job)
 if job and job.serverStream then W.serverArea(job,point,radius)end
 local ready=true;local meta=getWorld():getMetaGrid()
 for x=math.floor((point.x-radius)/8),math.floor((point.x+radius)/8)do
  for z=math.floor((point.z-radius)/8),math.floor((point.z+radius)/8)do
   local dx=M.clamp(point.x,x*8,x*8+8)-point.x
   local dz=M.clamp(point.z,z*8,z*8+8)-point.z
   if dx*dx+dz*dz<radius*radius and meta:isValidChunk(x,z)
    and not W.chunk(cell,x*8,z*8,not job or job.soloStream)then ready=false end
  end
 end
 return ready
end
function W.trace(a,b,shot)
 local cell=getCell();if not cell then return {blocked=true}end
 local stream=shot and shot.soloStream==true and W.solo()
 local forecast=stream or shot and shot.serverStream and W.server()
 local cluster=forecast and shot.config and shot.config.cluster
 if forecast and W.aboveGeometry(a,b,cluster and cluster.height)then return end
 local function cube(square,x,y,z,t0,t1)
  local best;local objects=square:getObjects();local floor=y*B.scale
  local function test(object,face,lo,hi)
   local target=shot and shot.guide and shot.guide.point
   -- Only the designated ground-level column gets the foundation hit rule.
   if target and (face=='floor'or face=='solid')and y>0 and x==math.floor(target.x)and z==math.floor(target.z)then return end
   local t=B.box(a,b,lo,hi)
   local priority=(instanceof(object,"IsoDoor")or instanceof(object,"IsoWindow"))and 2 or 1
   if t and t>=t0-1e-8 and t<=t1+1e-8 and (not best or t<best.t-1e-8 or math.abs(t-best.t)<1e-8 and priority>best.priority)then
    best={t=t,priority=priority,object=object,face=face,position=M.add(a,M.scale(M.sub(b,a),t))}
   end
  end
  for i=0,objects:size()-1 do
   local o=objects:get(i);local p=o:getProperties()
   local open=(instanceof(o,'IsoDoor') or instanceof(o,'IsoWindow') or instanceof(o,'IsoThumpable')) and o:IsOpen()
   local smashed=instanceof(o,'IsoWindow') and o:isSmashed()
   if instanceof(o,'IsoTree') then
    local radius=.2+math.min(6,math.max(1,o:getSize()))*.025
    test(o,'tree',M.v(x+.5-radius,floor,z+.5-radius),M.v(x+.5+radius,floor+math.max(2,o:getSize())*B.scale,z+.5+radius))
   elseif p and not open and not smashed then
    if p:has(IsoFlagType.collideN) or p:has(IsoFlagType.cutN)then test(o,'N',M.v(x,floor,z-.002),M.v(x+1,floor+B.scale,z+.002))end
    if p:has(IsoFlagType.collideW) or p:has(IsoFlagType.cutW)then test(o,'W',M.v(x-.002,floor,z),M.v(x+.002,floor+B.scale,z+1))end
    if p:has(IsoFlagType.solidfloor)then test(o,'floor',M.v(x,floor-.002,z),M.v(x+1,floor+.002,z+1))end
    if p:has(IsoFlagType.solid)then test(o,'solid',M.v(x,floor,z),M.v(x+1,floor+B.scale,z+1))end
   end
  end
  local movers=square:getMovingObjects()
  for i=0,movers:size()-1 do
   local o=movers:get(i)
   -- PvP needs a separate damage policy; a cannon does not bypass it.
   if instanceof(o,'IsoZombie') and not o:isDead() then
    local h=o:isOnFloor() and .45 or 1.75
    test(o,'zombie',M.v(o:getX()-.32,o:getZ()*B.scale,o:getY()-.32),M.v(o:getX()+.32,o:getZ()*B.scale+h,o:getY()+.32))
   end
  end
  return best
 end
 return B.walk(a,b,function(x,y,z,t0,t1)
  local chunk=W.chunk(cell,x,z,stream)
  if not chunk then return {blocked=true,reason='unloaded',x=x,z=z}end
  local min,max=chunk:getMinLevel(),chunk:getMaxLevel()
  if y<min then return {blocked=true,reason='below-world'}end
  local best
  -- Include neighbouring owners of a shared wall/floor, in both travel directions.
  for _,offset in ipairs({{0,0,0},{1,0,0},{0,0,1},{0,1,0}})do
   local xx,yy,zz=x+offset[1],y+offset[2],z+offset[3]
   if yy<=max and yy>=min then
    local s=W.square(cell,xx,zz,yy,stream)
    local hit=s and cube(s,xx,yy,zz,t0,t1)
    if hit and (not best or hit.t<best.t)then best=hit end
   end
  end
  -- A tree belongs to its ground square; its trunk can extend above that square's storey.
  for level=math.max(min,y-6),math.min(max,y-1) do
   local square=W.square(cell,x,z,level,stream)
   if square then
    local objects=square:getObjects()
    for i=0,objects:size()-1 do
     local tree=objects:get(i)
     if instanceof(tree,'IsoTree') then
      local radius=.2+math.min(6,math.max(1,tree:getSize()))*.025
      local t=B.box(a,b,M.v(x+.5-radius,level*B.scale,z+.5-radius),M.v(x+.5+radius,level*B.scale+math.max(2,tree:getSize())*B.scale,z+.5+radius))
      if t and t>=t0-1e-8 and t<=t1+1e-8 and (not best or t<best.t) then best={t=t,object=tree,face='tree',position=M.add(a,M.scale(M.sub(b,a),t))} end
     end
    end
   end
  end
  return best
 end)
end
return W
