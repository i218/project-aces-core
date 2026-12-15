require "VSC/AircraftSystems"
require "VSC/Registry"
require "VSC/SimulationStep"
VSC.AircraftScan={vehicles={},at=-1000,step=-1}
local S=VSC.AircraftScan
function S.reset()S.vehicles={};S.cell=nil;S.at=-1000;S.step=-1 end
function S.invalidate()S.at=-1000;S.step=-1 end
function S.list(simulation)
 local now=getTimestampMs();local cell=getCell();local serial=VSC.SimulationStep and VSC.SimulationStep.serial or 0
 local same=cell==S.cell and now>=S.at
 if same and (simulation and serial>0 and S.step==serial or not simulation and now-S.at<100)then return S.vehicles end
 local list={}
 if cell then
  local it=cell:getVehicles():iterator()
  while it:hasNext()do
   local v=it:next()
   if VSC.Registry.get(v)or VSC.AircraftSystems.get(v)then list[#list+1]=v end
  end
 end
 S.vehicles=list;S.at=now;S.cell=cell;S.step=serial;return list
end
Events.OnGameStart.Add(S.reset)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(S.reset)end
if Events.OnSpawnVehicleEnd then Events.OnSpawnVehicleEnd.Add(S.invalidate)end
return S
