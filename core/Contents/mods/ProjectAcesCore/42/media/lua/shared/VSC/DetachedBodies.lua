require "VSC/Math"
-- Pack-neutral, authority-owned motion for released stores and escape seats.
-- Native vehicles hold the real items/occupants; this solver owns their trajectory.
VSC.DetachedBodies={profiles={},personalItems={}}
local B,M=VSC.DetachedBodies,VSC.Math
function B.register(p)
    assert(type(p.script)=='string' and p.clearance>0 and p.mass>0 and p.drag>=0,'invalid detached-body profile')
    B.profiles[p.script]=p
    if p.personalItem then B.personalItems[p.personalItem]=p end
end
function B.profile(v) return v and B.profiles[v:getScriptName()] end
function B.valid(s)
    return type(s)=='table' and s.schema==1 and type(s.token)=='string' and #s.token<120
        and M.validVector(s.position) and math.abs(s.position.x)<10000000 and math.abs(s.position.z)<10000000
        and s.position.y>=-1000 and s.position.y<=1000000 and M.validVector(s.velocity) and M.length(s.velocity)<=5000
        and type(s.orientation)=='table' and M.finite(s.orientation.w) and M.finite(s.orientation.x)
        and M.finite(s.orientation.y) and M.finite(s.orientation.z)
        and s.orientation.w^2+s.orientation.x^2+s.orientation.y^2+s.orientation.z^2>.0001
        and s.orientation.w^2+s.orientation.x^2+s.orientation.y^2+s.orientation.z^2<4 and M.finite(s.age) and s.age>=0
        and (s.phase=='attached' or s.phase=='fall' or s.phase=='launch' or s.phase=='chute' or s.phase=='landed' or s.phase=='floating')
end
function B.copy(s)
    local r={};for k,v in pairs(s) do
        if type(v)=='table' then local n={};for a,b in pairs(v) do n[a]=b end;r[k]=n else r[k]=v end
    end;return r
end
function B.start(profile,token,position,velocity,orientation,up)
    local s={schema=1,token=token,position=M.v(position.x,position.y,position.z),velocity=M.v(velocity.x,velocity.y,velocity.z),
        orientation=M.normalize(orientation),launchUp=M.unit(up or M.v(0,1,0)),age=0,seq=0,phase=profile.rocket and 'launch' or 'fall'}
    assert(B.valid(s),'invalid release state');return s
end
function B.step(state,p,dt,surface,control)
    if not B.valid(state) or not M.finite(dt) or dt<=0 or dt>.25 then return state end
    local s=B.copy(state)
    if s.phase=='attached' or s.phase=='landed' or s.phase=='floating' then return s end
    local left=dt
    while left>1e-8 do
        local step=math.min(.01,left);left=left-step
        local old=M.v(s.position.x,s.position.y,s.position.z)
        local hit,loaded=nil,true
        if surface then hit,loaded=surface(old,old,p) end
        -- Loading waits preserve position, elapsed flight time and momentum.
        if loaded==false then s.waiting=true;return s end
        s.waiting=false;s.age=s.age+step
        if s.phase=='launch' and s.age>(p.rocketSeconds or .3) then s.phase='fall' end
        local deploymentHeight=p.chuteHeight or (p.kind=='seat' and 1000 or math.huge)
        -- Automatic seats free-fall above the deployment envelope; manual chutes retain pilot control.
        local belowEnvelope=old.y-(hit and hit.height or 0)<=deploymentHeight
        if p.parachute and belowEnvelope and s.age>=(p.chuteDelay or 1.2) and s.velocity.y<=0 and
            (not hit or old.y-hit.height>p.clearance+2) then s.phase='chute' end
        local speed=M.length(s.velocity)
        local coefficient=s.phase=='chute' and 9.81/((p.chuteSpeed or 5)^2) or p.drag/(s.mass or p.mass)
        local drag=M.limit(M.scale(s.velocity,-coefficient*speed),s.phase=='chute' and 100 or 60)
        local force=M.add(drag,M.v(0,-9.81,0))
        if s.phase=='chute' and p.passenger and type(control)=='table' then
            -- A little canopy drift, not powered flight; retain vertical drag and gravity.
            local turn=M.clamp(M.number(control.turn) or 0,-1,1)
            s.orientation=M.normalize(M.multiply(M.axisAngle(M.v(0,1,0),turn*.45*step),s.orientation))
            local f=M.rotate(s.orientation,M.v(0,0,1))
            local drive=M.clamp(M.number(control.drive) or 0,-1,1)*2.5
            local steering=M.limit(M.v(f.x*drive-s.velocity.x,0,f.z*drive-s.velocity.z),1.5)
            force=M.add(force,steering)
        end
        if s.phase=='launch' then force=M.add(force,M.scale(s.launchUp,p.rocket or 0)) end
        local velocity=M.add(s.velocity,M.scale(force,step))
        local position=M.add(old,M.scale(M.add(s.velocity,velocity),step*.5))
        local collision,known=nil,true
        if surface then collision,known=surface(old,position,p) end
        if known==false then
            -- A horizontal streaming edge must not suspend a parachute in mid-air.
            -- Stay in the known column, retain horizontal momentum, and continue
            -- sweeping the descent against its real floors. Never fall into unknown ground.
            position=M.v(old.x,position.y,old.z)
            collision,known=surface(old,position,p)
            s.waiting=true
            if known==false then s.age=s.age-step;return s end
        end
        if collision and collision.wall and p.settleOnSurface then
            position=M.v(old.x,position.y,old.z);velocity=M.v(0,velocity.y,0)
            collision=surface(old,position,p)
        end
        if collision and (collision.wall or position.y<=collision.height+p.clearance and old.y>=collision.height-.1) then
            s.impactSpeed=M.length(velocity);s.impactSeq=(s.impactSeq or 0)+1
            s.position=collision.wall and old or M.v(position.x,collision.height+p.clearance,position.z);s.velocity=M.v()
            s.phase=collision.water and p.buoyant and 'floating' or 'landed'
            local f=M.rotate(s.orientation,M.v(0,0,1));s.orientation=M.axisAngle(M.v(0,1,0),math.atan2(f.x,f.z))
            return s
        end
        s.position=position;s.velocity=velocity
        if s.phase=='chute' then
            local f=M.rotate(s.orientation,M.v(0,0,1));local target=M.axisAngle(M.v(0,1,0),math.atan2(f.x,f.z))
            local q=s.orientation;local sign=q.w*target.w+q.x*target.x+q.y*target.y+q.z*target.z<0 and -1 or 1
            local t=math.min(1,step*2);s.orientation=M.normalize(M.q(q.w*(1-t)+target.w*t*sign,q.x*(1-t)+target.x*t*sign,q.y*(1-t)+target.y*t*sign,q.z*(1-t)+target.z*t*sign))
        elseif p.spin then s.orientation=M.integrate(s.orientation,p.spin,step) end
    end
    return s
end
return B
