require "VSC/Motion"
VSC.CockpitControls={}
local C,M=VSC.CockpitControls,VSC.Math
function C.values(targets,reading)
    local t=reading and reading.controls or targets or VSC.Motion.neutral()
    return {pitch=t.pitch or 0,roll=t.roll or 0,yaw=t.yaw or 0,throttle=M.clamp(t.throttle or 0,0,1),
        afterburner=reading and reading.afterburner or t.afterburner or 0,
        engineRunning=reading and reading.engineRunning==true or false,cutoffRelease=0,
        brake=t.brake or t.airbrake or 0,toeBrakeLeft=t.toeBrakeLeft or 0,toeBrakeRight=t.toeBrakeRight or 0,
        parking=t.parking or 0,landing=t.landing or 0,
        gear=(not reading or reading.gearSelectedDown~=false) and 1 or 0,
        lights=reading and reading.headlightsOn and 1 or 0,navigation=reading and reading.navigationSelected and 1 or 0,
        power=reading and reading.keysInIgnition and 1 or 0,airbrake=t.airbrake or 0}
end
-- A spring-loaded release is briefly pulled on an engine start/stop transition.
-- Initial observation and returning to first person do not invent a transition.
function C.animate(state,values,dt)
    state=state or {running=values.engineRunning,timer=0}
    if state.running~=values.engineRunning then state.running=values.engineRunning;state.timer=.3 end
    values.cutoffRelease=state.timer>0 and 1 or 0
    state.timer=math.max(0,state.timer-math.max(0,dt or 0))
    return values,state
end
function C.pose(values,descriptor,invertX)
    local q,t=M.q(),M.v()
    for i=#descriptor.steps,1,-1 do
        local s=descriptor.steps[i];local demand=values[s.input] or 0
        if s.additionalInput then demand=math.max(demand,values[s.additionalInput] or 0) end
        local value=demand*s.factor+(s.offset or 0)
        if s.kind=="translate" then t=M.add(t,M.scale(s.axis,value)) else
            local r=M.axisAngle(s.axis,value)
            t=M.add(M.rotate(r,t),M.sub(s.pivot,M.rotate(r,s.pivot)));q=M.multiply(r,q)
        end
    end
    return VSC.Motion.nativePose(q,t,invertX)
end
return C
