require "VSC/ModelVisibility"
require "VSC/Math"
require "VSC/FlightMarkers"
require "VSC/Motion"
VSC.CockpitHUD={}
local H,M=VSC.CockpitHUD,VSC.Math
local function digits(value,count,trim)
 local result={};value=math.floor(M.clamp(value,0,10^count-1)+.5)
 for i=count,1,-1 do result[i]=value%10;value=math.floor(value/10)end
 if trim then for i=1,count-1 do if result[i]~=0 then break end;result[i]=nil end end
 return result
end
function H.values(reading,profile)
 if not reading or reading.lightingMode~=1 and reading.lightingMode~=2 or not reading.attitude
  or not M.finite(reading.altitudeM) or not M.finite(reading.modelAirspeedMps)
  or not M.finite(reading.attitude.pitch) or not M.finite(reading.attitude.roll) then return {valid=false}end
 local heading=reading.headingValid and M.number(reading.headingRad) or nil
 local speed=M.number(reading.modelEquivalentAirspeedMps) or reading.modelAirspeedMps
 local alpha=M.number(reading.alphaRad)
 return {valid=true,mode=reading.lightingMode,pitch=reading.attitude.pitch,roll=reading.attitude.roll,
  speed=digits(speed*1.943844492,4,true),altitude=digits(math.abs(reading.altitudeM)/.3048,6,true),heading=heading and digits(math.deg(heading)%360,3),
  alpha=alpha and digits(math.abs(math.deg(alpha)),2,true),negativeAltitude=reading.altitudeM<0,negativeAlpha=alpha and alpha<0,
  path=VSC.FlightMarkers.angles(reading.flightPathBody,profile and profile.right)}
end
function H.pose(state,descriptor,profile,invertX,scale)
 scale=scale or 1
 local q=M.q();local shift=M.v()
 if descriptor.angle~=nil or descriptor.bank then
  q=M.axisAngle(profile.normal,-state.roll)
  if descriptor.angle~=nil then shift=M.rotate(q,M.scale(profile.up,(math.rad(descriptor.angle)-state.pitch)*profile.metresPerRadian))end
 elseif descriptor.gun and state.gun then
  shift=M.add(M.scale(profile.right,state.gun.x),M.scale(profile.up,state.gun.y))
 elseif descriptor.path then
  shift=M.add(M.scale(profile.right,state.path.x*profile.metresPerRadian),M.scale(profile.up,state.path.y*profile.metresPerRadian))
 end
 local glyphScale=scale*(descriptor.path and (profile.pathScale or 1)or 1)
 local t=M.add(M.sub(profile.centre,M.scale(M.rotate(q,profile.centre),glyphScale)),M.scale(shift,scale))
 return VSC.Motion.nativePose(q,t,invertX)
end
function H.visible(state,descriptor,profile)
 if not state.valid then return false end
 if descriptor.field then return state[descriptor.field]~=nil and state[descriptor.field][descriptor.digit]~=nil end
 if descriptor.flag then return state[descriptor.flag]==true end
 if descriptor.gun then return false end -- Legacy ballistic carrier stays hidden.
 local x,y=0,0
 if descriptor.angle~=nil then
  local offset=(math.rad(descriptor.angle)-state.pitch)*profile.metresPerRadian
  x=math.sin(state.roll)*offset;y=math.cos(state.roll)*offset
  local w,h=descriptor.halfWidth or .025,descriptor.halfHeight or .004
  local ex=math.abs(math.cos(state.roll))*w+math.abs(math.sin(state.roll))*h
  local ey=math.abs(math.sin(state.roll))*w+math.abs(math.cos(state.roll))*h
  return math.abs(x)+ex<=profile.width/2 and math.abs(y)+ey<=profile.ladderHeight/2
 elseif descriptor.path then
  if not state.path then return false end
  x=state.path.x*profile.metresPerRadian;y=state.path.y*profile.metresPerRadian
  return math.abs(x)+.006*(profile.pathScale or 1)<=profile.width/2 and math.abs(y)+.005*(profile.pathScale or 1)<=profile.ladderHeight/2
 end
 return true
end
function H.init(vehicle,part)VSC.ModelVisibility.all(part,false)end
return H
