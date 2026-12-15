require 'VSC/Math'
-- Game seeker primitives; these are not real missile performance specifications.
VSC.Infrared={}
local I,M=VSC.Infrared,VSC.Math
function I.score(origin,forward,position,heat,range,cone)
 if not M.validVector(position) or not M.finite(heat) or heat<=0 then return end
 local delta=M.sub(position,origin);local distance=M.length(delta)
 if distance<.01 or distance>range or M.dot(M.unit(delta),forward)<math.cos(cone) then return end
 return heat/math.max(25,distance*distance),distance
end
function I.step(s,point,config,dt)
 local direction=M.unit(s.velocity)
 if point and s.age>config.dropSeconds then
  local wanted=M.unit(M.sub(point,s.position));local angle=math.acos(M.clamp(M.dot(direction,wanted),-1,1))
  if angle>1e-6 then
   local axis=M.cross(direction,wanted)
   if M.length(axis)<1e-6 then axis=M.cross(direction,M.v(0,1,0));if M.length(axis)<1e-6 then axis=M.v(1,0,0)end end
   direction=M.unit(M.rotate(M.axisAngle(axis,math.min(angle,config.turnRate*dt)),direction))
  end
 end
 local speed=M.length(s.velocity)
 if s.age>config.dropSeconds and s.age<config.burnSeconds then speed=math.min(config.speed,speed+config.acceleration*dt)
 else speed=math.max(1,speed-config.coastDrag*dt)end
 s.velocity=M.scale(direction,speed)
 if s.age<config.dropSeconds or s.age>config.burnSeconds then s.velocity=M.add(s.velocity,M.v(0,-9.80665*dt,0))end
 s.position=M.add(s.position,M.scale(s.velocity,dt));s.age=s.age+dt
 local f=M.unit(s.velocity);local right=M.cross(M.v(0,1,0),f)
 if M.length(right)<.001 then right=M.v(1,0,0)else right=M.unit(right)end
 s.orientation=M.fromBasis(right,M.cross(f,right),f)
 return s
end
return I
