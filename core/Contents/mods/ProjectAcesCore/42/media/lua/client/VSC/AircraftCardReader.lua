-- Physical matching native Key, never a separate access-code or ignition state.
require "Vehicles/ISUI/ISVehicleMenu"
require "VSC/Registry"
require "VSC/VehicleKeys"
require "TimedActions/ISTimedActionQueue"
require "TimedActions/VSCCardReaderBypass"
VSC.AircraftCardReader={}
local C=VSC.AircraftCardReader
function C.context(player)
    local v=player and player:getVehicle()
    if not v or v:getDriver()~=player or not VSC.Registry.get(v) then return end
    return v
end
-- The stock key binding and radial both reach this callback. For aircraft,
-- a shutdown should go to the server even when another timed action is queued.
local vanillaShutOff=ISVehicleMenu.onShutOff
function ISVehicleMenu.onShutOff(player,...)
    local v=C.context(player)
    if not v then return vanillaShutOff(player,...) end
    if isClient() then
        sendClientCommand(player,"VSC","engineStop",{vehicleId=v:getId()})
    else
        v:shutOff()
    end
end
function C.read(player)
    local v=C.context(player);if not v then return {} end
    local item=v:getCurrentKey()
    local inserted=v:isKeysInIgnition() and item~=nil and item:getKeyId()==v:getKeyId()
    local available=VSC.VehicleKeys.find(player,v)~=nil
    return {vehicle=v,item=inserted and item or nil,inserted=inserted,available=available,
        running=v:isEngineRunning(),busy=v:isEngineStarted() or v:isStarting(),bypass=v:isHotwired()}
end
function C.toggle(player)
    if getGameSpeed and getGameSpeed()==0 then return false end
    local s=C.read(player);local v=s.vehicle
    if not v then return false end
    if s.inserted and (s.running or s.busy) then
        ISVehicleMenu.onShutOff(player)
    elseif s.busy then return false end
    if not s.inserted and not s.available then return false end
    if not s.inserted and not VSC.VehicleKeys.prepare(player,v) then return false end
    if getGameSpeed and getGameSpeed()>1 then setGameSpeed(1) end
    v:setKeysInIgnition(not s.inserted)
    return true
end
function C.engine(player)
    if getGameSpeed and getGameSpeed()==0 then return false end
    local s=C.read(player)
    if not s.vehicle or s.busy and not s.running then return false end
    if s.running then ISVehicleMenu.onShutOff(player)
    elseif s.inserted or s.bypass or s.available and VSC.VehicleKeys.prepare(player,s.vehicle) then ISVehicleMenu.onStartEngine(player)
    else return false end
    return true
end
function C.bypass(player,vehicle)
    if not VSCCardReaderBypass.available(player,vehicle) or not VSCCardReaderBypass.skilled(player) then
        return false
    end
    ISTimedActionQueue.add(VSCCardReaderBypass:new(player,vehicle))
    return true
end

function C.addBypassSlice(menu,player,vehicle)
    local action=VSCCardReaderBypass
    if not action.available(player,vehicle) then return end
    local skilled=action.skilled(player)
    local label=skilled and getText('UI_VSC_CardReaderBypass')
        or getText('UI_VSC_CardReaderBypassSkill',action.electronicsRequired)
    menu:addSlice(label,getTexture('media/ui/vehicles/ignition_hotwired.png'),
        skilled and C.bypass or nil,player,vehicle)
end
return C
