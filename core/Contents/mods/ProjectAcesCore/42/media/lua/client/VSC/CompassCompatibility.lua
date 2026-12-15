require 'VSC/AircraftSystems'
require 'VSC/Math'
require 'VSC/AvionicsAdapter'
require 'VSC/SeatAccess'
VSC.CompassCompatibility={records=setmetatable({},{__mode='k'}),wrappers=setmetatable({},{__mode='k'})}
local C,M=VSC.CompassCompatibility,VSC.Math
-- CockpitAvionics is the shared INS/RWR service. A seat alone grants the compass
-- capability, including an unpowered cockpit; passenger pods/separated seats do not.
function C.vehicle(character)
 local v=character and character.getVehicle and character:getVehicle()
 local systems=VSC.AircraftSystems.get(v)
 return systems and systems.cockpitAvionics and VSC.SeatAccess.cockpit(character) or nil
end
local proxy={}
function proxy:getForwardDirectionX()return self.dx end
function proxy:getForwardDirectionY()return self.dy end
function proxy:getPlayerNum()return self.playerNum end
function C.heading(character,vehicle)
 local r=C.records[character]
 if not r then r=setmetatable({playerNum=character:getPlayerNum()},{__index=proxy});C.records[character]=r end
 local reading=VSC.AvionicsAdapter.get(vehicle)
 local now=getTimestampMs()
 if reading and M.finite(reading.headingRad) and reading.headingValid
  and (isGamePaused() or reading.timestampMs and now>=reading.timestampMs and now-reading.timestampMs<=1000)then
  r.dx=math.sin(reading.headingRad);r.dy=-math.cos(reading.headingRad)
 elseif vehicle.getForwardVector and Vector3f then
  r.temp=r.temp or Vector3f.new();local f=vehicle:getForwardVector(r.temp)
  local x,z=f:x(),f:z();local length=math.sqrt(x*x+z*z)
  if length>1e-6 then r.dx=x/length;r.dy=z/length end
 end
 return r.dx and r or nil
end
function C.install()
 local api=CompassDirectionIndicator
 if not api then return end
 local compass=api.hasCompass
 if type(compass)=='function' and not C.wrappers[compass]then
  local wrapper=function(character)if C.vehicle(character)then return true end;return compass(character)end
  C.wrappers[wrapper]=true;api.hasCompass=wrapper
 end
 local eased=api.easedHeading
 if type(eased)=='function' and not C.wrappers[eased]then
  local wrapper=function(character)
   local vehicle=C.vehicle(character)
   if vehicle then
    local ok,record=pcall(C.heading,character,vehicle)
    if ok and record then
     local called,x,y=pcall(eased,record)
     if called then return x,y end
    end
   end
   return eased(character)
  end
  C.wrappers[wrapper]=true;api.easedHeading=wrapper
 end
end
C.install()
Events.OnGameStart.Add(C.install)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(C.install)end
return C
