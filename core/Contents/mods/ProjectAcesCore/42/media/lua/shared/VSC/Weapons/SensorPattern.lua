require 'VSC/Math'
VSC.SensorPattern={}
local P,M=VSC.SensorPattern,VSC.Math
-- Deterministic, game-scaled search sectors. No real sensor/munition model.
function P.points(centre,radius)
 local result={}
 for package=1,10 do
  local angle=package*2.3999632297;local distance=radius*.72*math.sqrt((package-.5)/10)
  for sensor=1,4 do
   local a=angle+sensor*math.pi/2
   result[#result+1]=M.add(centre,M.v(math.cos(angle)*distance+math.cos(a)*radius*.16,0,
    math.sin(angle)*distance+math.sin(a)*radius*.16))
  end
 end
 return result
end
return P
