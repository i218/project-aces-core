require "VSC/AircraftIndex"
require "VSC/CoreEvents"
require "VSC/PhysicsAdapter"
require "VSC/Registry"
VSC.RestAdapter={records={}}
local S,M=VSC.RestAdapter,VSC.Math
function S.step(vehicle,body,result,dt,bench)
    if VSC.AircraftTeleport and VSC.AircraftTeleport.busy(vehicle) then return false end
    local definition=VSC.Registry.get(vehicle)
    local config=definition and definition.ground and definition.ground.rest
    if not config or (isClient() and not vehicle:isLocalPhysicSim()) then return false end
    local id=vehicle:getId();local state=S.records[id]
    if not state or state.vehicle~=vehicle then state={vehicle=vehicle,elapsed=0};S.records[id]=state end
    state.previous=body
    -- Render frames can repeat a physics pose. Position differencing then alternates
    -- zero and large velocities, amplified by world-coordinate float quantization.
    local velocity=body.velocity
    -- Vertical final-substep velocity can oscillate under supplemental springs;
    -- retain the averaged vertical travel there, without using quantized horizontal travel.
    local vertical=definition.gear and body.supportVelocity and body.supportVelocity.y or velocity.y
    local measured=M.v(velocity.x,vertical,velocity.z)
    local blend=1-math.exp(-dt/0.25)
    state.filtered=state.filtered and M.add(state.filtered,M.scale(M.sub(measured,state.filtered),blend)) or measured
    state.filteredRates=state.filteredRates and M.add(state.filteredRates,M.scale(M.sub(body.rates,state.filteredRates),blend)) or body.rates
    local horizontal=math.sqrt(state.filtered.x^2+state.filtered.z^2)
    -- Filter suspension ripple for eligibility; substantial motion/impact wakes immediately.
    local hardMotion=math.sqrt(velocity.x^2+velocity.z^2)>math.max(0.6,config.speed*4)
        or math.abs(vertical)>math.max(0.8,config.vertical*4)
    local moving=horizontal>config.speed or math.abs(state.filtered.y)>config.vertical or hardMotion
    local commanded=result and ((result.throttle or 0)>0.00001 or (result.targetSpeed or 0)<0)
    local towing=(vehicle.getVehicleTowing and vehicle:getVehicleTowing()) or (vehicle.getVehicleTowedBy and vehicle:getVehicleTowedBy())
    local displaced=state.position and math.sqrt((body.position.x-state.position.x)^2
        +(body.position.z-state.position.z)^2)>0.05
    local eligible=not bench and body.fullContact==true and not moving and not commanded and not towing
        and M.length(state.filteredRates)<config.rate and M.length(body.rates)<config.rate*4 and not ((state.sleeping or state.supportRest) and displaced)
    if not eligible then
        if state.sleeping then vehicle:setPhysicsActive(true,false) end
        state.elapsed=0;state.sleeping=false;state.supportRest=false;state.position=nil
        return false
    end
    state.elapsed=state.elapsed+dt
    if state.elapsed>=config.delay then
        -- B42's second argument false preserves the dynamic body: never convert to static.
        -- Native collisions may wake it; no position/velocity setters or teleports.
        if definition.gear and body.mass and body.mass*definition.physics.gravity>#definition.gear.wheels*definition.gear.nativeWheelForceLimit then
            -- Native deactivation would remove the supplemental gear support and collapse it.
            -- Keep the real-mass body dynamic; GearAdapter supplies a compliant ground hold.
            state.supportRest=true;state.sleeping=false
        else vehicle:setPhysicsActive(false,false);state.sleeping=true end
        state.position=state.position or M.v(body.position.x,body.position.y,body.position.z)
        return true
    end
    return false
end
function S.scan()
    local dt=M.number(getGameTime():getPhysicsSecondsSinceLastUpdate())
    if not dt or dt<=0 or dt>0.1 then return end
    local cell=getCell();if not cell then return end
    local seen={}
    for _,vehicle in ipairs(VSC.AircraftScan.list(true)) do
        local definition=VSC.Registry.get(vehicle)
        if definition and definition.ground and definition.ground.rest then
            local id=vehicle:getId();seen[id]=true
            local runtime=VSC.Runtime
            if isClient() and not vehicle:isLocalPhysicSim() then S.records[id]=nil
            elseif not (runtime and runtime.armed and runtime.vehicleId==id) then
                local old=S.records[id]
                local body=VSC.Physics.read(vehicle,old and old.previous,dt,definition,true)
                S.step(vehicle,body,nil,dt,runtime and runtime.vehicleId==id and runtime.bench==true)
                if S.records[id] then S.records[id].previous=body end
            end
        end
    end
    for id in pairs(S.records) do if not seen[id] then S.records[id]=nil end end
end
VSC.CoreEvents.add("OnTick","VSC/RestAdapter",function()
    local ok,err=pcall(S.scan)
    if not ok and S.lastError~=tostring(err) then S.lastError=tostring(err);print("[VSC] rest adapter: "..S.lastError) end
end)
Events.OnGameStart.Add(function() S.records={} end)
return S
