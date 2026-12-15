require "Vehicles/TimedActions/ISInstallVehiclePart"
require "Vehicles/TimedActions/ISUninstallVehiclePart"
require "VSC/AircraftSystems"
local original=ISInstallVehiclePart.complete
function ISInstallVehiclePart:complete(...)
    local systems=VSC.AircraftSystems.get(self.vehicle);local stores=systems and systems.stores
    if stores and not self.part then return false end
    if stores and self.item and
        not stores.accepts(self.vehicle,self.part,self.item:getFullType()) then return false end
    if stores and systems.crafting and self.item then systems.crafting.prepare(self.item) end
    return original(self,...)
end
local uninstall=ISUninstallVehiclePart.complete
function ISUninstallVehiclePart:complete(...)
    local systems=VSC.AircraftSystems.get(self.vehicle);local stores=systems and systems.stores
    if systems and systems.cargo and self.part and not systems.cargo.canRemove(self.vehicle,self.part) then return false end
    local spec=stores and self.part and stores.definition.parts[self.part:getId()]
    if stores and spec and systems.pods and
        systems.pods.occupied(self.vehicle,spec.station) then return false end
    return uninstall(self,...)
end
