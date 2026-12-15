require "VSC/EngineShield"
require "VSC/PartArmour"
require "VSC/Registry"
require "VSC/AircraftIndex"
VSC.ShieldAuthority={vehicles=setmetatable({},{__mode='k'})}
local S=VSC.ShieldAuthority
function S.watch(v)
 if isClient()then return end
 S.vehicles[v]=true
 local d=VSC.Registry.get(v)
 if d then VSC.EngineShield.guard(v,d);VSC.EngineShield.guardFuel(v,d);VSC.PartArmour.guard(v,d)end
end
function S.tick()
 if isClient() or isGamePaused and isGamePaused()then return end
 -- Existing vehicles and script refreshes need protection too: init callbacks
 -- are not guaranteed to run again when an aircraft is streamed back in.
 local now=getTimestampMs()
 if not S.nextScan or now<S.nextScan-500 or now>=S.nextScan then
  S.nextScan=now+500
  for _,v in ipairs(VSC.AircraftScan.list())do if not S.vehicles[v]then S.watch(v)end end
 end
 for v in pairs(S.vehicles)do
  local d=VSC.Registry.get(v)
  if d and not v:isRemovedFromWorld()then VSC.EngineShield.guard(v,d);VSC.EngineShield.guardFuel(v,d);VSC.PartArmour.guard(v,d)else S.vehicles[v]=nil end
 end
end
Events.OnTick.Add(S.tick)
return S
