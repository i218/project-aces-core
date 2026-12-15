require "Vehicles/ISUI/ISVehicleMechanics"
require "VSC/AircraftSystems"
local original=ISVehicleMechanics.doMenuTooltip
function ISVehicleMechanics:doMenuTooltip(part,option,action,kind,...)
    local result=original(self,part,option,action,kind,...)
    local systems=VSC.AircraftSystems.get(self.vehicle);local stores=systems and systems.stores
    if action=="install" and stores and
        not stores.accepts(self.vehicle,part,kind) then option.notAvailable=true end
    return result
end
local menu=ISVehicleMechanics.doPartContextMenu
function ISVehicleMechanics:doPartContextMenu(part,...)
    local result=menu(self,part,...)
    local systems=VSC.AircraftSystems.get(self.vehicle);local stores=systems and systems.stores
    local spec=stores and stores.definition.parts[part:getId()]
    if stores and spec and spec.fuel and
        part:getInventoryItem() and part:getContainerCapacity()>0 and not self.vehicle:isEngineStarted() and self.context then
        local types,tags=VehicleUtils.getItems(self.chr:getPlayerNum())
        if part:getContainerContentAmount()<part:getContainerCapacity() then
            local option=self.context:addOption(getText("ContextMenu_VehicleAddGas"),self.chr,ISVehiclePartMenu.onAddGasoline,part)
            option.notAvailable=ISVehiclePartMenu.getGasCanNotEmpty(self.chr,types)==nil
        end
        if part:getContainerContentAmount()>0 then
            local option=self.context:addOption(getText("ContextMenu_VehicleSiphonGas"),self.chr,ISVehiclePartMenu.onTakeGasoline,part)
            option.notAvailable=ISVehiclePartMenu.getGasCanNotFull(self.chr,types)==nil or not (tags and tags[ItemTag.SIPHON_GAS] and tags[ItemTag.SIPHON_GAS][1])
        end
        self.context:setVisible(true)
    end
    return result
end
