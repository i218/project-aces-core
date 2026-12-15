require "VSC/SimulationStep"
require "VSC/Math"
require "VSC/EngineShield"
require "VSC/RateObserver"
require "VSC/Simulation/Ground"
local M=VSC.Math
VSC.Physics={}
local P=VSC.Physics
local function vector(a) return M.v(assert(M.number(a:x())),assert(M.number(a:y())),assert(M.number(a:z()))) end
-- A terrain-datum translation is not a new body or attitude. Carry the prior
-- position into the same datum without discarding the angular-rate observer.
function P.rebasePrevious(previous,delta)
    if previous and M.finite(delta) and delta~=0 then
        previous.position=M.add(previous.position,M.v(0,delta,0))
    end
    return previous
end
P.samples=setmetatable({},{__mode="k"})
function P.invalidate(vehicle)P.samples[vehicle]=nil end
function P.sample(vehicle,definition,shared)
    local step=shared and VSC.SimulationStep and VSC.SimulationStep.serial or 0
    local raw=step>0 and P.samples[vehicle]
    if raw and raw.step==step and raw.definition==definition then return raw end
    assert(Vector3f and Vector3f.new,"Vector3f Lua exposure unavailable")
    local temp=Vector3f.new()
    local forward=M.unit(vector(vehicle:getForwardVector(temp)))
    local up=M.unit(vector(vehicle:getUpVector(temp)))
    local right=M.unit(M.cross(up,forward));up=M.unit(M.cross(forward,right))
    assert(M.length(right)>0.9 and M.length(forward)>0.9,"invalid vehicle basis")
    raw={step=step,definition=definition,forward=forward,up=up,
        orientation=M.fromBasis(right,up,forward),velocity=vector(vehicle:getLinearVelocity(temp)),
        location=vector(vehicle:getWorldPos(0,0,0,temp))}
    if step>0 then P.samples[vehicle]=raw end
    return raw
end
function P.read(vehicle,previous,dt,definition,shared)
    local raw=P.sample(vehicle,definition,shared)
    -- Each reader owns mutable state and derivatives, never the cached objects.
    local up=raw.up;local o=raw.orientation;local q=M.q(o.w,o.x,o.y,o.z)
    local v=raw.velocity;local velocity=M.v(v.x,v.y,v.z)
    local location=raw.location
    local position=M.v(location.x,location.z*definition.physics.heightScale,location.y)
    local mass=assert(M.number(vehicle:getMass()));assert(mass>0,"invalid vehicle mass")
    local grounded,full,wheelContact=VSC.Ground.contact(vehicle,definition,up,velocity,raw)
    local rates,observation=VSC.RateObserver.step(previous and previous.rateObservation,q,dt,vehicle)
    local relief=VSCAircraftReliefOffset and VSCAircraftReliefOffset(vehicle,position.x,position.z)~=nil
    return {position=position,orientation=q,velocity=velocity,
        rates=rates,rateObservation=observation,
        mass=mass,engineFactor=VSC.EngineShield.factor(vehicle,definition),grounded=grounded,fullContact=full,wheelContact=wheelContact,gearDown=not VSC.RetractableGear or VSC.RetractableGear.locked(vehicle,definition),
        gearSelectedDown=not VSC.RetractableGear or VSC.RetractableGear.down(vehicle,definition),
        gearPosition=VSC.RetractableGear and VSC.RetractableGear.position(vehicle,definition) or 1,
        -- Frame-averaged travel for gear damping; native velocity is the final substep.
        supportVelocity=relief and velocity or definition.gear and previous and M.scale(M.sub(position,previous.position),1/dt) or nil}
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function()P.samples=setmetatable({},{__mode="k"})end)end
function P.couple(torque,arm)
    local magnitude=M.length(torque)
    if magnitude<1e-9 then return nil end
    local axis=M.scale(torque,1/magnitude)
    local seed=math.abs(axis.y)<0.8 and M.v(0,1,0) or M.v(1,0,0)
    local offset=M.scale(M.unit(M.cross(axis,seed)),arm)
    local force=M.scale(M.cross(axis,M.unit(offset)),magnitude/(2*arm))
    return offset,force
end
local function push(vehicle,offset,force,scale,fullDebug)
    local magnitude=M.length(force)
    if magnitude<1e-6 then return end
    -- Verified applyImpulseGeneric stores relPos=(dx,dz,dy) WITHOUT height scaling.
    -- Its z point argument therefore uses the desired Bullet lever, not a display Z-level.
    local x,y,z=vehicle:getX()+offset.x,vehicle:getY()+offset.z,vehicle:getZ()+offset.y
    local dx,dy,dz,amount=force.x/magnitude,force.z/magnitude,force.y/magnitude,magnitude*scale
    -- A bridge exception may occur AFTER queuing. Propagate it: never retry an uncertain effect.
    if VSCApplyAircraftImpulse then
        local handled=VSCApplyAircraftImpulse(vehicle,x,y,z,dx,dy,dz,amount,fullDebug)
        if handled==true then return end
        if handled~=false then error("impulse bridge returned an uncertain result; refusing duplicate application") end
    end
    vehicle:applyImpulseGeneric(x,y,z,dx,dy,dz,amount)
end
-- Restore a velocity delta through the ORIGINAL native impulse queue. This queue
-- is converted to force with impulseGain and consumed for stepSeconds, once.
function P.restoreMomentum(vehicle,body,delta,definition)
    assert(M.validVector(delta) and M.finite(body.mass) and body.mass>0,"invalid momentum recovery")
    P.invalidate(vehicle)
    if VSCResumeAircraftMomentum then
        local wanted=M.add(body.velocity,delta)
        local outcome=VSCResumeAircraftMomentum(vehicle,wanted.x,wanted.y,wanted.z)
        if outcome=="restored" or outcome=="moving" or outcome=="blocked" then return outcome end
        if outcome~="unavailable" then error("uncertain momentum bridge result; refusing impulse retry") end
    end
    local p=definition.physics
    -- Leaving Bullet static can restore the script mass rather than current fuel/load mass.
    vehicle:updateTotalMass()
    local mass=assert(M.number(vehicle:getMass()))
    assert(mass>0,"invalid resumed aircraft mass")
    local impulse=M.scale(delta,mass/(p.stepSeconds*p.impulseGain))
    local fullDebug=VSC.Settings and VSC.Settings.fullImpulseLog and VSC.Settings.fullImpulseLog() or false
    push(vehicle,M.v(),impulse,1,fullDebug)
end
function P.apply(vehicle,result,dt,definition,flightControls)
    local p=definition.physics
    assert(M.finite(dt) and dt>0 and dt<=p.maxFrameSeconds,"unsafe physics interval")
    assert(M.validVector(result.force) and M.validVector(result.torque),"invalid physics output")
    -- PZ multiplies the queue by 30 and consumes it for a 0.01-second substep.
    local scale=dt/(p.stepSeconds*p.impulseGain)
    local fullDebug=VSC.Settings and VSC.Settings.fullImpulseLog and VSC.Settings.fullImpulseLog() or false
    push(vehicle,M.v(),result.force,scale,fullDebug)
    local offset,force=P.couple(result.torque,p.coupleArm)
    if offset then
        local magnitude=M.length(force)
        if magnitude<1e-6 then return end
        if flightControls and VSCApplyAircraftControlCouple then
            local x,y,z=vehicle:getX(),vehicle:getY(),vehicle:getZ()
            local handled=VSCApplyAircraftControlCouple(vehicle,
                x+offset.x,y+offset.z,z+offset.y,x-offset.x,y-offset.z,z-offset.y,
                force.x/magnitude,force.z/magnitude,force.y/magnitude,magnitude*scale,fullDebug)
            if handled==true then return end
            if handled~=false then error("control impulse bridge returned an uncertain result") end
        end
        push(vehicle,offset,force,scale,fullDebug)
        push(vehicle,M.scale(offset,-1),M.scale(force,-1),scale,fullDebug)
    end
end

function P.recoverySurface(vehicle,body,definition)
    local g=definition.ground
    if not g or not getCell then return nil end
    if M.length(body.velocity)>(g.recoverySpeed or 0.15) then return nil end
    local cell=getCell();if not cell then return nil end
    local heightScale=definition.physics.heightScale
    local floor=math.floor(body.position.y/heightScale)
    -- A stopped nose-down body can rest above a floor without any gear probe touching.
    local minimum=math.max(0, floor-(g.recoveryFloorRange or 3))
    local heading=VSC.Autopilot.heading(body.orientation)
    local q=M.axisAngle(M.v(0,1,0),heading)
    local height=0
    for _,point in ipairs(g.probes) do height=math.max(height,-point.y) end
    height=g.recoveryHeight or height
    if height<=0 or height>=heightScale*0.99 then return nil end
    -- Scan loaded floors downwards; never fetch chunks or invent a surface.
    for level=floor,math.min(minimum,floor),-1 do
        local supported=true
        for _,point in ipairs(g.probes) do
            local offset=M.rotate(q,M.v(point.x,0,point.z))
            local square=cell:getGridSquare(math.floor(body.position.x+offset.x),math.floor(body.position.z+offset.z),level)
            if not VSC.Surface.supports(square) then supported=false;break end
        end
        if supported then return {floor=level,height=height,heading=heading} end
    end
end
function P.levelGround(vehicle,surface,definition)
    if isClient() and not vehicle:isLocalPhysicSim() then return false end
    -- Both methods are exposed in the installed B42 vehicle-angle UI.
    -- setDebugZ internally applies PHYSICS_Z_SCALE and retains the current floor.
    -- setDebugZ preserves the old floor; selecting the found floor first is essential.
    P.invalidate(vehicle)
    vehicle:setZ(surface.floor)
    vehicle:setDebugZ(surface.height/definition.physics.heightScale)
    vehicle:setAngles(0,math.deg(surface.heading),0)
    vehicle:setPhysicsActive(true)
    return true
end
