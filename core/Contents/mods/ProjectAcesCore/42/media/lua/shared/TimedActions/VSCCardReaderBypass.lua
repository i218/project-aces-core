require "TimedActions/ISBaseTimedAction"
require "Vehicles/TimedActions/ISHotwireVehicle"
require "VSC/Registry"

VSCCardReaderBypass=ISBaseTimedAction:derive("VSCCardReaderBypass")
local B=VSCCardReaderBypass
B.electronicsRequired=6

function B.available(player,vehicle)
    return player and vehicle and not player:isDead() and player:getVehicle()==vehicle
        and vehicle:getDriver()==player and not vehicle:isRemovedFromWorld()
        and VSC.Registry.get(vehicle) and not vehicle:isKeysInIgnition() and not vehicle:isHotwired()
        and not vehicle:isEngineRunning() and not vehicle:isEngineStarted() and not vehicle:isStarting()
end

function B.skilled(player)
    return player:getPerkLevel(Perks.Electricity)>=B.electronicsRequired
end

function B:isValid()
    return B.available(self.character,self.vehicle) and B.skilled(self.character) or false
end

function B:complete()
    if isClient() or not B.isValid(self) then return false end
    -- The resulting ignition state is persisted and replicated by the native vehicle.
    self.vehicle:cheatHotwire(true,false)
    return true
end

function B:getDuration()
    return self.character:isTimedActionInstant() and 1 or 200
end

function B:new(character,vehicle)
    local action=ISBaseTimedAction.new(self,character)
    action.vehicle=vehicle
    action.maxTime=action:getDuration()
    action.stopOnWalk=false
    action.stopOnRun=false
    return action
end

-- Native hotwiring still belongs to cars. Guard both the client action and the
-- authority's completion, including when the seat or vehicle changed mid-action.
local vanillaIsValid=ISHotwireVehicle.isValid
local vanillaComplete=ISHotwireVehicle.complete
local function aircraft(action)
    return VSC.Registry.get(action.character:getVehicle())~=nil
end
function ISHotwireVehicle:isValid(...)
    if aircraft(self) then return false end
    return vanillaIsValid(self,...)
end
function ISHotwireVehicle:complete(...)
    if aircraft(self) then return false end
    return vanillaComplete(self,...)
end

return B
