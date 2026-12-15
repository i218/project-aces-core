require "VSC/Math"
require "VSC/EnginePower"
require "VSC/Simulation/Ground"
require "VSC/FlightTuning"
require "VSC/Flaperons"
require "VSC/LeadingEdgeFlaps"
local M=VSC.Math
VSC.FixedWing={}
function VSC.FixedWing.solve(body,input,definition,bench)
    VSC.FlightTuning.apply(definition)
    local p,f,c=definition.physics,definition.flight,definition.controls
    local flap=not bench and VSC.Flaperons.effects(input.flaperons,definition) or nil
    local roll=flap and flap.roll or input.roll
    local q=body.orientation
    local localVelocity=M.rotate(M.conjugate(q),body.velocity)
    local speed=M.length(localVelocity)
    local forward=M.rotate(q,M.v(0,0,1));local up=M.rotate(q,M.v(0,1,0))
    local aerodynamicSpeed=speed*(f.airSpeedScale or 1)
    local force=M.v();local alpha=0;local cl=0;local lef=nil;local pressure=0;local stallAngle=f.stallAngle
    if bench then
        -- Laboratory gravity compensation, explicitly NOT a flight model.
        force=M.v(0,body.mass*p.gravity*(1+0.5*(input.lift or 0))-body.mass*body.velocity.y*1.5,0)
    elseif speed>1e-6 then
        -- Full airflow angle, including sideways/backwards motion. No forward-speed gate.
        alpha=math.atan2(-localVelocity.y,localVelocity.z)
        local beta=math.atan2(localVelocity.x,math.sqrt(localVelocity.y^2+localVelocity.z^2))
        lef=VSC.LeadingEdgeFlaps.effects(input.lef,definition,alpha,beta)
        stallAngle=lef and lef.stallAngle or f.stallAngle
        local absolute=math.abs(alpha)
        local maximum=f.maxLift+(flap and flap.maxLift or 0)+(lef and lef.maxLift or 0)
        local attached=M.clamp(f.liftOffset+f.liftSlope*(lef and lef.slopeFactor or 1)*alpha+(flap and flap.lift or 0),-f.maxLift,maximum)
        local beyond=math.max(0,absolute-stallAngle)
        attached=attached*math.max(0.12,1-beyond/stallAngle)
        -- Preserve the existing stall transition. Beyond stall, smoothly join a
        -- provisional flat-plate polar; it remains continuous through 90/180 degrees.
        local blend=M.clamp(beyond/(math.pi/2-stallAngle),0,1)
        blend=blend*blend*(3-2*blend)
        cl=attached*(1-blend)+f.maxLift*math.sin(2*alpha)*blend
        pressure=0.5*f.density*aerodynamicSpeed*aerodynamicSpeed
        -- Cross(span, flow) would point down; flow x span points up in forward flight.
        -- Unlike a normalised projection of up, this direction does not flip at 90 deg.
        local right=M.rotate(q,M.v(1,0,0))
        local liftDir=M.unit(M.cross(body.velocity,right))
        local lift=M.scale(liftDir,pressure*f.area*cl*(f.airframeEfficiency or 1))
        local cd=f.drag+(flap and flap.drag or 0)+(lef and lef.drag or 0)+f.inducedDrag*cl*cl+(f.postStallDrag or 1.1)*math.sin(alpha)^2*blend
        local drag=M.scale(M.unit(body.velocity),-pressure*f.area*cd)
        local side=M.rotate(q,M.v(-localVelocity.x*body.mass*f.sideDrag,0,0))
        force=M.add(lift,M.add(drag,side))
    end
    local thrust=VSC.EnginePower.thrust(input,definition,body.mass)*(body.engineFactor or 1)
    if not bench then force=M.add(force,M.scale(forward,thrust)) end
    -- The same pedal deploys the aerodynamic brake before and after touchdown.
    local airbrake=not bench and input.brake==true
    if airbrake and speed>0 then
        local drag=0.5*f.density*aerodynamicSpeed*aerodynamicSpeed*f.area*(f.airbrakeDrag or 0)
        force=M.add(force,M.scale(M.unit(body.velocity),-drag))
    end
    local wheelBrake=not bench and body.fullContact==true and (input.brake==true or input.parking==true)
    local authority=bench and 1 or M.clamp(speed/c.referenceSpeed,0.05,1)
    local ground=not bench and body.grounded==true and definition.ground~=nil
    local desired=M.v(-input.pitch*c.pitchRate,input.yaw*c.yawRate,-roll*c.rollRate)
    if input.autoRates then desired=M.v(input.autoRates.x,input.autoRates.y,flap and -flap.roll*c.rollRate or input.autoRates.z) end
    local torque
    if input.direct and not input.autoRates then
        torque=M.v(-input.pitch*c.pitchRate,input.yaw*c.yawRate,-roll*c.rollRate)
        torque=M.scale(torque,c.directGain*authority)
        torque=M.sub(torque,M.scale(body.rates,c.passiveDamping*authority))
    else
        torque=M.scale(M.sub(desired,body.rates),c.rateGain*authority)
    end
    torque=M.v(M.clamp(torque.x,-c.maxAcceleration,c.maxAcceleration)*body.mass*c.inertiaPerKg.x,
        M.clamp(torque.y,-c.maxAcceleration,c.maxAcceleration)*body.mass*c.inertiaPerKg.y,
        M.clamp(torque.z,-c.maxAcceleration,c.maxAcceleration)*body.mass*c.inertiaPerKg.z)
    local steering=0
    local targetSpeed
    if ground then
        local airYaw=torque.y
        -- Tire forces act along the loaded horizontal runway, not the pitched wing plane.
        -- In particular, rollout braking must not push a nose-high aircraft into the ground.
        local horizontalForward=M.unit(M.v(forward.x,0,forward.z))
        local horizontalRight=M.cross(M.v(0,1,0),horizontalForward)
        local runwayVelocity=M.v(M.dot(body.velocity,horizontalRight),0,M.dot(body.velocity,horizontalForward))
        local taxiForce,yawTorque,angle,yawRate,target,contactForces=VSC.Ground.solve(body,input,definition,runwayVelocity)
        force=M.add(force,M.add(M.scale(horizontalRight,taxiForce.x),M.scale(horizontalForward,taxiForce.z)))
        targetSpeed=target;steering=angle
        if not body.wheelContact or body.wheelContact.steering then desired.y=yawRate;torque.y=yawTorque end
        -- Keep stick pitch/roll from tipping the aircraft during slow taxi; fade into flight controls.
        local stick=M.clamp((speed-definition.ground.stickStartSpeed)/definition.ground.stickBlendSpeed,0,1)
        torque.x=torque.x*stick;torque.z=torque.z*stick
        if contactForces then
            -- Aerodynamic moments remain about the mass centre. Tyre moments are
            -- the sum of point x force at the actual loaded wheel positions.
            torque.y=yawTorque+airYaw*(body.wheelContact and body.wheelContact.steering==false and 1 or stick)
        end
        if wheelBrake or input.throttle<0 or (input.reverse and input.throttle<=0.01) then
            force=M.sub(force,M.scale(forward,thrust))
        end
    end
    if lef then
        local profile=f.lef
        local moment=pressure*f.area*profile.meanChordM*lef.pitchCoefficient
        local bound=body.mass*c.inertiaPerKg.x*profile.maxPitchAcceleration
        torque.x=torque.x+M.clamp(moment,-bound,bound)
    end
    force=VSC.FlightTuning.limitForce(body,definition,M.limit(force,body.mass*p.maxForcePerKg))
    return {grounded=ground,wheelBrake=wheelBrake,airbrake=airbrake,parking=input.parking==true,steering=steering,force=force,torque=M.rotate(q,torque),
        lef=input.lef,lefEffects=lef,stallAngle=stallAngle,flaperons=input.flaperons,flaperonEffects=flap,speed=speed,throttle=input.throttle,thrustN=thrust,afterburner=VSC.EnginePower.fraction(input,f),targetSpeed=targetSpeed,alpha=alpha,liftCoefficient=cl,desired=desired}
end
