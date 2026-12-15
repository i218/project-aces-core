require "Vehicles/TimedActions/ISUnlockVehicleDoor"
require "VSC/VehicleKeys"
-- Use the same recursive key lookup as the card reader, at action time only.
-- The native action (and server lock validation) still owns unlocking.
local original=ISUnlockVehicleDoor.new
function ISUnlockVehicleDoor:new(character,part)
    local vehicle=part and part:getVehicle()
    if vehicle and VSC.Registry.get(vehicle) then VSC.VehicleKeys.prepare(character,vehicle) end
    return original(self,character,part)
end
