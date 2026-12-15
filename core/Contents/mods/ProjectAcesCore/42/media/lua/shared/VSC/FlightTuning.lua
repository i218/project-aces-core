require "VSC/Math"
VSC.FlightTuning={}
local T=VSC.FlightTuning
local limits={TakeoffSpeedKmh={40,600,99},MaxSpeedKmh={1,3000,0},WaterMode={1,2,1},AirframeEfficiency={.25,4,1,true}}
local function valid(value,range)
    local n=tonumber(value)
    if not n or not VSC.Math.finite(n) or (not range[4] and n~=math.floor(n)) then return nil end
    if (not range[4] and n==0) or (n>=range[1] and n<=range[2]) then return n end
end
-- Pack-owned namespace; missing/-1/invalid overrides inherit each option separately.
function T.resolve(d,key)
    local range=assert(limits[key],"unknown flight setting")
    local vars=type(SandboxVars)=="table" and SandboxVars or {}
    local common=type(vars.VehicleSystemsCore)=="table" and vars.VehicleSystemsCore or {}
    local individual=d.sandboxGroup and vars[d.sandboxGroup]
    local override=type(individual)=="table" and valid(individual[key],range)
    if override~=nil and override~=false then return override end
    return valid(common[key],range) or range[3]
end
function T.apply(d)
    local maximum=T.resolve(d,"MaxSpeedKmh")
    local efficiency=T.resolve(d,"AirframeEfficiency")
    d.flight.airframeEfficiency=efficiency
    d.flight.maxSpeedRequestedKmh=maximum
    d.flight.maxSpeedKmh=maximum
    local c=d.flight.takeoffCalibration
    if not c then return end
    if not c.baseline then
        c.baseline={airSpeedScale=d.flight.airSpeedScale,takeoffSpeedKmh=d.flight.takeoffSpeedKmh,
            stickStartSpeed=d.ground.stickStartSpeed,stickBlendSpeed=d.ground.stickBlendSpeed,
            referenceSpeed=d.controls.referenceSpeed}
    end
    local requested=T.resolve(d,"TakeoffSpeedKmh")
    local luaMode=VSC.CockpitDebug and VSC.CockpitDebug.luaSimulation()
    local speed=not luaMode and VSC.PhysicsBridge and VSC.PhysicsBridge.ready and requested or math.min(requested,c.luaMaxKmh)
    d.flight.takeoffRequestedKmh=requested
    -- Reconcile on every application: the maximum may change without recalibration.
    local speedFactor=1/math.sqrt(efficiency)
    local rotation=(speed>0 and speed or (c.baseline.takeoffSpeedKmh or 0))*speedFactor
    if maximum>0 and rotation>0 then d.flight.maxSpeedKmh=math.max(maximum,rotation+10) end
    if c.appliedKmh==speed and c.appliedEfficiency==efficiency then return end
    if speed==0 then
        local base=c.baseline
        d.flight.airSpeedScale=base.airSpeedScale;d.flight.takeoffSpeedKmh=base.takeoffSpeedKmh and base.takeoffSpeedKmh*speedFactor
        d.ground.stickStartSpeed=base.stickStartSpeed*speedFactor;d.ground.stickBlendSpeed=base.stickBlendSpeed*speedFactor
        d.controls.referenceSpeed=base.referenceSpeed*speedFactor
    else
        local target=speed/3.6
        local rotationLift=d.flight.liftOffset+d.flight.liftSlope*c.rotationAoA
        d.flight.takeoffSpeedKmh=rotation
        d.flight.airSpeedScale=math.sqrt(2*c.referenceMassKg*d.physics.gravity/
            (d.flight.density*d.flight.area*rotationLift))/target
        d.ground.stickStartSpeed=target*speedFactor*0.85
        d.ground.stickBlendSpeed=target*speedFactor*0.15
        d.controls.referenceSpeed=target*speedFactor
    end
    c.appliedKmh=speed;c.appliedEfficiency=efficiency
end
-- Payload raises rotation speed by sqrt(mass/reference). The governor must not
-- prevent a heavier aircraft from reaching that speed; it does not create lift/thrust.
function T.maximum(d,mass)
    local maximum=d.flight.maxSpeedKmh or 0
    local c=d.flight.takeoffCalibration
    if maximum>0 and c and mass and mass>c.referenceMassKg then
        maximum=math.max(maximum,(d.flight.takeoffSpeedKmh or 0)*math.sqrt(mass/c.referenceMassKg)+10)
    end
    return maximum
end
-- Force-based governor, including gravity along a dive. No pose/velocity writes,
-- heading lock or changes to perpendicular lift/steering. A short transient is possible.
function T.limitForce(body,d,force)
    local maximum=T.maximum(d,body.mass)
    local speed=VSC.Math.length(body.velocity)
    if maximum<=0 or speed<1e-6 then return force end
    local M=VSC.Math
    local direction=M.scale(body.velocity,1/speed)
    local along=M.dot(force,direction)
    local gravity=-d.physics.gravity*direction.y
    local allowed=body.mass*((maximum/3.6-speed)/0.1-gravity)
    if along>allowed then return M.sub(force,M.scale(direction,along-allowed)) end
    return force
end
function T.applyAll()
    for _,d in pairs(VSC.Registry.vehicles) do T.apply(d) end
end
