require "VSC/MenuModel"
require 'VSC/ModelVisibility'
require 'VSC/Registry'
require 'VSC/ParkedExit'
VSC.CockpitDebug={}
local D,V=VSC.CockpitDebug,VSC.ModelVisibility
function D.allowed(vehicle)
 local p=getPlayer();return isDebugEnabled() and p and p:getVehicle()==vehicle and VSC.Registry.get(vehicle)~=nil
end
function D.reset()
 for part in pairs(D.masked or {})do V.mask(part,nil)end
 D.masked={};D.hidden={};D.vehicle=nil
end
function D.apply(vehicle)
 for part in pairs(D.masked or {})do V.mask(part,nil)end;D.masked={}
 local definition=VSC.Registry.get(vehicle);local masks={}
 for _,group in ipairs(definition and definition.debugVisualLayers or {})do
  if D.hidden[group.id]then for _,entry in ipairs(group.models)do
   local part=vehicle:getPartById(entry.part)
   if part then
    local mask=masks[part] or {models={}};masks[part]=mask
    if entry.model then mask.models[entry.model]=true else mask.all=true end
   end
  end end
 end
 for part,mask in pairs(masks)do if V.mask(part,mask)then D.masked[part]=true end end
end
function D.toggle(vehicle,id)
 if not D.allowed(vehicle)then return end
 if D.vehicle~=vehicle then D.reset();D.vehicle=vehicle end
 D.hidden[id]=not D.hidden[id];D.apply(vehicle)
end
function D.menu(context,player)
 local v=player and player:getVehicle();local d=v and VSC.Registry.get(v)
 if not d or not d.debugVisualLayers or not D.allowed(v)then return end
 local row=context:addOption(getText('UI_VSC_DebugCockpitLayers'),nil,nil)
 local sub=VSC.MenuModel.submenu(context);context:addSubMenu(row,sub)
 for _,g in ipairs(d.debugVisualLayers)do
  local option=sub:addOption(getText(g.label),v,D.toggle,g.id)
  option.checkMark=not (D.vehicle==v and D.hidden[g.id])
 end
 sub:addOption(getText('UI_VSC_DebugRestoreLayers'),nil,D.reset)
end
function D.luaSimulation()
    return D.luaPresentation == true and not isClient()
end

local function canSwitch(player, vehicle)
    local runtime=VSC.Runtime
    return runtime.debugAllowed() and player and vehicle and player==getPlayer() and not player:isDead()
        and getNumActivePlayers()==1 and player:getVehicle()==vehicle and vehicle:getDriver()==player
        and not vehicle:isRemovedFromWorld() and runtime.vehicleObject==vehicle
        and not (runtime.streamingMomentum and runtime.streamingMomentum.waiting)
        and not (VSC.AircraftTeleport and VSC.AircraftTeleport.busy(vehicle))
        and (D.luaPresentation or VSC.IsometricPresentation.isometric())
        and VSC.ParkedExit.ready(vehicle)
end

local function setFlightMode(luaMode)
    if VSC.IsometricPresentation then VSC.IsometricPresentation.reset() end
    if VSC.IsometricOverlay then VSC.IsometricOverlay.close() end
    if not VSCSetDebugLuaFlightMode(luaMode) then return false end
    D.luaPresentation=luaMode
    return true
end

function D.switchFlightMode(player, vehicle)
    if not VSCSetDebugLuaFlightMode or not canSwitch(player, vehicle) then return end
    if not setFlightMode(not D.luaPresentation) then return end
    local runtime=VSC.Runtime
    runtime.isometricFlight=nil
    runtime.previous=nil
    VSC.Physics.invalidate(vehicle)
    if VSC.RayLoading then VSC.RayLoading.tick() end
end

function D.flightModeMenu(context, player)
    local vehicle=player and player:getVehicle()
    if not VSCSetDebugLuaFlightMode or not VSC.Registry.get(vehicle) or vehicle:getDriver()~=player then return end
    local key=D.luaPresentation and 'UI_VSC_DebugUseJavaFlight'
        or isClient() and 'UI_VSC_DebugUseLuaView' or 'UI_VSC_DebugUseLuaFlight'
    local option=context:addOption(getText(key),player,D.switchFlightMode,vehicle)
    option.notAvailable=not canSwitch(player,vehicle)
    if option.notAvailable then
        local tooltip=ISWorldObjectContextMenu.addToolTip()
        tooltip.description=getText('UI_VSC_DebugFlightModeParked')
        option.toolTip=tooltip
    end
end

local function launchBody(player,vehicle)
    local r=VSC.Runtime
    if not player or not vehicle or player~=getPlayer() or vehicle:getDriver()~=player or not D.allowed(vehicle)
        or player:isDead() or r.bench or r.manualPause or vehicle:isRemovedFromWorld()
        or (isClient() and (not r.adminAllowed() or not vehicle:isLocalPhysicSim()))
        or (VSC.AircraftTeleport and VSC.AircraftTeleport.busy(vehicle))
        or (VSCAircraftWaitingForChunks and VSCAircraftWaitingForChunks(vehicle)) then return end
    local definition=VSC.Registry.get(vehicle)
    local water=VSC.WaterState and VSC.WaterState.get(vehicle)
    if water and water.floating then return end
    local body=VSC.Physics.read(vehicle,nil,.01,definition,true)
    if body.grounded==true then return body end
end

function D.launch(player,vehicle)
    local body=launchBody(player,vehicle)
    if not body then return false end
    local r=VSC.Runtime
    local heading=VSC.Autopilot.heading(body.orientation)
    vehicle:setPhysicsActive(true,false)
    vehicle:setAngles(0,math.deg(heading),0)
    local transform=vehicle:getWorldTransform(Transform.new());local origin=transform:getOrigin()
    origin:set(origin:x(),body.position.y+250,origin:z())
    vehicle:setWorldTransform(transform)
    r.previous=nil;r.body=nil;r.result=nil;r.autopilot=nil;r.pendingLevel=nil;r.isometricFlight=nil
    r.streamingMomentum=nil;r.boundaryDamage=nil
    if VSC.RestAdapter then VSC.RestAdapter.records[vehicle:getId()]=nil end
    if VSC.FlightPersistence then VSC.FlightPersistence.pending[vehicle]=nil end
    VSC.Physics.invalidate(vehicle)
    return true
end

function D.launchMenu(context,player)
    local vehicle=player and player:getVehicle()
    local row=context:addOption(getText('UI_VSC_DebugLaunchAircraft'),player,D.launch,vehicle)
    row.notAvailable=not launchBody(player,vehicle)
end

local function restoreFlightMode()
    if D.luaPresentation and VSCSetDebugLuaFlightMode then setFlightMode(false) end
end
for _,name in ipairs({'OnDisconnect','OnMainMenuEnter','OnGameStart'}) do
    if Events[name] then Events[name].Add(restoreFlightMode) end
end
D.reset()
Events.OnTick.Add(function()if D.vehicle and not D.allowed(D.vehicle)then D.reset()end end)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(D.reset)end
return D
