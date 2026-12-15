require "VSC/AircraftIndex"
require "VSC/CoreEvents"
require "VSC/PhysicsAdapter"
require "VSC/Simulation/Gear"
require "VSC/RestAdapter"
require "VSC/MassAdapter"
VSC.GearAdapter={records={}}
local A,M=VSC.GearAdapter,VSC.Math
function A.floorAt(world,definition,vehicle)
    if not getCell then return end
    local cell=getCell();if not cell then return end
    local scale=definition.physics.heightScale
    local relief=vehicle and VSCAircraftReliefOffset and VSCAircraftReliefOffset(vehicle,world.x,world.z) or 0
    relief=M.number(relief) or 0
    local floor=math.floor((world.y-relief)/scale+0.5)
    if math.abs(world.y-floor*scale-relief)>definition.gear.maxCompression then return end
    local square=cell:getGridSquare(math.floor(world.x),math.floor(world.z),floor)
    if VSC.Surface.supports(square) then return floor*scale+relief end
end
function A.support(vehicle,body,definition,dt)
    if VSC.RetractableGear and not VSC.RetractableGear.locked(vehicle,definition) then return {force=M.v(),torque=M.v(),contacts=0} end
    return VSC.Gear.solve(body,definition,function(world) return A.floorAt(world,definition,vehicle) end,function(id)
        local tire=vehicle:getPartById("Tire"..id)
        local suspension=vehicle:getPartById("Suspension"..id)
        return tire and tire:getInventoryItem()~=nil and suspension and suspension:getInventoryItem()~=nil and (not suspension.getCondition or suspension:getCondition()>0)
    end,dt)
end
function A.step(vehicle,definition,dt)
    if VSC.AircraftTeleport and VSC.AircraftTeleport.busy(vehicle) then return end
    local id=vehicle:getId()
    -- No support snapshot, damping history or impulse work for fully stowed legs.
    if definition.retraction and VSC.RetractableGear.position(vehicle,definition)==0
        and not VSC.RetractableGear.down(vehicle,definition) then A.records[id]=nil;return end
    if isClient() and not vehicle:isLocalPhysicSim() then A.records[id]=nil;return end
    if vehicle.isPhysicsActive and not vehicle:isPhysicsActive() then A.records[id]=nil;return end
    local runtime=VSC.Runtime
    -- Laboratory gravity compensation is already a separate test mode.
    if runtime and runtime.vehicleId==id and runtime.bench then A.records[id]=nil;return end
    local rest=VSC.RestAdapter.records[id]
    if rest and rest.vehicle==vehicle and rest.sleeping then A.records[id]=nil;return end
    local record=A.records[id]
    if not record or record.vehicle~=vehicle then record={vehicle=vehicle};A.records[id]=record end
    local body=VSC.Physics.read(vehicle,record.previous,dt,definition,true)
    body.unpiloted=vehicle.getDriver and vehicle:getDriver()==nil or false
    -- The flight solver yields while resting, but heavy aircraft still need
    -- dynamic suspension. Its tyre resistance must not yield with the solver.
    body.supportRest=rest and rest.vehicle==vehicle and rest.supportRest and body.fullContact==true or false
    local result=A.support(vehicle,body,definition,dt)
    if rest and rest.vehicle==vehicle and rest.supportRest and body.fullContact then
        result.force=M.add(result.force,VSC.Gear.restForce(body,rest.position,record.previous,dt,definition))
    end
    record.previous=body;record.result=result;record.at=getTimestampMs()
    VSC.Physics.apply(vehicle,result,dt,definition)
end
function A.scan()
    local dt=M.number(getGameTime():getPhysicsSecondsSinceLastUpdate())
    if not dt or dt<=0 then return end
    local cell=getCell();if not cell then return end
    local seen={}
    for _,vehicle in ipairs(VSC.AircraftScan.list(true)) do
        local definition=VSC.Registry.get(vehicle)
        if definition and definition.gear then
            local id=vehicle:getId();seen[id]=true
            if dt<=definition.physics.maxFrameSeconds then
                local ok,err=pcall(A.step,vehicle,definition,dt)
                if not ok and A.lastError~=tostring(err) then A.lastError=tostring(err);print("[VSC] gear adapter: "..A.lastError) end
            else A.records[id]=nil end
        end
    end
    for id in pairs(A.records) do if not seen[id] then A.records[id]=nil end end
end
VSC.CoreEvents.add("OnTick","VSC/GearAdapter",A.scan)
Events.OnGameStart.Add(function() A.records={} end)
