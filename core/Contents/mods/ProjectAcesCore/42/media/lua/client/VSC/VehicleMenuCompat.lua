require "Vehicles/ISUI/ISVehicleMenu"
require "VSC/Registry"
VSC=VSC or {}
VSC.VehicleMenuCompat={}
local C=VSC.VehicleMenuCompat
local stockSetScript=ISVehicleMenu.addSetScriptMenu
if stockSetScript then
    local function openSetScript(player,vehicle,parent)
        if vehicle:isRemovedFromWorld() then return end
        local menu=ISContextMenu.get(player:getPlayerNum(),parent.x,parent.y)
        stockSetScript(menu,player,vehicle)
    end
    function ISVehicleMenu.addSetScriptMenu(context,player,vehicle)
        if not VSC.Registry.get(vehicle) then return stockSetScript(context,player,vehicle) end
        -- The stock helper creates options for every installed vehicle script.
        -- Opening the aircraft's world menu should not build those lists.
        context:addOption("Set Script...",player,openSetScript,vehicle,context)
    end
end
-- ISContextMenu supplies target + ten parameters even to one-argument Java methods.
-- Match the Java callback itself, never an English label or a vehicle script name.
local function reloadOne(scriptName)
    reloadVehicleTextures(scriptName)
end
function C.patch(context,seen)
    if not context then return end
    seen=seen or {}
    if seen[context] then return end
    seen[context]=true
    for _,option in pairs(context.options or {}) do
        if reloadVehicleTextures and option.onSelect==reloadVehicleTextures then option.onSelect=reloadOne end
        if option.subOption and context.getSubMenu then
            C.patch(context:getSubMenu(option.subOption),seen)
        end
    end
end
-- Requiring the vanilla menu above registers it first; patch its completed options.
Events.OnFillWorldObjectContextMenu.Add(function(player,context) C.patch(context) end)
