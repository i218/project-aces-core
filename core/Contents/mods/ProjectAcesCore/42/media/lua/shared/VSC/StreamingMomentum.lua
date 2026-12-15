require "VSC/Math"
VSC.StreamingMomentum={}
local S,M=VSC.StreamingMomentum,VSC.Math
local function poseNear(a,b,limit)
    local q,p=a.orientation,b.orientation
    local dot=q.w*p.w+q.x*p.x+q.y*p.y+q.z*p.z
    return M.length(M.sub(a.position,b.position))<=limit and math.abs(dot)>=.99999
end
local function copy(body)
    local q=body.orientation
    return {position=M.v(body.position.x,body.position.y,body.position.z),
        orientation=M.q(q.w,q.x,q.y,q.z),velocity=M.v(body.velocity.x,body.velocity.y,body.velocity.z),grounded=body.grounded}
end
-- A state belongs to one continuously authorized pilot session. Caller resets on disarm.
-- Returns a delta velocity once, before any effect is queued; never retry uncertain effects.
function S.step(state,vehicle,driver,body,active,now,bridge,missing)
    local s=state or {}
    if bridge then return {},nil end
    if s.vehicle~=vehicle or s.driver~=driver then s={vehicle=vehicle,driver=driver} end
    if not M.finite(now) or not body or not M.validVector(body.position) or not M.validVector(body.velocity)
        or not body.orientation or not M.finite(body.orientation.w) or not M.finite(body.orientation.x)
        or not M.finite(body.orientation.y) or not M.finite(body.orientation.z) then return {},nil end
    if not active then
        if not s.waiting then
            s.waiting=true
            local last=s.last
            if last and now>=last.at and now-last.at<=500 and (last.airborne or missing==true) and M.length(last.body.velocity)>1
                and M.length(M.sub(last.body.position,body.position))<=M.length(last.body.velocity)*((now-last.at)/1000+.05)+.25 then
                s.held=copy(body);s.held.velocity=last.body.velocity;s.held.grounded=last.body.grounded
            end
            s.last=nil
        elseif s.held and not poseNear(s.held,body,.05) then s.held=nil end
        s.frozenAt=now
        return s,nil
    end
    local held=s.held
    s.held=nil;s.waiting=false -- consume before returning a command, including on rejection
    local delta
    local elapsed=s.frozenAt and math.max(0,(now-s.frozenAt)/1000) or 0
    local residual=math.sqrt(body.velocity.x^2+body.velocity.z^2)<=.5 and math.abs(body.velocity.y)<=5
    local limit=.05+math.abs(body.velocity.y)*math.min(elapsed,.5)
    local horizontal=held and math.sqrt((body.position.x-held.position.x)^2+(body.position.z-held.position.z)^2)<=.05
    local stable=held and poseNear(held,body,.05) and M.length(body.velocity)<=.5
    if held and horizontal and (not body.grounded or held.grounded==true) and (stable or elapsed<=.5 and residual and poseNear(held,body,limit)) then
        delta=M.sub(held.velocity,body.velocity)
        if M.length(delta)>400 then delta=nil end -- Below the native single-queue 450 m/s clamp.
    end
    s.last={body=copy(body),at=now,airborne=body.grounded==false}
    return s,delta
end
return S
