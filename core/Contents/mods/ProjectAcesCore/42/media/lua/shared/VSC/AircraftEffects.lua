require "VSC/Math"
VSC.AircraftEffects={}
local E,M=VSC.AircraftEffects,VSC.Math
local function smooth(x,a,b) local t=M.clamp((x-a)/(b-a),0,1);return t*t*(3-2*t) end
function E.step(state,reading,p,dt,targets)
    local s=state or {exhaust=0,vortex=0,phase=0}
    if not p or not M.finite(dt) or dt<=0 then return s end
    reading=reading or {}
    dt=math.min(dt,.1)
    local throttle=targets and targets.throttle or reading.controls and reading.controls.throttle or 0
    local exhaust=reading.engineRunning and (p.idleExhaust+(1-p.idleExhaust)*M.clamp(throttle,0,1)) or 0
    local boost=targets and targets.afterburner or reading.controls and reading.controls.afterburner or 0
    local afterburner=reading.engineRunning and throttle>=1 and M.clamp(boost,0,1) or 0
    local alpha=reading.alphaRad or 0;local humidity=reading.humidity
    local moisture=M.finite(humidity) and smooth(humidity,p.humidityStart,p.humidityFull) or 0
    local angle=smooth(alpha,p.alphaStart,p.alphaFull)
    local load=M.finite(reading.normalG) and smooth(reading.normalG,p.loadStart,p.loadFull) or 0
    local forward=math.abs(alpha)<math.pi*.5 and math.abs(reading.sideslipRad or 0)<p.maximumSlip
    local vortex=reading.grounded==false and forward and moisture*math.max(angle,load)*smooth(reading.speedMps or reading.groundSpeedMps or 0,p.speedStart,p.speedFull) or 0
    local function advance(a,target) return a+M.clamp(target-a,-p.fadeRate*dt,p.fadeRate*dt) end
    s.coreFire=advance(s.coreFire or 0,reading.engineRunning and 1 or 0)
    s.afterburner=advance(s.afterburner or 0,afterburner)
    s.exhaust=advance(s.exhaust,exhaust);s.vortex=advance(s.vortex,vortex)
    s.phase=(s.phase+dt*p.pulseRate)%(math.pi*2)
    return s
end
function E.visible(state,descriptor)
    if descriptor.dryOnly and state and (state.afterburner or 0)>=.01 then return false end
    local amount=state and state[descriptor.kind] or 0
    if amount<descriptor.minimum or amount>=descriptor.maximum then return false end
    if descriptor.frame~=nil then
        local count=descriptor.frameCount
        return math.floor(((state and state.phase or 0)%(math.pi*2))/(math.pi*2)*count)==descriptor.frame
    end
    return true
end
return E
