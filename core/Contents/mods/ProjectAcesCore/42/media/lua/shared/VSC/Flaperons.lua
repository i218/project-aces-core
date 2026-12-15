require "VSC/Math"
require "VSC/LeadingEdgeFlaps"
VSC.Flaperons={}
local F,M=VSC.Flaperons,VSC.Math
local function ramp(x,a,b)
    local t=M.clamp((x-a)/(b-a),0,1);return t*t*(3-2*t)
end
local function approach(a,b,step) return a+M.clamp(b-a,-step,step) end
function F.releaseRoll(state)
    if not state then return end
    local mean=(state.leftRad+state.rightRad)*.5
    state.leftRad=mean;state.rightRad=mean
    if state.aileronLeftRad and state.aileronRightRad then
        mean=(state.aileronLeftRad+state.aileronRightRad)*.5
        state.aileronLeftRad=mean;state.aileronRightRad=mean
    end
end
function F.commands(input,d)
    if input.autoRates then return M.clamp(-input.autoRates.x/d.controls.pitchRate,-1,1),M.clamp(-input.autoRates.z/d.controls.rollRate,-1,1) end
    return input.pitch or 0,input.roll or 0
end
-- Positive surface angle means trailing edge DOWN on either wing. State belongs to one pilot/aircraft.
function F.step(state,body,input,d,dt,bench)
    local p=d.flight.flaperons
    if not p or bench then return nil end
    local s=state or {leftRad=0,rightRad=0,landing=false,inhibit=false}
    if not M.finite(dt) or dt<=0 or dt>d.physics.maxFrameSeconds then return s end
    local throttle=input.throttle or 0
    local selected=body.gearSelectedDown
    if selected==nil then selected=body.gearDown==true end
    local deployed=selected and (body.gearPosition or (body.gearDown and 1 or 0))>=.999
    -- Releasing the brake rearms a request, but not a previously latched landing configuration.
    if not input.brake then s.inhibit=false end
    if s.landing and (not selected or throttle>=p.goAroundThrottle or throttle>=(s.armThrottle or 0)+p.goAroundDelta) then
        s.landing=false;s.inhibit=input.brake==true
    end
    if not s.landing and not s.inhibit and not body.grounded and deployed and input.brake==true and throttle<p.goAroundThrottle then
        s.landing=true;s.armThrottle=throttle
    end
    local v=M.rotate(M.conjugate(body.orientation),body.velocity);local speed=M.length(v)
    local alpha=speed>p.minimumSpeed and math.atan2(-v.y,v.z) or 0
    local lef=VSC.LeadingEdgeFlaps.effects(body.lef,d,alpha,math.atan2(v.x,math.sqrt(v.y*v.y+v.z*v.z)))
    local stallAngle=lef and lef.stallAngle or d.flight.stallAngle
    local forward=v.z>p.minimumSpeed
    local pitch,roll=F.commands(input,d)
    local reference=(d.flight.takeoffSpeedKmh and d.flight.takeoffSpeedKmh/3.6) or d.controls.referenceSpeed
    local speedFade=1-ramp(speed/reference,p.speedFadeStart,p.speedFadeEnd)
    local attached=1-ramp(math.abs(alpha)/stallAngle,p.stallFadeStart,p.stallFadeEnd)
    local common=0;local mode="CLEAN"
    if deployed and throttle>=p.takeoffThrottle and throttle>=0 and not input.reverse
        and (body.grounded or forward) and speed<reference*p.takeoffEndRatio then
        common=p.takeoffRad;mode="TAKEOFF"
    end
    if not body.grounded and forward then
        local up=M.rotate(body.orientation,M.v(0,1,0))
        local bankDemand=up.y>.25 and M.clamp(1/math.max(up.y,.4)-1,0,1) or 0
        local turn=p.turnRad*math.max(0,pitch)*bankDemand
        local aoa=p.aoaRad*ramp(alpha/stallAngle,p.aoaStartRatio,p.aoaFullRatio)
        local assist=math.max(turn,aoa)
        if assist>common then common=assist;mode=turn>aoa and "TURN" or "AOA" end
    end
    if s.landing then common=p.landingRad;mode="LANDING" end
    -- High-speed and separated/backward airflow do not retain takeoff/landing camber.
    if not body.grounded and not forward then common=0 end
    common=common*speedFade*attached
    if not body.grounded and speed>p.minimumSpeed and math.abs(alpha)>=stallAngle*p.stallFadeStart then mode="STALL" end
    local differential=M.clamp(roll,-1,1)*p.rollRad
    local right=M.clamp(common+differential,-p.maxUpRad,p.maxDownRad)
    local left=M.clamp(common-differential,-p.maxUpRad,p.maxDownRad)
    s.rightRad=approach(s.rightRad,right,p.rateRadS*dt);s.leftRad=approach(s.leftRad,left,p.rateRadS*dt)
    if p.ailerons then
        local a=p.ailerons
        local differential=M.clamp(roll,-1,1)*a.rollRad
        local camber=common*a.commonRatio
        s.aileronRightRad=approach(s.aileronRightRad or 0,M.clamp(camber+differential,-a.maxUpRad,a.maxDownRad),a.rateRadS*dt)
        s.aileronLeftRad=approach(s.aileronLeftRad or 0,M.clamp(camber-differential,-a.maxUpRad,a.maxDownRad),a.rateRadS*dt)
    end
    s.mode=mode;s.targetCommonRad=common
    return s
end
-- Actual finite deflections drive BOTH physics and animation; never a deployment target.
function F.effects(state,d)
    local p=d.flight.flaperons
    if not p or not state or not M.finite(state.leftRad) or not M.finite(state.rightRad) then return nil end
    local left=M.clamp(state.leftRad,-p.maxUpRad,p.maxDownRad)
    local right=M.clamp(state.rightRad,-p.maxUpRad,p.maxDownRad)
    local mean=(left+right)*.5
    local camber=math.sin(mean)
    local drag=(math.sin(left)^2+math.sin(right)^2)*.5
    local roll=M.clamp((right-left)/(2*p.rollRad),-1,1)
    local al,ar
    if p.ailerons then
        local a=p.ailerons;local share=a.areaShare
        al=M.clamp(state.aileronLeftRad or 0,-a.maxUpRad,a.maxDownRad)
        ar=M.clamp(state.aileronRightRad or 0,-a.maxUpRad,a.maxDownRad)
        camber=(1-share)*camber+share*math.sin((al+ar)*.5)
        drag=(1-share)*drag+share*(math.sin(al)^2+math.sin(ar)^2)*.5
        roll=(1-share)*roll+share*M.clamp((ar-al)/(2*a.rollRad),-1,1)
    end
    return {leftRad=left,rightRad=right,meanRad=mean,aileronLeftRad=al,aileronRightRad=ar,
        lift=p.liftGain*camber,maxLift=p.maxLiftGain*math.max(0,camber),drag=p.dragGain*drag,roll=roll}
end
return F
