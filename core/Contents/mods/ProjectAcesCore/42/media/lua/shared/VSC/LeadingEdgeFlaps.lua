require "VSC/Math"
VSC.LeadingEdgeFlaps={}
local L,M=VSC.LeadingEdgeFlaps,VSC.Math
local function smooth(x,a,b) local t=M.clamp((x-a)/(b-a),0,1);return t*t*(3-2*t) end
function L.step(state,body,input,d,dt,bench)
    local p=d.flight.lef
    if not p or bench then return nil end
    local v=M.rotate(M.conjugate(body.orientation),body.velocity);local speed=M.length(v)
    local alpha=speed>p.minimumSpeed and math.atan2(-v.y,v.z) or 0
    local s=state or {positionRad=0,alphaLag=alpha,servoRad=0,targetRad=0,mode="GROUND"}
    if not M.finite(dt) or dt<=0 or dt>d.physics.maxFrameSeconds then return s end
    s.alphaLag=s.alphaLag+(alpha-s.alphaLag)*(1-math.exp(-p.alphaFilterRate*dt))
    local filtered=p.alphaLeadGain*alpha-(p.alphaLeadGain-1)*s.alphaLag
    local airspeed=speed*(d.flight.airSpeedScale or 1)
    s.pressureRatio=.5*d.flight.density*airspeed*airspeed/p.referencePressurePa
    local target=M.clamp(p.alphaGain*filtered-p.pressureGain*s.pressureRatio+p.offsetRad,0,p.maxRad)
    local selected=body.gearSelectedDown
    if selected==nil then selected=body.gearDown==true end
    local contact=body.wheelContact
    local mainWow=contact and (contact.count or 0)-(contact.steering and 1 or 0)>=p.mainWheelCount or not contact and body.grounded==true
    s.mode="AUTO"
    if mainWow then target=p.groundRad;s.mode="GROUND"
    elseif selected then target=p.gearRad;s.mode="GEAR"
    elseif speed<=p.minimumSpeed or v.z<=0 then target=0;s.mode="NO FORWARD FLOW" end
    s.targetRad=target
    s.servoRad=s.servoRad+(target-s.servoRad)*(1-math.exp(-dt/p.servoSeconds))
    s.positionRad=s.positionRad+M.clamp(s.servoRad-s.positionRad,-p.rateRadS*dt,p.rateRadS*dt)
    s.positionRad=M.clamp(s.positionRad,0,p.maxRad)
    return s
end
-- Provisional aircraft-owned increments; actual angles, not commands, determine benefit.
function L.effects(state,d,alpha,beta)
    local p=d.flight.lef
    if not p or not state or not M.finite(state.positionRad) then return nil end
    local fraction=M.clamp(state.positionRad/p.maxRad,0,1)
    local flow=alpha>=0 and (1-smooth(alpha,p.flowFadeStart,p.flowFadeEnd))*(1-smooth(math.abs(beta or 0),p.slipFadeStart,p.slipFadeEnd)) or 0
    return {fraction=fraction,positionRad=fraction*p.maxRad,stallAngle=d.flight.stallAngle+p.stallGainRad*fraction*flow,
        slopeFactor=1+p.slopeGain*fraction*flow,maxLift=p.maxLiftGain*fraction*flow,
        drag=p.dragGain*fraction*fraction,pitchCoefficient=p.pitchCoefficient*fraction*flow}
end
return L
