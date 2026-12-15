require 'VSC/Math'
require 'VSC/FlightTuning'
require 'VSC/IsometricPresentation'

local M=VSC.Math
local A={}
VSC.IsometricFlight=A
local worldUp=M.v(0,1,0)
local pitchAxis=M.v(1,0,0)
local rollAxis=M.v(0,0,1)

function A.available()
    local luaMode=VSC.CockpitDebug and VSC.CockpitDebug.luaSimulation()
    return (luaMode or not VSCSetJavaIsometric and not (VSC.PhysicsBridge and VSC.PhysicsBridge.ready))
        and VSC.IsometricPresentation.isometric()
end

local function angle(a)
    return math.atan2(math.sin(a),math.cos(a))
end

-- Lua-only assistance uses native forces and the same wheel contacts and speed
-- governor as free flight. There are no writes to pose or native readiness.
function A.step(state,body,input,d,dt,result)
    local f,c,p=d.flight,d.controls,d.physics
    local forward=M.rotate(body.orientation,rollAxis)
    local velocity=body.velocity
    local horizontal=M.v(velocity.x,0,velocity.z)
    local speed=M.length(horizontal)
    local calibrated=f.takeoffCalibration
    local rotation=(f.takeoffSpeedKmh or c.referenceSpeed*3.6)/3.6
    if calibrated then rotation=rotation*math.sqrt(body.mass/calibrated.referenceMassKg) end
    rotation=math.max(1,rotation)
    local weight=body.mass*p.gravity

    if body.grounded then
        if body.gearDown and input.engineAvailable and input.throttle>.05 and not input.brake
            and not input.parking and not input.reverse and input.pitch>.05
            and M.dot(horizontal,forward)>=rotation*.92 then
            local desiredLift=weight*(1+.18*input.pitch)
            local force=M.v(result.force.x,math.max(result.force.y,desiredLift),result.force.z)
            result.force=VSC.FlightTuning.limitForce(body,d,M.limit(force,body.mass*p.maxForcePerKg))
        end
        return nil,'GROUND ASSIST'
    end

    local heading=math.atan2(forward.x,forward.z)
    local upright=M.rotate(body.orientation,worldUp).y
    if not state then state={heading=heading,height=body.position.y} end
    local lift=M.clamp((speed/rotation-.55)/.35,0,1)
    local turn=M.clamp(input.yaw+.72*input.roll,-1,1)
    local turnRate=turn*math.min(c.yawRate,.6)*(.3+.7*lift)
    state.heading=angle(heading+M.clamp(angle(state.heading-heading)+turnRate*dt,-.32,.32))
    local orientation=M.axisAngle(worldUp,state.heading)
    local commandedPitch=input.pitch*.18
    local climb=input.pitch*(input.pitch>=0 and 7 or 6)*lift
    local landing=false
    local supports=body.wheelContact and body.wheelContact.nearSupport or 0
    if input.pitch<-.05 and body.gearDown and supports>=2 then
        -- Flare only over actual loaded support under the gear.
        climb=math.max(-1.6,climb);commandedPitch=.045;landing=true
    end
    local pitching=math.abs(input.pitch)>.02
    if pitching or state.pitching then state.height=body.position.y end
    state.pitching=pitching
    if lift<.99 or not input.engineAvailable then
        state.height=body.position.y
        climb=math.min(climb,-2.5-(1-lift)*4)
        commandedPitch=math.min(commandedPitch,-.035)
    elseif not pitching then
        climb=M.clamp((state.height-body.position.y)*.7,-3,3)
    end

    local target=M.multiply(orientation,M.axisAngle(pitchAxis,-commandedPitch))
    target=M.multiply(target,M.axisAngle(rollAxis,-turn*(landing and .12 or .43)*lift))
    local error=M.rotationVector(M.multiply(M.conjugate(body.orientation),target))
    local desired=M.limit(M.add(M.scale(error,2.8),M.v(0,turnRate,0)),1.3)
    local moment=M.limit(M.scale(M.sub(desired,body.rates),c.rateGain),c.maxAcceleration)
    result.torque=M.rotate(body.orientation,M.v(moment.x*body.mass*c.inertiaPerKg.x,
        moment.y*body.mass*c.inertiaPerKg.y,moment.z*body.mass*c.inertiaPerKg.z))
    result.desired=desired

    local axis=M.rotate(orientation,rollAxis)
    local along=M.dot(horizontal,axis)
    local side=M.sub(horizontal,M.scale(axis,along))
    local drag=f.density*f.area*(f.airSpeedScale or 1)^2*.5*(f.drag+.025+(input.brake and (f.airbrakeDrag or 0) or 0))
    local longitudinal=result.thrustN-drag*along*math.abs(along)-body.mass*p.gravity*math.sin(commandedPitch)
    local correction=M.limit(M.scale(side,-1.55*body.mass),body.mass*7)
    local supportedLift=M.clamp(lift*(.25+.75*math.max(0,upright)),0,1)
    local vertical=math.max(0,weight+body.mass*M.clamp((climb-velocity.y)*2.5,-7,6))*supportedLift
    local force=M.add(M.scale(axis,longitudinal),M.add(correction,M.v(0,vertical,0)))
    result.force=VSC.FlightTuning.limitForce(body,d,M.limit(force,body.mass*p.maxForcePerKg))
    return state,landing and 'ISOMETRIC FLARE' or 'ISOMETRIC ASSIST'
end

return A
