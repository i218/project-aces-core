require 'VSC/SeatAccess'
require 'Vehicles/ISUI/ISVehicleMenu'
require 'Vehicles/ISUI/ISVehicleACUI'
require 'RadioCom/ISRadioWindow'
local A=VSC.SeatAccess
local toggle=ISVehicleMenu.onToggleHeater
function ISVehicleMenu.onToggleHeater(person,...)
    if A.external(person) then return end
    return toggle(person,...)
end
local function vehicleRadio(person,device)
    return A.external(person) and device and instanceof(device,'VehiclePart')
end
local activate=ISRadioWindow.activate
function ISRadioWindow.activate(person,device,...)
    if vehicleRadio(person,device) then return end
    return activate(person,device,...)
end
-- Recheck existing windows/actions after changing seats; a previously opened
-- control must not remain usable from an external pod. Handheld radios remain native.
local read=ISRadioWindow.readFromObject
function ISRadioWindow:readFromObject(person,device,...)
    if vehicleRadio(person,device) then self:close();return end
    return read(self,person,device,...)
end
local updateRadio=ISRadioWindow.update
function ISRadioWindow:update(...)
    if vehicleRadio(self.player,self.device) then self:close();return end
    return updateRadio(self,...)
end
for _,name in ipairs({'changeKnob','onClick','update'})do
    local original=ISVehicleACUI[name]
    ISVehicleACUI[name]=function(self,...)
        if A.external(self.character) then self:undisplay();return end
        return original(self,...)
    end
end
