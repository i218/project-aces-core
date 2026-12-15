require "VSC/Math"
VSC.Ballistics={scale=2.44949,gravity=9.80665}
local B,M=VSC.Ballistics,VSC.Math
function B.point(p,v,t)return M.v(p.x+v.x*t,p.y+v.y*t-.5*B.gravity*t*t,p.z+v.z*t)end
-- Swept segment/AABB. Returns the entry fraction; never tests only the endpoint.
function B.box(a,b,lo,hi)
 local first,last=0,1;local axis
 for _,key in ipairs({'x','y','z'})do
  local delta=b[key]-a[key]
  if math.abs(delta)<1e-10 then if a[key]<lo[key] or a[key]>hi[key] then return end
  else
   local t0,t1=(lo[key]-a[key])/delta,(hi[key]-a[key])/delta
   if t0>t1 then t0,t1=t1,t0 end
   if t0>first then first=t0;axis=key end
   last=math.min(last,t1);if first>last then return end
  end
 end
 return first,axis
end
-- Exact grid-boundary traversal in east/up/south metres. Loaded air may have no square.
function B.walk(a,b,visit)
 local delta=M.sub(b,a);local cell={x=math.floor(a.x),y=math.floor(a.y/B.scale),z=math.floor(a.z)}
 local t,nextT,step,span=0,{},{},{}
 for _,k in ipairs({'x','y','z'})do
  local size=k=='y' and B.scale or 1;local d=delta[k]
  step[k]=d>=0 and 1 or -1
  nextT[k]=math.abs(d)<1e-10 and math.huge or ((cell[k]+(d>=0 and 1 or 0))*size-a[k])/d
  span[k]=math.abs(d)<1e-10 and math.huge or size/math.abs(d)
 end
 for count=1,8192 do
  local finish=math.min(1,nextT.x,nextT.y,nextT.z)
  local result=visit(cell.x,cell.y,cell.z,t,finish)
  if result then return result end
  if finish>=1 then return end
  for _,k in ipairs({'x','y','z'})do if nextT[k]<=finish+1e-10 then cell[k]=cell[k]+step[k];nextT[k]=nextT[k]+span[k] end end
  t=finish
 end
 return {blocked=true,reason='budget'}
end
function B.advance(shot,dt,trace)
 local elapsed=math.min(dt,shot.life-shot.age)
 local b=B.point(shot.position,shot.velocity,elapsed)
 local hit=trace(shot.position,b,shot)
 shot.velocity=M.add(shot.velocity,M.v(0,-B.gravity*elapsed,0));shot.position=b;shot.age=shot.age+elapsed
 return hit,shot.age>=shot.life
end
return B
