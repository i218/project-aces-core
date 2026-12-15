require "VSC/Math"
require "VSC/Surface"
require "VSC/RetractableGear"
local M=VSC.Math
VSC.Ground={}
-- Prototype force-based taxi controller. No native wheel-contact API is Lua-exposed.
-- Contact is a conservative loaded-floor/probe approximation, never absolute altitude.
function VSC.Ground.contact(vehicle,definition,up,velocity,raw)
    if VSC.RetractableGear and not VSC.RetractableGear.locked(vehicle,definition) then return false,false end
    local g=definition.ground
    if not g or up.y<0.7 or not getCell then return false,false end
    local cell=getCell();if not cell then return false,false end
    local contacts,fullContacts=0,0
    local survey={count=0,total=#g.probes,steering=false,grip=1,brake=1,compressionMeters={},probes={},reliefMeters={},clearanceMeters={},floorLevels={}}
    local tolerance=g.touchTolerance or g.contactTolerance
    -- Reuse the same origin/basis sample when called by Physics.read. Contact
    -- and terrain queries remain live and belong to this consumer.
    local cx,cy,cz,forward
    if raw then
        cx,cy,cz=raw.location.x,raw.location.y,raw.location.z;forward=raw.forward
    else
        local temp=Vector3f.new();local centre=vehicle:getWorldPos(0,0,0,temp)
        cx,cy,cz=M.number(centre:x()),M.number(centre:y()),M.number(centre:z())
        local f=vehicle:getForwardVector(temp)
        forward=M.unit(M.v(M.number(f:x()),M.number(f:y()),M.number(f:z())))
    end
    local right=M.unit(M.cross(up,forward))
    for index,point in ipairs(g.probes) do
        local offset=M.add(M.scale(right,point.x),M.add(M.scale(up,point.y),M.scale(forward,point.z)))
        local z=cz+offset.y/definition.physics.heightScale
        local relief=VSCAircraftReliefOffset and VSCAircraftReliefOffset(vehicle,cx+offset.x,cy+offset.z) or 0
        relief=M.number(relief) or 0
        local floor=math.floor(z-relief/definition.physics.heightScale+0.5)
        local square=cell:getGridSquare(math.floor(cx+offset.x),math.floor(cy+offset.z),floor)
        local clearance=(z-floor)*definition.physics.heightScale-relief
        survey.reliefMeters[index]=relief;survey.clearanceMeters[index]=clearance;survey.floorLevels[index]=floor
        -- Fixed probes move below the floor as the real-mass supplemental springs compress.
        -- Negative compression is supported contact; positive clearance is separation.
        local lower=definition.gear and -definition.gear.maxCompression or -g.contactTolerance
        local supported=VSC.Surface.supports(square)
        if supported and clearance>=lower and clearance<1.7 then
            survey.nearSupport=(survey.nearSupport or 0)+1
        end
        if supported and clearance>=lower and clearance<=tolerance then
            survey.probes[index]=true
            survey.compressionMeters[index]=math.max(0,-clearance)
            contacts=contacts+1
            local grip,brake=VSC.Surface.read(square,g.surfaces)
            survey.grip=math.min(survey.grip,grip);survey.brake=math.min(survey.brake,brake)
            if index==(g.steeringProbe or 1) then survey.steering=true end
            local fullLower=definition.gear and lower or -(g.fullContactTolerance or 0.08)
            if clearance>=fullLower and clearance<=math.min(tolerance,g.fullContactTolerance or 0.08) then
                fullContacts=fullContacts+1
            end
        end
    end
    local equipped=true
    if vehicle.getPartById then
        for _,id in ipairs(g.requiredParts or {}) do
            local part=vehicle:getPartById(id)
            if not part or not part:getInventoryItem() or (part.getCondition and part:getCondition()<=0) then equipped=false;break end
        end
    end
    -- Missing landing gear must release ground-hold/sleep and cannot engage full-contact pads.
    survey.count=contacts;survey.fullCount=fullContacts
    if not equipped then survey.nearSupport=nil end
    survey.steering=survey.steering and equipped
    return contacts>=2 and equipped,fullContacts==#g.probes and equipped,survey
end
-- Each loaded tyre resists sideways slip at its OWN contact point.
-- This lets the nose steer while the main-gear contact constrains the body; no moving body pivot.
function VSC.Ground.wheelForces(body,definition,velocity,angle)
    local g=definition.ground;local force,torque=M.v(),0
    local contact=body.wheelContact;local yaw=body.rates.y
    for i,point in ipairs(g.probes) do
        local loaded=not contact or not contact.probes or contact.probes[i]==true
        if i==(g.steeringProbe or 1) and contact and contact.steering==false then loaded=false end
        if loaded then
            local steering=i==(g.steeringProbe or 1) and angle or 0
            local nx,nz=math.cos(steering),-math.sin(steering)
            local vx,vz=velocity.x+yaw*point.z,velocity.z-yaw*point.x
            local wheels=definition.gear and definition.gear.wheels
            local share=wheels and wheels[i] and wheels[i].loadShare or 1/#g.probes
            local grip=contact and contact.grip or 1
            local acceleration=M.clamp(-(vx*nx+vz*nz)*g.lateralGain,-g.gripAcceleration*grip,g.gripAcceleration*grip)
            local amount=body.mass*share*acceleration
            local fx,fz=nx*amount,nz*amount
            force.x=force.x+fx;force.z=force.z+fz;torque=torque+point.z*fx-point.x*fz
        end
    end
    return force,torque
end

local function toeBraking(body,g,gear,velocity,left,right,surface)
    local force,moment=0,0
    local contact=body.wheelContact
    local steer=g.steeringProbe or 1
    for i,point in ipairs(g.probes) do
        if i~=steer and (not contact or not contact.probes or contact.probes[i]) then
            local wheel=gear and gear.wheels and gear.wheels[i]
            local demand=point.x>0 and left or point.x<0 and right or 0
            local speed=velocity.z-body.rates.y*point.x
            local share=wheel and wheel.loadShare or 1/math.max(1,#g.probes-1)
            local decel=M.clamp(-speed*g.brakeGain,-g.brakeAcceleration,g.brakeAcceleration)
            local drag=decel*body.mass*share*demand*surface
            force=force+drag;moment=moment-point.x*drag
        end
    end
    return force,moment
end
function VSC.Ground.solve(body,input,definition,localVelocity)
    local g=definition.ground
    local speed=localVelocity.z
    local grip=body.wheelContact and body.wheelContact.grip or 1
    local brake=body.wheelContact and body.wheelContact.brake or 1
    local steering=not body.wheelContact or body.wheelContact.steering
    local angle=steering and input.yaw*g.steeringAngle/(1+(math.abs(speed)/g.fadeSpeed)^2) or 0
    -- Signed bicycle-model rate: no pivot on the spot; reverse changes turn direction.
    local desired=M.clamp(speed*math.tan(angle)/g.wheelbase,-g.maxYawRate,g.maxYawRate)
    local acceleration=steering and M.clamp((desired-body.rates.y)*g.yawGain,-g.maxYawAcceleration,g.maxYawAcceleration) or 0
    local force=M.v(-M.clamp(localVelocity.x*g.lateralGain*grip,-g.gripAcceleration*grip,g.gripAcceleration*grip)*body.mass,0,0)
    local contactTorque
    if g.wheelForces then force,contactTorque=VSC.Ground.wheelForces(body,definition,localVelocity,angle) end
    local targetSpeed
    if (input.brake or input.parking) and body.fullContact==true then
        targetSpeed=0
        local braking=M.v(g.wheelForces and 0 or -localVelocity.x*g.brakeGain*body.mass,0,-speed*g.brakeGain*body.mass)
        braking=M.scale(M.limit(braking,g.brakeAcceleration*body.mass),brake)
        force=g.wheelForces and M.add(force,braking) or braking
    elseif input.throttle<0 or (input.reverse and input.throttle<=0.01) then
        -- Negative throttle scales a slow backward speed target. Num0 remains an idle-only shortcut.
        -- This is force-based ground assistance, not a jet thrust reverser.
        local demand=input.throttle<0 and M.clamp(-input.throttle,0,1) or 1
        targetSpeed=-g.reverseSpeed*demand
        force.z=M.clamp((targetSpeed-speed)*g.reverseGain,-g.reverseAcceleration,g.reverseAcceleration)*body.mass*(body.engineFactor or 1)
    end
    local torque=contactTorque or acceleration*body.mass*definition.controls.inertiaPerKg.y
    local left,right=input.toeBrakeLeft or 0,input.toeBrakeRight or 0
    local pedalContact=false
    if (left>0 or right>0) and not input.parking and (not input.brake or body.fullContact~=true) then
        local drag,moment=toeBraking(body,g,definition.gear,localVelocity,left,right,brake)
        force.z=force.z+drag;torque=torque+moment
        pedalContact=moment~=0
    end
    return force,torque,angle,desired,targetSpeed,g.wheelForces==true or pedalContact
end
