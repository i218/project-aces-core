require 'VSC/Math'
-- Cosmetic contact history. Never calls the damage/physics or fire systems.
VSC.WheelEffects={}
local W,M=VSC.WheelEffects,VSC.Math
function W.step(old,s,p,dt)
 local events={}
 if not s or not s.known or s.discontinuous or not M.finite(dt) or dt<=0 or dt>.25 then return nil,events end
 local r=old or {air=0,armed=false,credit=0,skidCredit=0}
 if not s.contact then
  r.credit=0;r.skidCredit=0
  r.air=s.clearance>.15 and r.air+dt or 0
  if r.air>=.15 then r.armed=true end
  return r,events
 end
 local speed=math.max(0,s.speed or 0);local wet=M.clamp(s.wet or 0,0,1)
 if r.armed and s.hard and speed>=(p.touchdownSpeed or 12) and wet<.2 then
  events[#events+1]={kind='smoke',count=3,strength=M.clamp(speed/55,.3,1)}
 end
 r.air=0;r.armed=false
 -- Ground travel must agree with velocity: a loading hold/teleport is not tyre motion.
 if s.travel and s.travel>speed*.2 and speed>3 then
  if wet>.1 then
   r.credit=math.min(2,r.credit+dt*math.min(12,speed*.35)*wet)
   if r.credit>=1 then local n=math.floor(r.credit);r.credit=r.credit-n;events[#events+1]={kind='spray',count=n,strength=M.clamp(wet*speed/25,.1,1)}end
  else r.credit=0 end
  if s.hard and wet<.2 and speed>8 and s.brake and (s.skid or 0)>.25 then
   r.skidCredit=math.min(1,r.skidCredit+dt*4)
   if r.skidCredit>=1 then r.skidCredit=r.skidCredit-1;events[#events+1]={kind='smoke',count=1,strength=.3}end
  else r.skidCredit=0 end
 else r.credit=0;r.skidCredit=0 end
 return r,events
end
return W
