require "VSC/Math"
VSC.AircraftSurface={cache=setmetatable({},{__mode="k"}),bounds=setmetatable({},{__mode="k"})}
local S=VSC.AircraftSurface
local function point(v,x,y,z)
 local p=v:getWorldPos(x,y,z,Vector3f.new());return {p:x(),p:y(),p:z()}
end
local function mesh(v,source,origin,basis)
 local bins={}
 for i=1,#source,9 do
  local t={};local xmin,ymin,xmax,ymax=math.huge,math.huge,-math.huge,-math.huge
  for j=0,2 do
   local x,y,z=source[i+j*3],source[i+j*3+1],source[i+j*3+2]
   local p={}
   for k=1,3 do p[k]=origin[k]+x*basis[1][k]+y*basis[2][k]+z*basis[3][k] end
   t[#t+1]=p;xmin=math.min(xmin,p[1]);xmax=math.max(xmax,p[1]);ymin=math.min(ymin,p[2]);ymax=math.max(ymax,p[2])
  end
  for x=math.floor(xmin),math.floor(xmax) do for y=math.floor(ymin),math.floor(ymax) do
   local key=x..":"..y;bins[key]=bins[key] or {};bins[key][#bins[key]+1]=t
  end end
 end
 return bins
end
local function hit(bins,x,y)
 local top
 for _,t in ipairs(bins[math.floor(x)..":"..math.floor(y)] or {}) do
  local a,b,c=t[1],t[2],t[3]
  local den=(b[2]-c[2])*(a[1]-c[1])+(c[1]-b[1])*(a[2]-c[2])
  if math.abs(den)>1e-7 then
   local u=((b[2]-c[2])*(x-c[1])+(c[1]-b[1])*(y-c[2]))/den
   local w=((c[2]-a[2])*(x-c[1])+(a[1]-c[1])*(y-c[2]))/den
   if u>=-.0001 and w>=-.0001 and u+w<=1.0001 then
    local z=u*a[3]+w*b[3]+(1-u-w)*c[3];top=top and math.max(top,z) or z
   end
  end
 end
 return top
end
function S.height(v,d,x,y,feet)
 if not d or not d.walkSurfaces or (v:getX()-x)^2+(v:getY()-y)^2>144 then return end
 local o=point(v,0,0,0);local basis={point(v,1,0,0),point(v,0,1,0),point(v,0,0,1)}
 for _,p in ipairs(basis) do
  for k=1,3 do p[k]=p[k]-o[k] end
  -- getWorldPos gives the origin in floors but the rotated local offset in metres.
  p[3]=p[3]/d.physics.heightScale
 end
 if basis[2][3]*d.physics.heightScale<.7 then return end
 -- Remote MP transforms may retain their old X/Y while network coordinates move.
 o[1]=v:getX();o[2]=v:getY()
 if feet then
  local source=d.walkSurfaces;local bounds=S.bounds[source]
  if not bounds then
   bounds={{math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}}
   for i,n in ipairs(source.triangles) do local k=(i-1)%3+1;bounds[1][k]=math.min(bounds[1][k],n);bounds[2][k]=math.max(bounds[2][k],n) end
   S.bounds[source]=bounds
  end
  local low,high=math.huge,-math.huge
  for a=1,2 do for b=1,2 do for c=1,2 do
   local z=o[3]+bounds[a][1]*basis[1][3]+bounds[b][2]*basis[2][3]+bounds[c][3]*basis[3][3]
   low=math.min(low,z);high=math.max(high,z)
  end end end
  if feet<low-.12 or feet>math.ceil(high)+.04 then return end
 end
 local saved=S.cache[v];local key={o[1],o[2],o[3]}
 for _,p in ipairs(basis) do for k=1,3 do key[#key+1]=p[k] end end
 local same=saved and saved.source==d.walkSurfaces
 if same then for i,n in ipairs(key) do if math.abs(saved.key[i]-n)>(i<=3 and .005 or .0005) then same=false;break end end end
 if not same then
  saved={key=key,source=d.walkSurfaces,walk=mesh(v,d.walkSurfaces.triangles,o,basis),noStep=mesh(v,d.walkSurfaces.noStep or {},o,basis)}
  S.cache[v]=saved
 end
 local top=hit(saved.walk,x,y);local excluded=hit(saved.noStep,x,y)
 if top and (not excluded or excluded<top-.08/d.physics.heightScale) then return top end
end
function S.supported(player,v,d)
 if not player or player:isDead() or player:getVehicle() or player.isNoClip and player:isNoClip() then return end
 local feet=player:getZ()
 local top=S.height(v,d,player:getX(),player:getY(),feet)
 -- SourceMovement's network floor can be the next integer level. Correct
 -- presentation only; never snap a walking character's physical/network Z.
 if top and (math.abs(feet-top)<=.12 or math.abs(feet-math.ceil(top))<=.04) then
  local square=player:getCurrentSquare()
  if square and square.TreatAsSolidFloor and square:TreatAsSolidFloor() and square:getZ()>math.floor(top) then return end
  return top
 end
end
return S
