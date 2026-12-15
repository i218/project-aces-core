require "VSC/AircraftIndex"
require "VSC/CoreEvents"
require "VSC/Water"
require "VSC/PhysicsAdapter"
require "VSC/WaterEngine"
VSC.WaterAdapter={records=setmetatable({},{__mode="k"})}
local A,M=VSC.WaterAdapter,VSC.Math
function A.pose(v,result,d)
    if result.snapHeight or result.angles then
        VSC.Physics.invalidate(v)
        local r=VSC.Runtime
        if r and r.vehicleId==v:getId() then
            -- This is a deliberate discontinuity, not a measured angular velocity
            -- or a chunk freeze whose old momentum/damage must be restored.
            r.previous=nil;r.streamingMomentum=nil;r.boundaryDamage=nil;r.autopilot=nil
        end
        -- Transform and Vector3f are stock Lua-exposed classes. Unlike setDebugZ,
        -- this does not retain an already-negative native floor.
        if result.angles then
            -- Quaternionf is NOT a stock Lua global in B42. Use the exposed
            -- native Euler API after decomposing our pure-Lua quaternion.
            local a=result.angles
            local q=M.multiply(M.axisAngle(M.v(0,1,0),a.yaw),M.axisAngle(M.v(1,0,0),a.pitch))
            local r,u,f=M.rotate(q,M.v(1,0,0)),M.rotate(q,M.v(0,1,0)),M.rotate(q,M.v(0,0,1))
            local y=math.asin(M.clamp(f.x,-1,1));local x,z
            if math.abs(math.cos(y))>1e-6 then x=math.atan2(-f.y,f.z);z=math.atan2(-u.x,r.x)
            else x=math.atan2(u.z,u.y);z=0 end
            v:setAngles(math.deg(x),math.deg(y),math.deg(z))
        end
        local t=Transform.new();v:getWorldTransform(t)
        if result.snapHeight then local p=t:getOrigin();p:set(p:x(),result.snapHeight,p:z()) end
        v:setWorldTransform(t)
        if result.snapHeight then v:setZ(math.floor(result.snapHeight/d.physics.heightScale)) end
    end
end
function A.step(v,d,dt)
    if VSC.AircraftTeleport and VSC.AircraftTeleport.busy(v) then return end
    if isClient() and not v:isLocalPhysicSim() then A.records[v]=nil;return end
    local saved=VSC.WaterState.get(v)
    local pos=v:getWorldPos(0,0,0,Vector3f.new());local y=M.number(pos:z())*d.physics.heightScale
    local prior=A.records[v]
    local crossed=prior and prior.previous and prior.previous>.25 and y<=.25
    if not (saved and saved.floating) and (y>(d.water and d.water.contactRange or 4) or y< -8 and not crossed) then A.records[v]={previous=y};return end
    local body=VSC.Physics.read(v,nil,dt,d,true)
    local water,clearance=VSC.Water.surface(getCell(),body,d)
    body.waterClearance=clearance
    body.engineWaterClearance=VSC.Water.engineSurface(getCell(),body,d)
    body.engineRunning=v:isEngineRunning()
    if saved and saved.floating then prior=prior or {};prior.floating=true;prior.contact=true end
    local state,result=VSC.Water.step(prior,body,d,dt,water)
    A.records[v]=state;state.floating=result.floating
    if not result.active then return end

    A.pose(v,result,d)
    if result.floating then v:setPhysicsActive(false)
    else VSC.Physics.apply(v,result,dt,d) end
    if result.impact then
        local mode=VSC.FlightTuning.resolve(d,"WaterMode")
        if isClient() then sendClientCommand(getPlayer(),"VSCWater","impact",{vehicleId=v:getId(),sink=result.impact,engineClearance=body.engineWaterClearance})
        else VSC.Water.hit(v,result.impact,mode) end
    end
end
function A.tick()
    if isGamePaused and isGamePaused() then return end
    local dt=M.number(getGameTime():getPhysicsSecondsSinceLastUpdate())
    if not dt or dt<=0 then return end
    local cell=getCell();if not cell then return end
    for _,v in ipairs(VSC.AircraftScan.list(true)) do
        local d=VSC.Registry.get(v)
        if d and dt<=d.physics.maxFrameSeconds then
            local ok,err=pcall(A.step,v,d,dt)
            if not ok and A.error~=tostring(err) then A.error=tostring(err);print("[VSC] water: "..A.error) end
        end
    end
end
VSC.CoreEvents.add("OnTick","VSC/WaterAdapter",A.tick)
