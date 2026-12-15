require "VSC/Math"
VSC.PilotControls={neutralSeconds=0.35,stoppedSpeed=0.1,throttleRate=0.3,reverseRate=3,parkingThrottleWindow=.005}
local C,M=VSC.PilotControls,VSC.Math
-- Real time matters here: a renderer with fixed simulation ticks can report a
-- normal physics interval immediately after a much longer stall.
function C.inputRecovery(state,now,maxFrame,interrupted)
    local previous=state.inputSampleAt
    state.inputSampleAt=now
    local gap=previous and (now<previous or now-previous>=math.min(maxFrame*1000,75))
    if interrupted or gap then
        state.inputResumeAt=now+50
        state.brakeHeld=true
        return true,true
    end
    if state.inputResumeAt and now<state.inputResumeAt then return true,false end
    state.inputResumeAt=nil
    return false,false
end
function C.reset(state)
    state.afterburner=0;state.afterburnerPause=0
    state.neutralPause=0;state.neutralDirection=nil;state.neutralLatched=false
    state.inputSampleAt=nil;state.inputResumeAt=nil
    -- A held key after focus/authority recovery must not act as a new toggle.
    state.brakeHeld=true
end
function C.update(state,input,body,definition,dt,bench)
    local full=not bench and body.fullContact==true
    local brakeEdge=input.brake and not state.brakeHeld
    if brakeEdge then
        if state.parkingBrake then state.parkingBrake=false
        elseif full and math.abs(state.throttle)<=C.parkingThrottleWindow and M.length(body.velocity)<=C.stoppedSpeed then
            state.parkingBrake=true;state.throttle=0
        end
    end
    state.brakeHeld=input.brake
    local minimum=not bench and body.grounded==true and definition.ground and -1 or 0
    state.throttle=M.clamp(state.throttle,minimum,1)
    local afterburner=definition.flight and definition.flight.afterburner
    state.afterburner=afterburner and M.clamp(state.afterburner or 0,0,1) or 0
    local boostHandled=false
    if afterburner and not state.parkingBrake and not input.zero and not state.neutralLatched then
        if input.throttleDelta>0 and state.throttle==1 then
            state.afterburnerPause=(state.afterburnerPause or 0)+dt
            if state.afterburner>0 or state.afterburnerPause>afterburner.detentSeconds then
                local step=state.afterburner>0 and dt or math.min(dt,state.afterburnerPause-afterburner.detentSeconds)
                state.afterburner=M.clamp(state.afterburner+step*afterburner.controlRate*input.throttleDelta,0,1)
            end
            boostHandled=true
        elseif input.throttleDelta<0 and state.afterburner>0 then
            state.afterburner=math.max(0,state.afterburner+dt*afterburner.controlRate*input.throttleDelta)
            state.afterburnerPause=0;boostHandled=true
        else state.afterburnerPause=0 end
    end
    if input.zero then
        state.throttle=0;state.neutralPause=0;state.neutralLatched=true
    end
    if state.neutralLatched then
        if not input.throttleHeld then state.neutralLatched=false;state.neutralDirection=nil end
    elseif M.finite(input.throttleTarget) then
        local target=M.clamp(input.throttleTarget,0,1)
        local rate=state.throttle<0 and C.reverseRate or C.throttleRate
        state.throttle=state.throttle+M.clamp(target-state.throttle,-dt*rate,dt*rate)
        state.neutralPause=0;state.neutralDirection=nil
    elseif input.throttleDelta~=0 and not boostHandled then
        local direction=input.throttleDelta>0 and 1 or -1
        if state.throttle==0 then
            if state.neutralDirection~=direction then
                state.neutralDirection=direction;state.neutralPause=C.neutralSeconds
            else
                state.neutralPause=math.max(0,(state.neutralPause or 0)-dt)
                if state.neutralPause==0 then state.throttle=M.clamp(input.throttleDelta*dt*(direction<0 and C.reverseRate or C.throttleRate),minimum,1) end
            end
        else
            local rate=state.throttle<0 and C.reverseRate or C.throttleRate
            local nextValue=state.throttle+input.throttleDelta*dt*rate
            if nextValue*state.throttle<=0 then
                state.throttle=0;state.neutralDirection=direction;state.neutralPause=C.neutralSeconds
            else state.throttle=M.clamp(nextValue,minimum,1) end
        end
    else
        state.neutralDirection=nil;state.neutralPause=0
    end
    if state.parkingBrake then state.throttle=0 end
    if state.throttle<1 or state.parkingBrake or input.zero then state.afterburner=0;state.afterburnerPause=0 end
    input.afterburner=state.afterburner
    input.throttle=state.throttle;input.parking=state.parkingBrake==true
    -- Legacy reverse key never competes with a parking/neutral command.
    if input.zero or state.parkingBrake then input.reverse=false end
end
