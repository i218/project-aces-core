require "VSC/Math"
require "VSC/LeadingEdgeFlaps"
VSC.StallWarning={}
function VSC.StallWarning.step(state,body,d,dt,bench)
    local s=state or {active=false,time=0};local p=d and d.flight.stallWarning
    if not p or not body or bench or body.grounded or not VSC.Math.finite(dt) or dt<=0 or dt>d.physics.maxFrameSeconds then return {active=false,time=0} end
    local M=VSC.Math;local v=M.rotate(M.conjugate(body.orientation),body.velocity)
    if M.length(v)<p.minimumSpeed then return {active=false,time=0} end
    local signed=math.atan2(-v.y,v.z);local alpha=math.abs(signed);s.alpha=alpha
    local lef=VSC.LeadingEdgeFlaps.effects(body.lef,d,signed,math.atan2(v.x,math.sqrt(v.y*v.y+v.z*v.z)))
    local stallAngle=lef and lef.stallAngle or d.flight.stallAngle;s.stallAngle=stallAngle
    if alpha<=stallAngle*p.exitRatio then s.active=false;s.time=0
    elseif alpha>=stallAngle*p.enterRatio then
        s.time=s.time+dt;if s.time>=p.delaySeconds then s.active=true end
    elseif not s.active then s.time=0 end
    return s
end
return VSC.StallWarning
