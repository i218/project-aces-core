require 'VSC/SmokePods'
require 'VSC/WorldParticles'
require 'VSC/AircraftScan'
require 'VSC/NavigationLights'
local S,P,M=VSC.SmokePods,VSC.WorldParticles,VSC.Math
local at,temp
Events.OnTick.Add(function()
 local now=getTimestampMs()
 if isGamePaused()then at=now;return end
 if at and now>=at and now-at<100 then return end
 local dt=at and (now-at)/1000 or .1;at=now
 if dt<=0 or dt>.5 then return end
 local player=getPlayer();if not player then return end
 temp=temp or Vector3f.new();local count=0
 for _,v in ipairs(VSC.AircraftScan.list())do
  local c=S.config(v);local d=c and VSC.Registry.get(v)
  if c and S.selected(v,c)and not v:isRemovedFromWorld()and v:getDriver()and not v:getDriver():isDead()
   and v:getBatteryCharge()>0 and math.abs(v:getCurrentSpeedKmHour())>=c.minimumKmh
   and (v:getX()-player:getX())^2+(v:getY()-player:getY())^2<40000 then
   for _,entry in ipairs(S.loaded(v,c))do
    if count<8 and S.remaining(entry,c)>0 then
     local point=VSC.NavigationLights.point(v,d,entry.spec.point,temp)
     P.smoke(point,c.types[entry.kind].colour);count=count+1
    end
   end
  end
 end
end)
local function reset()at=nil;temp=nil end
Events.OnGameStart.Add(reset)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(reset)end
