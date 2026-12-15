require "ISUI/ISRadialMenu"
require "Vehicles/ISUI/ISVehicleMenu"
require "VSC/Runtime"
require "VSC/AircraftSystems"
require "VSC/AircraftStorageClient"
require "VSC/AircraftCardReader"
-- The same native radial widget also displays firearm reload options. Attach
-- only inside the vehicle builder's call, after its stock slices are populated.
VSC.AircraftRadialMenu=VSC.AircraftRadialMenu or {}
local S=VSC.AircraftRadialMenu
function S.addEjection(menu,player,vehicle)
    local systems=VSC.AircraftSystems and VSC.AircraftSystems.get(vehicle)
    local service=systems and systems.separations
    if not service or not service.canEject(player) then return end
    for _,slice in ipairs(menu.slices or {})do
        if slice.command and slice.command[1]==service.request then return end
    end
    menu:addSlice(getText('UI_VSC_Eject'),getTexture('media/ui/VSC/Eject.png'),service.request,player)
end
function S.addCanopy(menu,player,vehicle,definition)
    if not definition.canopy then return end
    local part=vehicle:getPartById(definition.canopy.doorPart)
    if not part or not part:getInventoryItem() or not part:getDoor() then return end
    local open=part:getDoor():isOpen()
    local callback=open and ISVehicleMenu.onCloseDoor or ISVehicleMenu.onOpenDoor
    if type(callback)~="function" then return end
    local texture=getTexture('media/ui/vehicles/vehicle_exit.png')
    local text=getText(open and "UI_VSC_CloseCanopy" or "UI_VSC_OpenCanopy")
    for i,slice in ipairs(menu.slices or {}) do
        local c=slice.command
        if c and (c[1]==ISVehicleMenu.onOpenDoor or c[1]==ISVehicleMenu.onCloseDoor) and c[3]==part then
            menu:setSliceText(i,text);if menu.setSliceTexture then menu:setSliceTexture(i,texture)end;c[1]=callback;return
        end
    end
    menu:addSlice(text,texture,callback,player,part)
end
function S.add(menu,player)
    if not player or menu~=getPlayerRadialMenu(player:getPlayerNum()) then return end
    local vehicle=player:getVehicle()
    if not vehicle then
        VSC.AircraftStorage.addUnpackSlice(menu,player,ISVehicleMenu.getVehicleToInteractWith(player))
        return
    end
    if vehicle:getDriver()~=player or not VSC.Registry.get(vehicle) then return end
    local definition=VSC.Registry.get(vehicle)
    local slices=menu.slices or {}
    local signal,hotwire=ISVehicleMenu.onSignalDevice,ISVehicleMenu.onHotwire
    local hotwireSkill=getText("ContextMenu_VehicleHotwireSkill")
    local kept={}
    for _,slice in ipairs(slices) do
        local callback=slice.command and slice.command[1]
        if slice.text~=hotwireSkill and (not callback or (callback~=signal and callback~=hotwire)) then
            kept[#kept+1]=slice
        end
    end
    if #kept~=#slices then
        menu:clear()
        for _,slice in ipairs(kept) do
            menu:addSlice(slice.text,slice.texture,unpack(slice.command or {},1,7))
        end
    end
    VSC.AircraftCardReader.addBypassSlice(menu,player,vehicle)
    S.addCanopy(menu,player,vehicle,definition)
    S.addEjection(menu,player,vehicle)
    if definition.retraction and type(VSC.Runtime.toggleGear)=="function" then
        local down=VSC.RetractableGear.down(vehicle,definition)
        local gearTexture=getTexture('media/ui/VSC/'..(down and 'GearUp' or 'GearDown')..'.png')
        local available=not down or VSC.RetractableGear.canRetract(vehicle,definition)
        local text=getText(down and "UI_VSC_RetractGear" or "UI_VSC_ExtendGear")
        local found=false
        for i,slice in ipairs(menu.slices or {}) do
            if slice.command and slice.command[1]==VSC.Runtime.toggleGear then
                found=true
                if available then
                    menu:setSliceText(i,text)
                    if menu.setSliceTexture then menu:setSliceTexture(i,gearTexture)end
                end
            end
        end
        if found and not available then
            -- Native radial menus have no removeSlice: rebuild through their public API
            -- so Lua commands and the Java widget keep identical slice indices.
            local slices=menu.slices
            menu:clear()
            for _,slice in ipairs(slices) do
                if not slice.command or slice.command[1]~=VSC.Runtime.toggleGear then
                    menu:addSlice(slice.text,slice.texture,unpack(slice.command or {},1,7))
                end
            end
        elseif available and not found then
            menu:addSlice(text,gearTexture,VSC.Runtime.toggleGear)
        end
    end
    local callback=VSC.Runtime.levelAircraft
    local text=getText(VSC.Runtime.levelActionText())
    for i,slice in ipairs(menu.slices or {}) do
        if slice.command and slice.command[1]==callback then menu:setSliceText(i,text);return end
    end
    menu:addSlice(text,getTexture("media/ui/vehicles/vehicle_repair.png"),callback)
    if S.lastVehicle~=vehicle then
        S.lastVehicle=vehicle
        print("[VSC] level-aircraft radial action added id="..tostring(vehicle:getId()))
    end
end
local function stockPick(player)
    if not player then return end
    return player:getVehicle() or player:getUseableVehicle() or player:getNearVehicle()
end

local function install()
    local pick=ISVehicleMenu and ISVehicleMenu.getVehicleToInteractWith
    if type(pick)=="function" and not S.pickInstalled then
        S.pickInstalled=true
        ISVehicleMenu.getVehicleToInteractWith=function(player,...)
            -- A compatibility hook can call the current global picker again.
            if S.picking then return stockPick(player) end
            S.picking=true
            local ok,vehicle=pcall(pick,player,...)
            S.picking=nil
            if not ok then error(vehicle) end
            return vehicle or VSC.AircraftStorage.nearbyPacked(player)
        end
    end
    local build=ISVehicleMenu and ISVehicleMenu.showRadialMenu
    if type(build)=="function" and not S.buildInstalled then
        S.buildInstalled=true
        ISVehicleMenu.showRadialMenu=function(player,...)
            if S.buildPlayer then return end
            S.buildPlayer=player
            local result={pcall(build,player,...)}
            S.buildPlayer=nil
            if not result[1]then error(result[2])end
            return unpack(result,2,#result)
        end
    end
    local original=ISRadialMenu and ISRadialMenu.addToUIManager
    if type(original)~="function" or S.displayInstalled then return end
    S.displayInstalled=true
    ISRadialMenu.addToUIManager=function(menu,...)
        if S.buildPlayer then
            local ok,err=pcall(S.add,menu,S.buildPlayer)
            if not ok and S.lastError~=tostring(err) then
                S.lastError=tostring(err);print("[VSC] aircraft radial: "..S.lastError)
            end
        end
        return original(menu,...)
    end
end
-- Later mods can wrap these functions in the usual way. Reinstalling atop
-- their wrappers would put Core on both sides of the same chain.
install()
Events.OnGameStart.Add(install)
