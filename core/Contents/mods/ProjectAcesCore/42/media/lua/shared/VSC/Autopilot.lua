require "VSC/Math"
local M=VSC.Math
VSC.Autopilot={}
local A=VSC.Autopilot
function A.heading(q)
    local forward=M.rotate(q,M.v(0,0,1))
    if forward.x*forward.x+forward.z*forward.z<0.0001 then
        local right=M.rotate(q,M.v(1,0,0));return math.atan2(-right.z,right.x)
    end
    return math.atan2(forward.x,forward.z)
end
function A.start(body,throttle)
    return {heading=A.heading(body.orientation),altitude=body.position.y,
        speed=M.length(body.velocity),throttle=M.clamp(throttle,0,1)}
end
function A.update(target,body,definition)
    -- Bounded, provisional heading/height/speed hold; never teleport in flight.
    local c=definition.controls
    local pitch=M.clamp((target.altitude-body.position.y)*0.025-body.velocity.y*0.08,-0.22,0.22)
    local q=M.multiply(M.axisAngle(M.v(0,1,0),target.heading),M.axisAngle(M.v(1,0,0),-pitch))
    local error=M.rotationVector(M.multiply(M.conjugate(body.orientation),q))
    local rates=M.scale(error,1.6)
    rates=M.v(M.clamp(rates.x,-c.pitchRate,c.pitchRate),M.clamp(rates.y,-c.yawRate,c.yawRate),M.clamp(rates.z,-c.rollRate,c.rollRate))
    local throttle=M.clamp(target.throttle+(target.speed-M.length(body.velocity))*0.035,0,1)
    return rates,throttle
end
