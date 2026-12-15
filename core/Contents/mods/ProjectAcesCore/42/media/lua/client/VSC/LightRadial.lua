require 'ISUI/ISLightSourceRadialMenu'
require 'VSC/SeatAccess'
require 'VSC/Registry'
require 'VSC/NavigationLights'
require 'VSC/FormationLights'
VSC.LightRadial={}
local L=VSC.LightRadial
function L.set(player,vehicle,circuit,on)
    if VSC.SeatAccess.cockpit(player)~=vehicle or type(on)~='boolean' then return end
    local d=VSC.Registry.get(vehicle);if not d then return end
    if circuit=='landing' then
        if vehicle:hasHeadlights() then sendClientCommand(player,'vehicle','setHeadlightsOn',{on=on})end
    elseif circuit=='navigation' and d.navigationLights then
        if isClient() then sendClientCommand(player,'VSC','navigationLights',{vehicleId=vehicle:getId(),on=on})
        else VSC.NavigationLights.set(vehicle,d,on)end
    elseif circuit=='formation' and d.formationLights then
        if isClient() then sendClientCommand(player,'VSC','formationLights',{vehicleId=vehicle:getId(),on=on})
        else VSC.FormationLights.set(vehicle,d,on)end
    end
end
local fill=ISLightSourceRadialMenu.fillMenu
function ISLightSourceRadialMenu:fillMenu(...)
    fill(self,...)
    local player=self.character;local v=VSC.SeatAccess.cockpit(player)
    local d=VSC.Registry.get(v);if not d then return end
    local menu=getPlayerRadialMenu(self.playerNum)
    local function add(circuit,on,label)
        local icon='media/ui/vehicles/vehicle_lights'..(on and 'OFF' or 'ON')..'.png'
        menu:addSlice(label,getTexture(icon),L.set,player,v,circuit,not on)
    end
    if v:hasHeadlights() then
        local on=v:getHeadlightsOn()
        add('landing',on,getText('UI_VSC_Dash_Lights')..'\n'..getText(on and 'ContextMenu_Turn_Off' or 'ContextMenu_Turn_On'))
    end
    if d.navigationLights then local on=VSC.NavigationLights.selected(v,d);add('navigation',on,getText(on and 'UI_VSC_NavigationOff' or 'UI_VSC_NavigationOn'))end
    if d.formationLights then local on=VSC.FormationLights.selected(v,d);add('formation',on,getText(on and 'UI_VSC_FormationOff' or 'UI_VSC_FormationOn'))end
end
