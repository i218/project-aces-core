require "Vehicles/ISUI/ISVehicleMechanics"
require "VSC/AircraftSystems"
require "VSC/EnginePower"
require "VSC/EngineShield"
VSC.EngineTelemetry={}
local E=VSC.EngineTelemetry
function E.powerLabel(vehicle)
    local d=vehicle and VSC.Registry.get(vehicle)
    local systems=VSC.AircraftSystems.get(vehicle);if not d or not systems or not systems.engineLabel then return end
    local rated=d.flight.afterburner and d.flight.afterburner.maxThrustN or d.flight.maxThrustN
    local r=VSC.Runtime
    local demand=r and r.vehicleId==vehicle:getId() and r.throttle or 0
    local thrust=vehicle:isEngineRunning() and VSC.EnginePower.thrust({throttle=demand,afterburner=r and r.afterburner},d,1)*VSC.EngineShield.factor(vehicle,d) or 0
    return getText(systems.engineLabel.key,string.format("%.1f",thrust/1000),string.format("%.1f",rated/1000))
end
-- Native engineForce stays zero: giving it horsepower would reactivate the car drivetrain.
-- Temperature/condition/quality continue to use the real native engine part and callbacks.
local original=ISVehicleMechanics.drawText
function ISVehicleMechanics:drawText(text,...)
    local prefix=getText("IGUI_EnginePower")..": "
    if type(text)=="string" and text:sub(1,#prefix)==prefix then
        text=E.powerLabel(self.vehicle) or text
    end
    return original(self,text,...)
end
return E
