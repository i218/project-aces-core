require "VSC/Math"
require "VSC/Avionics"
require "VSC/EnginePower"
local M=VSC.Math
VSC.Motion={}
local A=VSC.Motion
-- Cosmetic protocol only. Never applies physical forces or trusts client model names.
A.keys={"pitch","roll","yaw","airbrake","nose"}
function A.valid(t)
    if type(t)~="table" then return false end
    for _,k in ipairs(A.keys) do
        if not M.finite(t[k]) or t[k]<-1 or t[k]>1 then return false end
    end
    if t.flapRight~=nil or t.flapLeft~=nil then
        for _,key in ipairs({"flapRight","flapLeft"}) do
            if not M.finite(t[key]) or t[key]<-1 or t[key]>1 then return false end
        end
    end
    if t.aileronRight~=nil or t.aileronLeft~=nil then
        for _,key in ipairs({"aileronRight","aileronLeft"}) do
            if not M.finite(t[key]) or t[key]<-1 or t[key]>1 then return false end
        end
    end
    for _,key in ipairs({"brake","parking","landing","lef","afterburner","toeBrakeLeft","toeBrakeRight"}) do
        if t[key]~=nil and (not M.finite(t[key]) or t[key]<0 or t[key]>1) then return false end
    end
    return t.airbrake>=0 and (t.throttle==nil or (M.finite(t.throttle) and t.throttle>=0 and t.throttle<=1))
end
-- Source select condition: only fully stowed geometry disappears, not travelling legs.
function A.gearVisible(descriptor,position)
    return not (descriptor and descriptor.hideWhenStowed and position==0)
end
function A.neutral() return {pitch=0,roll=0,yaw=0,airbrake=0,nose=0,throttle=0} end
function A.controls(input,result,definition)
    local c=definition.controls
    local pitch,roll,yaw=input.pitch,input.roll,input.yaw
    if input.autoRates then
        pitch=-input.autoRates.x/c.pitchRate;roll=-input.autoRates.z/c.rollRate;yaw=input.autoRates.y/c.yawRate
    end
    local profile=definition.flight and definition.flight.flaperons
    local flap=profile and result.flaperonEffects
    local lefProfile=definition.flight and definition.flight.lef
    local lef=result.lef
    return {lef=lef and lefProfile and M.clamp(lef.positionRad/lefProfile.maxRad,0,1) or nil,brake=input.brake and 1 or 0,parking=input.parking and 1 or 0,landing=result.flaperons and result.flaperons.landing and 1 or 0,
        toeBrakeLeft=input.toeBrakeLeft,toeBrakeRight=input.toeBrakeRight,
        aileronRight=flap and flap.aileronRightRad and flap.aileronRightRad/profile.ailerons.maxDownRad,
        aileronLeft=flap and flap.aileronLeftRad and flap.aileronLeftRad/profile.ailerons.maxDownRad,
        flapRight=flap and flap.rightRad/profile.maxDownRad,flapLeft=flap and flap.leftRad/profile.maxDownRad,
        pitch=M.clamp(pitch,-1,1),roll=M.clamp(roll,-1,1),yaw=M.clamp(yaw,-1,1),
        airbrake=result.airbrake and 1 or 0,afterburner=VSC.EnginePower.fraction(input,definition.flight),throttle=M.clamp(input.throttle or 0,0,1),
        nose=result.grounded and M.clamp(result.steering/math.rad(32),-1,1) or 0}
end
-- Pack-owned provisional area schedule, not thrust vectoring or engine simulation.
function A.nozzle(t,profile,running)
    if not profile then return 0 end
    if not running then return profile.off end
    local throttle=M.clamp(t.throttle or 0,0,1)
    local dry=profile.idle*(1-throttle)+profile.full*throttle
    local boost=throttle==1 and M.clamp(t.afterburner or 0,0,1) or 0
    return dry+((profile.afterburner or profile.full)-dry)*boost
end
function A.channel(t,name,canopy,nozzle)
    if name=="nozzle" then return nozzle or 0 end
    if name=="canopy" then return canopy or 0 end
    if name=="tailRight" then return M.clamp(t.pitch-t.roll*0.5,-1,1) end
    if name=="tailLeft" then return M.clamp(-t.pitch-t.roll*0.5,-1,1) end
    -- Both source aileron axes point toward negative native X: positive is down.
    if name=="aileronRight" then return t.aileronRight~=nil and t.aileronRight or t.roll end
    if name=="aileronLeft" then return t.aileronLeft~=nil and t.aileronLeft or -t.roll end
    if name=="flapRight" then return t.flapRight~=nil and t.flapRight or t.roll end
    if name=="flapLeft" then return t.flapLeft~=nil and -t.flapLeft or t.roll end
    return t[name] or 0
end
function A.approach(current,target,rate,dt)
    local step=math.max(0,dt)*rate
    return current+M.clamp(target-current,-step,step)
end
function A.nativePose(q,translation,invertX)
    -- Native B42 rotationXYZ(rx,-ry,-rz); offset X is reflected too.
    local right=M.rotate(q,M.v(1,0,0));local up=M.rotate(q,M.v(0,1,0));local forward=M.rotate(q,M.v(0,0,1))
    local y=math.asin(M.clamp(forward.x,-1,1));local x,z
    if math.abs(math.cos(y))>1e-6 then
        x=math.atan2(-forward.y,forward.z);z=math.atan2(-up.x,right.x)
    else x=math.atan2(up.z,up.y);z=0 end
    local sign=invertX and 1 or -1
    return M.v(sign*translation.x,translation.y,translation.z),M.v(math.deg(x),sign*math.deg(y),sign*math.deg(z))
end
-- Compatibility alias; all instrument math belongs to Avionics.
A.attitudeAngles=VSC.Avionics.attitude
function A.attitudePose(angles,descriptor,invertX)
    local q,t=M.q(),M.v()
    for i=#descriptor.steps,1,-1 do
        local step=descriptor.steps[i]
        local angle=(angles[step.input] or 0)*step.factor+math.rad(step.offset or 0)
        local rotation=M.axisAngle(step.axis,angle);local pivot=step.pivot
        t=M.add(M.rotate(rotation,t),M.sub(pivot,M.rotate(rotation,pivot)))
        q=M.multiply(rotation,q)
    end
    return A.nativePose(q,t,invertX)
end
-- Compose fold/scissor/tire-twist hierarchy outside existing steering and rolling poses.
function A.retract(q,t,descriptor,position)
    if not descriptor then return q,t end
    local p=M.clamp(position or 1,0,1);local travel=M.clamp((p-.18)/.64,0,1)
    for i=#descriptor.steps,1,-1 do
        local step=descriptor.steps[i];local angle=step.factor*travel+step.offset
        if descriptor.door=="nose" then angle=-91*(1-M.clamp(p/.18,0,1))
        elseif descriptor.door=="main" then angle=95*M.clamp(p/.18,0,1) end
        if step.minimum then angle=math.max(step.minimum,angle) end
        if step.maximum then angle=math.min(step.maximum,angle) end
        local r=M.axisAngle(step.axis,math.rad(angle));local pivot=step.pivot
        t=M.add(M.rotate(r,t),M.sub(pivot,M.rotate(r,pivot)));q=M.multiply(r,q)
    end
    return q,t
end
-- Optional pack-owned suspension geometry, applied between wheel spin/steering and folding.
function A.compress(q,t,descriptor,value)
    if not descriptor then return q,t end
    value=M.clamp(value or 0,0,1)
    for i=#descriptor.steps,1,-1 do
        local s=descriptor.steps[i];local amount=value*s.factor+(s.offset or 0)
        if s.kind=="translate" then t=M.add(t,M.scale(s.axis,amount)) else
            local r=M.axisAngle(s.axis,amount)
            t=M.add(M.rotate(r,t),M.sub(s.pivot,M.rotate(r,s.pivot)));q=M.multiply(r,q)
        end
    end
    return q,t
end
function A.pose(axis,pivot,degrees,invertX,retraction,position,compression,value)
    local q=M.axisAngle(axis,math.rad(degrees));local t=M.sub(pivot,M.rotate(q,pivot))
    q,t=A.compress(q,t,compression,value)
    q,t=A.retract(q,t,retraction,position)
    return A.nativePose(q,t,invertX)
end
function A.wheelPose(axis,pivot,degrees,centre,spin,spinAxis,invertX,retraction,position,compression,value)
    local steer=M.axisAngle(axis,math.rad(degrees));local roll=M.axisAngle(spinAxis or M.v(1,0,0),math.rad(spin))
    local translation=M.add(M.sub(pivot,M.rotate(steer,pivot)),M.rotate(steer,M.sub(centre,M.rotate(roll,centre))))
    local q,t=A.compress(M.multiply(steer,roll),translation,compression,value)
    q,t=A.retract(q,t,retraction,position)
    return A.nativePose(q,t,invertX)
end
function A.canopySeat(offset,angle,limit,profile)
    if not profile or not profile.closedLift then return offset end
    local t=limit>0 and M.clamp(math.abs(angle)/limit,0,1) or 0
    local lift=profile.closedLift*(1-t*t*(3-2*t))
    return M.add(offset,M.v(0,lift,0))
end
return A
