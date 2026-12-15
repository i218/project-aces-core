require 'Vehicles/ISUI/ISVehicleMechanics'
require 'VSC/Registry'
VSC.DebugMechanics={}
function VSC.DebugMechanics.open(player)
 if not getDebug() or not player then return false end
 local vehicle=player:getVehicle()
 if not vehicle or not VSC.Registry.get(vehicle) then return false end
 -- Open the inspection UI directly: no stop/exit/examination timed action.
 local ui=VSC.MechanicsWindow and VSC.MechanicsWindow.forVehicle(player:getPlayerNum(),vehicle) or getPlayerMechanicsUI(player:getPlayerNum())
 ui.vehicle=vehicle;ui.usedHood=nil;ui:initParts()
 ui:setVisible(true,JoypadState and JoypadState.players[player:getPlayerNum()+1])
 ui:addToUIManager();return true
end
return VSC.DebugMechanics
