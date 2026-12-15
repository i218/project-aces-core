require "VSC/Math"
-- Shared analytic ballistics; no collision impulses, map scans or per-particle timers.
VSC.CountermeasureFlight={lifetime=6,drag=.9}
local F,M=VSC.CountermeasureFlight,VSC.Math
function F.valid(s)
 return type(s)=='table' and s.schema==1 and type(s.token)=='string' and #s.token<100
  and M.validVector(s.position) and M.validVector(s.velocity) and M.length(s.velocity)<5000
  and math.abs(s.position.x)<10000000 and math.abs(s.position.z)<10000000 and math.abs(s.position.y)<1000000
  and M.finite(s.age) and s.age>=0 and s.age<=F.lifetime+.5
  and type(s.orientation)=='table' and M.finite(s.orientation.w) and M.finite(s.orientation.x) and M.finite(s.orientation.y) and M.finite(s.orientation.z)
end
function F.step(s,dt)
 if not F.valid(s) or not M.finite(dt) or dt<=0 or dt>.25 then return s end
 local age=math.min(F.lifetime,s.age+dt);dt=age-s.age
 if s.grounded then return {schema=1,token=s.token,age=age,seq=s.seq or 0,orientation=s.orientation,
  position=s.position,velocity=M.v(),grounded=true} end
 local e=math.exp(-F.drag*dt);local a=(1-e)/F.drag;local terminal=M.v(0,-9.81/F.drag,0)
 return {schema=1,token=s.token,age=age,seq=s.seq or 0,orientation=s.orientation,
  position=M.add(s.position,M.add(M.scale(terminal,dt),M.scale(M.sub(s.velocity,terminal),a))),
  velocity=M.add(terminal,M.scale(M.sub(s.velocity,terminal),e))}
end
function F.heat(s)
 if not F.valid(s) or s.age>=F.lifetime then return 0 end
 return math.min(1,s.age/.12)*math.min(1,(F.lifetime-s.age)/1.3)
end
return F
