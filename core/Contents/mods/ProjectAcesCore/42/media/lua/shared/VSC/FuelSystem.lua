require "VSC/EnginePower"
require "VSC/Registry"
require "VSC/Fuel"
require "VSC/EngineShield"
VSC.FuelSystem={services={}}
function VSC.FuelSystem.new(config)
local S={vehicles=setmetatable({},{__mode="k"})}
local reserve=config.reserveFraction or .1;local rpmReference=config.rpmReference or 2500;local divisor=config.rateDivisor or 300
local leakThreshold=config.leakThreshold or 70;local leakDivisor=config.leakDivisor or 70000
function S.init(vehicle,part)
    if isClient() or vehicle:getScriptName()~=config.script then return end
    S.vehicles[vehicle]=true
    local data=part:getModData()
    if data[config.initKey] then return end
    if not part:getInventoryItem() then
        local item=instanceItem(config.item)
        if not item then print("[VSC] registered internal tank item unavailable");return end
        part:setInventoryItem(item)
        -- Fit the tank once, empty. Migration must not manufacture fuel.
        vehicle:transmitPartItem(part)
    end
    data[config.initKey]=true;vehicle:transmitPartModData(part)
end
function S.create(vehicle,part)
    if isClient() or vehicle:getScriptName()~=config.script then return end
    S.init(vehicle,part)
    if not part:getInventoryItem() then return end
    -- Creation only: delegate ChanceHasGas/InitialGas, good-car and easy-use
    -- branches to the installed game's callback. The pre-fitted custom tank is
    -- retained by VehicleUtils.createPartInventoryItem. Reload/migration uses
    -- init alone and must never randomize or manufacture fuel.
    Vehicles.Create.GasTank(vehicle,part)
    vehicle:transmitPartModData(part)
end
function S.drawExternal(vehicle,definition,external,kg)
        local drawn=0
        for _,group in ipairs(config.drawGroups) do
            local members={};local available=0
            for _,tank in ipairs(external) do
                for _,id in ipairs(group) do if tank.id==id and tank.amount>0 then members[#members+1]=tank;available=available+tank.amount end end
            end
            local litres=math.min(available,(kg-drawn)/(definition.fuel.densityKgL))
            if litres>0 and available>0 then
                for _,tank in ipairs(members) do
                    local used=litres*tank.amount/available;tank.amount=math.max(0,tank.amount-used)
                    tank.part:setContainerContentAmount(tank.amount,false,true);vehicle:transmitPartModData(tank.part)
                end
                drawn=drawn+litres*definition.fuel.densityKgL
            end
        end
        return drawn
end


-- Prime a small internal feed reserve after external-only refuelling, including at rest.
-- This is transfer, never fuel creation/consumption. Unloaded objects and pause hold it.
function S.prime(vehicle)
    if isClient() or isGamePaused() or vehicle.getSquare and not vehicle:getSquare() then return end
    local definition=VSC.Registry.get(vehicle);local part=vehicle:getPartById(config.part)
    if not definition or not definition.fuel or not part or not part:getInventoryItem() then return end
    local capacity=part:getContainerCapacity();local old=part:getContainerContentAmount()
    if capacity<=0 or old>=capacity*reserve then return end
    local kgPerUnit=definition.mass.fullInternalFuelKg/capacity
    local drawn=S.drawExternal(vehicle,definition,VSC.Fuel.external(vehicle,definition),(capacity*reserve-old)*kgPerUnit)
    if drawn>0 then part:setContainerContentAmount(old+drawn/kgPerUnit,false,true);vehicle:transmitPartModData(part) end
end

-- Aircraft-scoped prototype consumption. Works with both BaseVehicle and VirtualVehicle.
-- Do not call the globally patched car GasTank callback or vehicle:getModData().
function S.update(vehicle,part,elapsedMinutes)
    if not part:getInventoryItem() or elapsedMinutes<=0 or not vehicle:isEngineRunning() then return end
    -- Native disabled simulation includes waiting for an incomplete chunk ring.
    -- This is CarController enablement, not ordinary Bullet sleeping at idle.
    if vehicle.isPhysicsActive and not vehicle:isPhysicsActive() then return end
    local old=part:getContainerContentAmount()
    local definition=vehicle.getScriptName and VSC.Registry.get(vehicle)
    if definition then VSC.EngineShield.guardFuel(vehicle,definition) end
    local external=definition and definition.fuel and VSC.Fuel.external(vehicle,definition) or {}
    local capacity=part.getContainerCapacity and part:getContainerCapacity() or 0
    local kgPerUnit=definition and definition.mass and capacity>0 and definition.mass.fullInternalFuelKg/capacity or 1
    -- Feed the internal reservoir before native empty-tank checks. Equal left/right
    -- draw preserves balance; the centreline group is exhausted first.
    local function draw(kg) return S.drawExternal(vehicle,definition,external,kg) end
    if old<=0 and #external==0 then if vehicle.shutOff then vehicle:shutOff() end;return end
    local rpm=math.max(0,tonumber(tostring(vehicle:getEngineSpeed())) or 0)
    local multiplier=math.max(0,tonumber(SandboxVars.CarGasConsumption) or 1)
    -- Provisional litres per game minute, scaled by native RPM and sandbox consumption.
    local boost=VSC.EnginePower.fuelMultiplier(vehicle,getTimestampMs and VSC.Math.number(getTimestampMs()))
    local rate=multiplier*(rpm/rpmReference)/divisor*boost
    local leak=math.max(0,leakThreshold-part:getCondition())/leakDivisor
    local required=elapsedMinutes*rate*kgPerUnit
    local fromExternal=#external>0 and draw(required) or 0
    local amountAfter=math.max(0,old-(required-fromExternal)/kgPerUnit-elapsedMinutes*leak)
    if #external>0 and amountAfter<capacity*reserve then amountAfter=amountAfter+draw((capacity*reserve-amountAfter)*kgPerUnit)/kgPerUnit end
    part:setContainerContentAmount(amountAfter,false,true)
    local amount=part:getContainerContentAmount()
    if amount<=0 and vehicle.shutOff then vehicle:shutOff() end
    if VehicleUtils.compareFloats(old,amount,amount<0.5 and 2 or 1) then vehicle:transmitPartModData(part) end
end

function S.checkEngine(vehicle,part)
    if VSC.AircraftStorage and VSC.AircraftStorage.mode(vehicle) then return false end
    if not part:getInventoryItem() then return false end
    local d=VSC.Registry.get(vehicle)
    return d and VSC.Fuel.read(vehicle,d).totalKg>0 or false
end

VSC.FuelSystem.services[#VSC.FuelSystem.services+1]=S
return S
end
local due=0
Events.OnTick.Add(function()
 if isClient()then return end
 local now=getTimestampMs();if now<due and due-now<250 then return end;due=now+250
 for _,service in ipairs(VSC.FuelSystem.services)do for vehicle in pairs(service.vehicles)do service.prime(vehicle)end end
end)
return VSC.FuelSystem
