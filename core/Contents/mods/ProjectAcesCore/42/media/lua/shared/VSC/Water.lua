require "VSC/Math"
require "VSC/FlightTuning"
require "VSC/WaterState"
VSC.Water={}
local W,M=VSC.Water,VSC.Math
function W.square(cell,x,z)
    local s=cell and cell:getGridSquare(math.floor(x),math.floor(z),0)
    return s and s.isWaterSquare and s:isWaterSquare() and not (s.hasFloorOverWater and s:hasFloorOverWater()) and s or nil
end
-- Test actual hull/gear points over LOADED water, rather than waiting for
-- the rigid-body centre to submerge after Bullet has already struck the floor.
function W.surface(cell,body,d)
    local points=d.water and d.water.contactPoints
    if not points then return W.square(cell,body.position.x,body.position.z)~=nil,body.position.y end
    local clearance
    local function probe(point)
        local p=M.add(body.position,M.rotate(body.orientation,point))
        if W.square(cell,p.x,p.z) then clearance=math.min(clearance or math.huge,p.y) end
    end
    for _,p in ipairs(points) do probe(p) end
    if body.gearDown~=false and d.gear then for _,wheel in ipairs(d.gear.wheels) do probe(wheel.point) end end
    return clearance~=nil,clearance
end
function W.nearSquare(cell,v,d)
    if W.square(cell,v:getX(),v:getY()) then return true end
    for _,point in ipairs(d.water and d.water.contactPoints or {}) do
        local p=v:getWorldPos(point.x,point.y,point.z,Vector3f.new())
        if W.square(cell,p:x(),p:y()) then return true end
    end
    return false
end
function W.engineSurface(cell,body,d)
    local points=d.water and d.water.enginePoints
    if not points then return body.waterClearance or body.position.y end
    local clearance
    for _,point in ipairs(points)do
        local p=M.add(body.position,M.rotate(body.orientation,point))
        if W.square(cell,p.x,p.z)then clearance=math.min(clearance or math.huge,p.y)end
    end
    return clearance
end
function W.step(state,body,d,dt,water)
    local s=state or {};local y=body.position.y;local line=s.floating and (d.water and d.water.floatHeight or .25) or .25
    local result={force=M.v(),torque=M.v(),active=false}
    if not M.finite(dt) or dt<=0 or dt>d.physics.maxFrameSeconds then return s,result end
    local mode=VSC.FlightTuning.resolve(d,"WaterMode")
    if s.floating then mode=1 end
    local clearance=body.waterClearance or y
    local crossed=s.previous and s.previous>.25 and y<=.25
    if not s.floating and (mode==0 or not water or y>(d.water and d.water.contactRange or 3) or y< -8 and not crossed) then s.contact=false;s.previous=y;return s,result end
    if not s.floating and d.water and d.water.enginePoints then
        local engine=body.engineWaterClearance
        local depth=d.water.floodDepth or .12
        if not engine or engine> -depth then
            -- Wheels and hull may skim without flooding the engine, marking
            -- the aircraft wet, deploying a raft or snapping its pose upright.
            if engine and engine>depth+.3 then s.contact=false end
            if clearance<=.25 and body.velocity.y<0 then
                local sink=math.max(0,-body.velocity.y)
                result.active=true;result.skimming=true
                result.force=M.v(-body.mass*body.velocity.x*.05,
                    body.mass*math.min(d.physics.gravity*3,sink/.3),-body.mass*body.velocity.z*.05)
            end
            s.previous=y;s.previousClearance=clearance;s.previousEngineClearance=engine
            return s,result
        end
        local previous=s.previousEngineClearance or engine-body.velocity.y*dt
        if not s.contact and previous< -depth-.5 then s.previous=y;s.previousEngineClearance=engine;return s,result end
    end
    -- Existing deep underground aircraft are not silently teleported back to water.
    local predicted=s.previousClearance or s.previous or clearance-body.velocity.y*dt
    local touching=clearance<=line or clearance+body.velocity.y*dt<=line
    if not touching and not (mode==1 and s.contact) then
        -- Rearm only after a real departure, not Bullet substep chatter at the waterline.
        if mode~=2 or clearance>line+.3 then s.contact=false end
        s.previous=y;return s,result
    end
    if not (d.water and d.water.enginePoints) and not s.contact and clearance<line and predicted<line-.5 then s.previous=y;return s,result end
    result.active=true
    local sink=math.max(0,-body.velocity.y)
    if not s.contact then
        result.impact=sink -- Even a level skim wets the engine; contact hysteresis prevents chatter.
        s.contact=true
    end
    if not s.floating and clearance<line then result.snapHeight=y+line-clearance end
    if mode==2 then
        if result.impact and body.engineRunning then
            local f=d.flight or {};local scale=f.airSpeedScale or 1
            local cl=math.max(.1,(f.liftOffset or .5)+(f.liftSlope or 3)*.12)
            local safe=math.sqrt(2*body.mass*d.physics.gravity/((f.density or 1.225)*(f.area or 28)*cl))/scale*1.25
            local speed=math.max(safe,M.length(body.velocity)*.88)
            local forward=M.rotate(body.orientation,M.v(0,0,1))
            local flat=M.v(body.velocity.x,0,body.velocity.z)
            if M.length(flat)<1 then flat=M.v(forward.x,0,forward.z) end
            if M.length(flat)<.01 then flat=M.v(0,0,1) end
            flat=M.unit(flat);local climb=math.rad(10)
            result.velocity=M.add(M.scale(flat,speed*math.cos(climb)),M.v(0,speed*math.sin(climb),0))
            result.angles={pitch=-(climb+.12),yaw=math.atan2(flat.x,flat.z),roll=0}
            result.snapHeight=math.max(y,y+line+.3-clearance);result.bounce=true
            result.force=M.v(body.mass*result.velocity.x/dt,body.mass*(d.physics.gravity+result.velocity.y/dt),body.mass*result.velocity.z/dt)
        elseif result.impact then
            local rebound=M.clamp(sink*.35,0,20)
            result.force=M.v(-body.mass*body.velocity.x*.12/dt,body.mass*(d.physics.gravity+(rebound-body.velocity.y)/dt),-body.mass*body.velocity.z*.12/dt)
            result.bounce=true
        elseif body.velocity.y<=0 then
            result.force=M.v(0,body.mass*(d.physics.gravity-body.velocity.y/dt),0)
        else result.active=false end
    else
        result.floating=true;s.floating=true
        line=d.water and d.water.floatHeight or .25
        local forward=M.rotate(body.orientation,M.v(0,0,1))
        s.heading=s.heading or math.atan2(forward.x,forward.z)
        if not s.levelled or M.rotate(body.orientation,M.v(0,1,0)).y<.999 then
            result.angles={pitch=0,yaw=s.heading,roll=0};s.levelled=true
        end
        if math.abs(y-line)>.01 then result.snapHeight=line end
        result.force=M.v(-body.mass*body.velocity.x*math.min(2,1/dt),body.mass*(d.physics.gravity-body.velocity.y/dt),-body.mass*body.velocity.z*math.min(2,1/dt))
        result.torque=M.rotate(body.orientation,M.scale(body.rates,-body.mass*5))
    end
    if result.snapHeight then
        -- Native teleportVehicle (used by setDebugZ) clears Bullet velocity.
        -- Do not cancel the pre-snap velocity again: it would launch the aircraft.
        if result.velocity then
            -- Pose corrections clear Bullet velocity; restore the desired departure once.
        elseif result.bounce then
            local rebound=M.clamp(sink*.35,0,20)
            result.force=M.v(body.mass*body.velocity.x*.88/dt,body.mass*(d.physics.gravity+rebound/dt),body.mass*body.velocity.z*.88/dt)
        else result.force=M.v(0,body.mass*d.physics.gravity,0);result.torque=M.v() end
    end
    s.previous=y;s.previousClearance=clearance;s.previousEngineClearance=body.engineWaterClearance
    return s,result
end
function W.damage(sink) return M.clamp((sink-2)*4,0,100) end
function W.hit(vehicle,sink,mode)
    if mode~=1 and mode~=2 then return 0 end
    VSC.WaterState.mark(vehicle,mode)
    if vehicle.shutOff and mode==1 then vehicle:shutOff() end
    if mode==1 then
        local p=vehicle:getPartById("Engine")
        if p and p:getCondition()>=100 then p:setCondition(99);vehicle:transmitPartCondition(p) end
        -- The flood repair marker is service state, not a physical hit on the casing.
        if VSC.EngineShield then VSC.EngineShield.records[vehicle]=nil end
    end
    if mode~=2 then return 0 end
    local damage=math.max(1,W.damage(sink))
    for _,id in ipairs({"Engine","GasTank"}) do
        local part=vehicle:getPartById(id)
        if id=="Engine" and VSC.EngineShield and vehicle.getScriptName then
            VSC.EngineShield.damage(vehicle,VSC.Registry.get(vehicle),damage)
        elseif part then part:setCondition(math.max(0,part:getCondition()-damage));vehicle:transmitPartCondition(part) end
    end
    return damage
end
return W
