require "VSC/Math"
VSC.Gear={}
local M=VSC.Math
-- Supplemental spring forces above B42's native per-wheel force ceiling.
-- The rigid body keeps its actual mass and gravity. No force away from a loaded floor.
function VSC.Gear.solve(body,definition,floorAt,present,dt)
    dt=dt or definition.physics.stepSeconds
    local g=definition.gear;local force,torque=M.v(),M.v();local contacts=0
    if not g or body.gearDown==false then return {force=force,torque=torque,contacts=0} end
    if present then
        for _,wheel in ipairs(g.wheels) do
            if not present(wheel.id) then
                -- This supplemental support assumes a complete landing triangle.
                -- An incomplete spring set can inject rocking energy against chassis contacts.
                -- Let native gravity/collisions settle a broken aircraft instead.
                return {force=force,torque=torque,contacts=0,incomplete=true}
            end
        end
    end
    local up=M.rotate(body.orientation,M.v(0,1,0))
    if up.y<g.minimumUp then return {force=force,torque=torque,contacts=0} end
    local omega=M.rotate(body.orientation,body.rates)
    for _,wheel in ipairs(g.wheels) do
        if not present or present(wheel.id) then
            local offset=M.rotate(body.orientation,wheel.point)
            local world=M.add(body.position,offset)
            local floor=floorAt(world)
            if floor then
                local compression=floor-world.y
                if compression>0 and compression<=g.maxCompression then
                    contacts=contacts+1
                    local velocity=M.add(body.supportVelocity or body.velocity,M.cross(omega,offset))
                    local damping=velocity.y<0 and g.compressionDamping or g.reboundDamping
                    -- Implicit spring/damper response avoids long-frame impulse overshoot while
                    -- preserving the same static wheel-load equilibrium at every frame rate.
                    local weight=definition.physics.gravity*wheel.loadShare
                    local divisor=1+damping*dt+g.stiffness*dt*dt
                    local stiffness=g.stiffness/divisor
                    local effectiveDamping=(damping+g.stiffness*dt)/divisor
                    local requested=body.mass*(weight+stiffness*(compression/(up.y*up.y)-weight/g.stiffness)
                        -effectiveDamping*velocity.y/up.y)
                    requested=M.clamp(requested,0,body.mass*definition.physics.gravity*wheel.loadShare*g.loadFactor)
                    local extra=math.max(0,requested-g.nativeWheelForceLimit)
                    local added=M.v(0,extra,0)
                    force=M.add(force,added);torque=M.add(torque,M.cross(offset,added))
                    if body.unpiloted or body.supportRest then
                        -- Vertical springs cannot dissipate taxi/yaw energy. In particular a
                        -- chassis penetrating the floor at spawn otherwise keeps rotating,
                        -- and the low-rate rest gate can never engage. Dissipate at each
                        -- actual wheel contact, also when piloted ground-rest has
                        -- suspended the flight solver. No pose setter or airborne drag.
                        local v=M.add(body.velocity,M.cross(omega,offset))
                        local damping=math.min(2,definition.ground and definition.ground.rest and definition.ground.rest.damping or 2)
                        local friction=M.v(-v.x*body.mass*wheel.loadShare*damping/(1+damping*dt),0,
                            -v.z*body.mass*wheel.loadShare*damping/(1+damping*dt))
                        friction=M.limit(friction,requested*0.6*(body.wheelContact and body.wheelContact.grip or 1))
                        force=M.add(force,friction);torque=M.add(torque,M.cross(offset,friction))
                    end
                end
            end
        end
    end
    return {force=force,torque=torque,contacts=contacts}
end

-- Compliant horizontal standstill support, not a transform/velocity setter.
-- Horizontal damping uses measured native velocity, not quantized world-coordinate differences.
function VSC.Gear.restForce(body,anchor,previous,dt,definition)
    local r=definition.ground.rest
    local movement=body.velocity
    local error=M.sub(body.position,anchor)
    return M.limit(M.v(-body.mass*(error.x*r.springGain+movement.x*r.damping),0,
        -body.mass*(error.z*r.springGain+movement.z*r.damping)),body.mass*r.maxAcceleration)
end
