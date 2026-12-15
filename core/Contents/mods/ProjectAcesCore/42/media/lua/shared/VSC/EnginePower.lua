require "VSC/Math"
require "VSC/EngineShield"
require "VSC/Fuel"
VSC.EnginePower={records=setmetatable({},{__mode="k"})}
local E,M=VSC.EnginePower,VSC.Math
function E.fraction(input,flight)
    local p=flight and flight.afterburner
    if not p or not input or not M.finite(input.throttle) or input.throttle<1 then return 0 end
    return M.finite(input.afterburner) and M.clamp(input.afterburner,0,1) or 0
end
function E.available(vehicle,definition)
    if not vehicle or not vehicle:isEngineRunning() then return false end
    if VSC.AircraftStorage and VSC.AircraftStorage.mode(vehicle) then return false end
    local water=VSC.WaterAdapter and VSC.WaterAdapter.records[vehicle]
    local saved=VSC.WaterState and VSC.WaterState.get(vehicle)
    if saved and saved.floating then return false end
    if water and water.floating then return false end
    local profile=definition and definition.mass
    if profile and profile.nativeFuelPart and vehicle.getPartById then
        local tank=vehicle:getPartById(profile.nativeFuelPart)
        if not tank or not tank:getInventoryItem() then return false end
        local fuel=M.number(tank:getContainerContentAmount())
        return fuel~=nil and (fuel>0 or (definition.fuel and VSC.Fuel.read(vehicle,definition).externalKg>0))
    end
    return true
end
function E.thrust(input,definition,mass)
    local f=definition.flight
    local dry=f.maxThrustN or mass*definition.physics.gravity*f.thrustWeight
    return M.clamp(input.throttle or 0,0,1)*dry+E.fraction(input,f)*((f.afterburner and f.afterburner.maxThrustN or dry)-dry)
end
-- Server-only caller must validate driver, lease, sequence and rate first.
function E.accept(vehicle,driver,targets,at,definition)
    E.records[vehicle]={driver=driver,amount=E.fraction(targets,definition.flight),at=at}
end
function E.current(vehicle,at)
    if not vehicle or not vehicle.getDriver or not M.finite(at) then return 0 end
    local driver=vehicle:getDriver();if not driver then return 0 end
    local runtime=VSC.Runtime
    if not (isServer and isServer()) and runtime and runtime.armed and not runtime.manualPause
        and runtime.vehicleId==vehicle:getId() and getPlayer and driver==getPlayer()
        and runtime.visualAt and at>=runtime.visualAt and at-runtime.visualAt<1800 then
        local d=VSC.Registry.get(vehicle)
        return d and E.fraction(runtime.visual,d.flight) or 0
    end
    local entry=E.records[vehicle]
    if entry and entry.driver==driver and at>=entry.at and at-entry.at<1800 then return entry.amount end
    return 0
end
function E.fuelMultiplier(vehicle,at)
    local d=vehicle and vehicle.getScriptName and VSC.Registry.get(vehicle)
    local p=d and d.flight.afterburner
    return p and 1+(p.fuelMultiplier-1)*E.current(vehicle,at) or 1
end
return E
