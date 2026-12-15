require 'VSC/CoreEvents'
VSC.RayLoading=VSC.RayLoading or {}
local R=VSC.RayLoading
function R.tick()
 if not VSCSetAircraftRayLoading then return end
 local options=SandboxVars and SandboxVars.VehicleSystemsCore
 local luaMode=VSC.CockpitDebug and VSC.CockpitDebug.luaSimulation()
 local enabled=not luaMode and not R.suspended and (not options or options.RayLoading~=false)
 if enabled~=R.enabled then VSCSetAircraftRayLoading(enabled);R.enabled=enabled end
end
function R.clear()
 if VSCSetAircraftRayLoading then VSCSetAircraftRayLoading(false)end
 if VSCClearAircraftRayLoading then VSCClearAircraftRayLoading()end
 R.enabled=false;R.suspended=true
end
VSC.CoreEvents.add('OnTick','VSC/RayLoading',R.tick)
if not R.bound then
 R.bound=true
 Events.OnGameStart.Add(function()R.clear();R.suspended=false;R.enabled=nil;R.tick()end)
 for _,event in ipairs({'OnMainMenuEnter','OnDisconnect'})do
  if Events[event]then Events[event].Add(function()R.clear()end)end
 end
end
return R
