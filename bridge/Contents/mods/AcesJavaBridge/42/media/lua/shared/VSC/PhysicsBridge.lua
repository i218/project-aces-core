require "VSC/Registry"
require "VSC/FlightTuning"
require "VSC/EngineShield"
VSC.PhysicsBridge={ready=false}
local B=VSC.PhysicsBridge
function B.register()
    B.ready=false
    if not VSCClearAircraftPhysics or not VSCRegisterAircraftPhysics then
        VSC.FlightTuning.applyAll()
        print("[VSC] speed bridge missing; Lua takeoff fallback active; approve Aces Java Bridge in ZombieBuddy and restart")
        return
    end
    local ok=pcall(VSCClearAircraftPhysics)
    for _,d in pairs(VSC.Registry.vehicles) do
        if ok then
            if VSCRegisterAircraftEngineShield and d.engineShield then VSCRegisterAircraftEngineShield(d.script,d.engineShield.part) end
            if VSCSetAircraftFullEngineShield and d.engineShield then VSCSetAircraftFullEngineShield(d.script,VSC.EngineShield.full(d)) end
            if VSCRegisterAircraftFuelShield and d.fuelShield then VSCRegisterAircraftFuelShield(d.script,d.fuelShield.part) end
            if VSCRegisterAircraftPartArmour then for target,rule in pairs(d.partArmour or {})do VSCRegisterAircraftPartArmour(d.script,target,rule.part)end end
            local called,registered=pcall(VSCRegisterAircraftPhysics,d.script)
            ok=called and registered==true
        end
    end
    if not ok then
        pcall(VSCClearAircraftPhysics);VSC.FlightTuning.applyAll()
        print("[VSC] speed profile registration failed; Lua takeoff fallback active")
        return
    end
    B.ready=true
    VSC.FlightTuning.applyAll()
    print("[VSC] aircraft speed bridge active; unobstructed aircraft wheel-speed ceiling removed")
end
Events.OnGameStart.Add(B.register)
Events.OnServerStarted.Add(B.register)
