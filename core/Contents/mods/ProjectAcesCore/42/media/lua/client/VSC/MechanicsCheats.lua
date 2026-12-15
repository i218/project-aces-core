require "Vehicles/ISUI/ISVehicleMechanics"
require "VSC/Registry"
require "Vehicles/ISUI/ISVehiclePartMenu"
-- Preserve native callbacks (and other mods) for every other vehicle.
VSC.MechanicsCheats={}
local C=VSC.MechanicsCheats
local install=ISVehiclePartMenu.onInstallPart
function ISVehiclePartMenu.onInstallPart(player,part,item,...)
    if part and VSC.Registry.get(part:getVehicle()) and ISVehicleMechanics.cheat then
        -- Cheat skips the stock pickup, but native completion only removes an
        -- inventory item. Keep the original world/container transfer in the queue.
        ISVehiclePartMenu.toPlayerInventory(player,item)
    end
    return install(player,part,item,...)
end
local function send(player,command,v,part,value)
    sendClientCommand(player,'VSCMechanics',command,{vehicle=v:getId(),part=part and part:getId(),value=value})
end
for name,command in pairs({onCheatGetKey='getKey',onCheatRepair='repair',onCheatRepairPart='repairPart'}) do
    local original=ISVehicleMechanics[name];local action=command
    C[name]=original
    ISVehicleMechanics[name]=function(player,target,...)
        local part=action=='repairPart' and target or nil
        local v=part and part:getVehicle() or target
        if v and VSC.Registry.get(v) then return send(player,action,v,part) end
        return original(player,target,...)
    end
end
for name,command in pairs({onCheatSetConditionAux='condition',onCheatSetContentAmountAux='content'}) do
    local original=ISVehicleMechanics[name];local action=command
    C[name]=original
    ISVehicleMechanics[name]=function(target,button,player,part,...)
        local v=part and part:getVehicle()
        if not v or not VSC.Registry.get(v) then return original(target,button,player,part,...) end
        if button.internal~='OK' then return end
        local value=tonumber(button.parent.entry:getText())
        if VSC.Math.finite(value) then return send(player,action,v,part,value) end
    end
end
-- The debug spawn window has its own Repair button; it does not use the
-- mechanics callbacks above. Native full repair fills every empty store slot.
function C.installSpawnRepair()
    if not ISSpawnVehicleUI or C.spawnRepair==ISSpawnVehicleUI.onClick then return end
    local original=ISSpawnVehicleUI.onClick
    if type(original)~='function' then return end
    local wrapper=function(ui,button,...)
        if button and button.internal=='REPAIR' and ui.player and ui.vehicle and VSC.Registry.get(ui.vehicle) then
            return send(ui.player,'repair',ui.vehicle)
        end
        return original(ui,button,...)
    end
    C.spawnRepair=wrapper;ISSpawnVehicleUI.onClick=wrapper
end
C.installSpawnRepair()
Events.OnGameStart.Add(C.installSpawnRepair)
return C
