require 'VSC/CockpitState'
require 'VSC/Registry'
Events.OnTick.Add(VSC.CockpitState.tick)
