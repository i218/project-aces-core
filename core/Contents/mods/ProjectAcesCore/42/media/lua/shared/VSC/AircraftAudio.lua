require "VSC/Math"
-- Pure audio envelope; does not alter engine, physics, fuel or zombie hearing.
VSC.AircraftAudio={}
local A,M=VSC.AircraftAudio,VSC.Math
local function unit(n)return M.clamp(M.number(n) or 0,0,1)end
function A.mix(previous,input,dt)
 local old=previous or {};dt=M.clamp(M.number(dt) or 0,0,.25)
 local response=1-math.exp(-dt/((input.running or input.starting) and .45 or 1.2))
 local rpm=(old.rpm or 0)+((input.running and (.35+.65*unit(input.throttle)) or input.starting and .18 or 0)-(old.rpm or 0))*response
 local thrust=unit((rpm-.35)/.65);local boost=input.running and unit(input.throttle)>=.999 and unit(input.afterburner) or 0
 boost=(old.boost or 0)+(boost-(old.boost or 0))*(1-math.exp(-dt/.25))
 local speed=math.max(0,M.number(input.speed) or 0)
 local inside=input.cockpit==true;local open=input.open==true
 local int=inside and (open and .55 or 1) or 0
 local ext=inside and (open and .55 or .08) or 1
 local wind=unit(speed/180)^1.25
 local buffet=input.buffet and unit(speed/40) or 0
 return {rpm=rpm,boost=boost,pitch=.88+.2*rpm,
  idleExt=rpm*math.sqrt(1-thrust*.85)*ext,militaryExt=rpm*math.sqrt(thrust)*ext,afterburnerExt=boost*ext,
  idleInt=rpm*math.sqrt(1-thrust*.85)*int,militaryInt=rpm*math.sqrt(thrust)*int,afterburnerInt=boost*int,
  whine=rpm*int*.25,airflow=wind*(inside and (open and .85 or .22) or .3),buffet=buffet*(inside and .7 or .2)}
end
return A
