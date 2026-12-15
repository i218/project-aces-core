require "Vehicles/TimedActions/ISInstallVehiclePart"
require "VSC/Registry"
-- This guard runs on the authority too; a client-side pickup is not proof of ownership.
local complete=ISInstallVehiclePart.complete
function ISInstallVehiclePart:complete(...)
    if self.vehicle and VSC.Registry.get(self.vehicle) then
        if not self.part or self.part:getInventoryItem() or not self.item
            or not self.character:getInventory():contains(self.item)
            or self.item:getWorldItem() then return false end
    end
    return complete(self,...)
end
