require "VSC/CoreEvents"
VSC.SimulationStep=VSC.SimulationStep or {serial=0}
local S=VSC.SimulationStep
-- Required before any consumer registers its tick handler. One generation per
-- native update, even when several updates share the same wall-clock millisecond.
function S.advance()S.serial=S.serial+1 end
VSC.CoreEvents.add("OnTick","VSC/SimulationStep",S.advance)
if Events.OnGameStart then Events.OnGameStart.Add(function()S.serial=0 end)end
return S
