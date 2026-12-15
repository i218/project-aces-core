require 'VSC/AircraftStorage'
require 'VSC/AircraftIndex'
require 'VSC/IsometricOutline'
require 'VSC/IsometricPresentation'
require 'Vehicles/ISUI/ISVehicleMenu'
require 'Vehicles/TimedActions/ISEnterVehicle'
require 'TimedActions/ISBaseTimedAction'
require 'TimedActions/ISTimedActionQueue'

local S=VSC.AircraftStorage
local Action=ISBaseTimedAction:derive('VSCAircraftStorageAction')

function Action:isValid()return S.canChange(self.character,self.aircraft,self.operation)end
function Action:waitToStart()
    self.character:faceThisObject(self.aircraft)
    return self.character:shouldBeTurning()
end
function Action:start()
    self:setActionAnim('VehicleWorkOnMid')
    self:setOverrideHandModels(nil,nil)
end
function Action:perform()
    if self:isValid() then
        if isClient() then
            sendClientCommand(self.character,'VSCAircraftStorage','change',{id=self.aircraft:getId(),action=self.operation})
        else
            S.change(self.character,self.aircraft,self.operation)
        end
    end
    ISBaseTimedAction.perform(self)
end

local function queue(player,vehicle,operation)
    if not S.canChange(player,vehicle,operation) then return end
    local action=Action:new(player)
    action.aircraft=vehicle;action.operation=operation;action.maxTime=player:isTimedActionInstant() and 1 or 150
    -- The context-menu button can share an input with aim.
    action.stopOnAim=false
    action.jobType=getText(operation=='pack' and 'UI_VSC_AircraftPack' or 'UI_VSC_AircraftUnpack')
    ISTimedActionQueue.add(action)
end

local original=ISEnterVehicle.isValid
function ISEnterVehicle:isValid()
    if not self.started and S.mode(self.vehicle) then return false end
    return original(self)
end

local function distance(player,vehicle)
    return (player:getX()-vehicle:getX())^2+(player:getY()-vehicle:getY())^2
end

function S.nearbyPacked(player)
    if not player or player:getVehicle() or player:isDead() then return end
    local nearest,best
    for _,vehicle in ipairs(VSC.AircraftScan.list()) do
        local mode=S.mode(vehicle)
        if mode and S.canChange(player,vehicle,mode) then
            local d=distance(player,vehicle)
            if not best or d<best then nearest,best=vehicle,d end
        end
    end
    return nearest
end

function S.addUnpackSlice(menu,player,vehicle)
    local mode=S.mode(vehicle)
    if not mode or not S.canChange(player,vehicle,mode) then return end
    menu:addSlice(getText('UI_VSC_AircraftUnpack'),getTexture('media/ui/vehicles/vehicle_repair.png'),
        queue,player,vehicle,mode)
end

local function aircraftAtCursor(player,index)
    local M,P,C=VSC.Math,VSC.IsometricPose,VSC.IsometricOutline
    local height=VSC.IsometricOcclusion.HEIGHT_SCALE
    local iso=VSC.IsometricPresentation.isometric()
    local x,y=getMouseX(),getMouseY()
    local depth
    if not iso then
        local mouse=Viewpoint and Viewpoint.Mouse
        if not mouse or not mouse.worldZ then return end
        local wx,wy,wz=mouse.worldX(),mouse.worldY(),mouse.worldZ()
        if not wx or not wy or not wz then return end
        depth=M.v(wx,wz*height,wy)
    end
    local function project(point)
        return isoToScreenX(index,point.x,point.z,point.y/height),
            isoToScreenY(index,point.x,point.z,point.y/height)
    end
    local selected,best
    for _,vehicle in ipairs(VSC.AircraftScan.list()) do
        local systems=VSC.AircraftSystems.get(vehicle)
        local profile=systems and systems.isometric
        local d=distance(player,vehicle)
        if profile and d<=225 and (not best or d<best) and not vehicle:isRemovedFromWorld()
            and math.floor(player:getZ())==math.floor(vehicle:getZ()) and vehicle:getAlpha(index)>.05 then
            local ok,body=pcall(P.read,vehicle,height,Vector3f.new())
            local assembly=ok and VSC.IsometricAssembly.snapshot(vehicle,profile.models)
            for _,component in ipairs(assembly and assembly.components or {}) do
                local edges=component.contour and profile.contours and profile.contours[component.contour]
                if edges and (depth and C.containsDepth(edges,component,assembly,body,depth)
                    or iso and C.containsScreen(edges,component,assembly,body,x,y,project)) then
                    selected,best=vehicle,d
                    break
                end
            end
        end
    end
    return selected
end

Events.OnFillWorldObjectContextMenu.Add(function(index,menu,_,test)
    local player=getSpecificPlayer(index)
    if not player or player:isDead() or player:getVehicle() then return end
    local joypad=JoypadState.players[index+1]
    local native=not joypad and IsoObjectPicker.Instance:PickVehicle(getMouseXScaled(),getMouseYScaled())
    local vehicle=native or (joypad and S.nearbyPacked(player)) or (not joypad and aircraftAtCursor(player,index))
    if not vehicle or not VSC.Registry.get(vehicle) then return end
    if test then return ISWorldObjectContextMenu.setTest() end
    if not native and not joypad then ISVehicleMenu.FillMenuOutsideVehicle(index,menu,vehicle,false) end
    local mechanics=getText('ContextMenu_VehicleMechanics')
    if not menu:getOptionFromName(mechanics) then menu:addOption(mechanics,player,ISVehicleMenu.onMechanic,vehicle) end
    local operation=S.mode(vehicle) or 'pack'
    if S.canChange(player,vehicle,operation) then
        local label=operation=='pack' and 'UI_VSC_AircraftPack' or 'UI_VSC_AircraftUnpack'
        menu:addOption(getText(label),player,queue,vehicle,operation)
    end
end)

local last=-1000
Events.OnTick.Add(function()
    local now=getTimestampMs()
    if now>=last and now-last<250 then return end
    last=now
    for _,vehicle in ipairs(VSC.AircraftScan.list())do
        if S.profiles[vehicle:getScriptName()] then S.apply(vehicle)end
    end
end)
