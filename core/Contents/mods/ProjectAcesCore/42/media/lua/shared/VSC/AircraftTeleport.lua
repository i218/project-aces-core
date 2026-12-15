require "VSC/Math"
require "VSC/Registry"
VSC.AircraftTeleport={serial=0,pending=setmetatable({},{__mode="k"}),seen=setmetatable({},{__mode="k"})}
local T,M=VSC.AircraftTeleport,VSC.Math
function T.allowed(player)
    if not player then return false end
    if isClient() or isServer() then return player:isAccessLevel("admin") end
    return isDebugEnabled and isDebugEnabled()==true
end
function T.destination(x,y)
    if not M.finite(x) or not M.finite(y) or math.abs(x)>10000000 or math.abs(y)>10000000 then return false end
    local world=getWorld();local grid=world and world:getMetaGrid()
    local size=getChunkSizeInSquares and getChunkSizeInSquares() or 8
    return grid and grid:isValidChunk(math.floor(x/size),math.floor(y/size)) or false
end
function T.validate(player,args)
    if type(args)~="table" or not T.allowed(player) or player:isDead() or not T.destination(args.x,args.y) then return nil,"denied" end
    local v=player:getVehicle()
    if not v or not VSC.Registry.get(v) or v:getId()~=args.vehicleId or v:getSeat(player)<0 then return nil,"seat" end
    if v:getVehicleTowing() or v:getVehicleTowedBy() then return nil,"towing" end
    if VSC.WaterDeck and VSC.WaterDeck.hasRiders(v,VSC.Registry.get(v)) then return nil,"riders" end
    return v
end
function T.reset(v)
    if VSC.Physics and VSC.Physics.invalidate then VSC.Physics.invalidate(v)end
    local r=VSC.Runtime
    if r and r.vehicleId==v:getId() then
        r.previous=nil;r.body=nil;r.result=nil;r.rateObservation=nil;r.streamingMomentum=nil;r.boundaryDamage=nil;r.autopilot=nil
    end
    for _,name in ipairs({"RestAdapter","GearAdapter","WaterAdapter"}) do
        local service=VSC[name];local records=service and service.records
        if records then records[v]=nil;records[v:getId()]=nil end
    end
    -- Contact records own private native script slots: invalidate their region,
    -- never discard ownership without the contact service's release protocol.
    local contact=VSC.ContactAdapter and VSC.ContactAdapter.records[v]
    if contact then contact.at=nil;contact.region=nil;contact.sample=nil end
    local saved=VSC.FlightPersistence
    if saved then saved.pending[v]=nil;saved.lastCapture[v]=nil end
    v:getModData().VSCFlightState=nil
end
function T.message(v,x,y)
    local velocity=v:getLinearVelocity(Vector3f.new())
    T.serial=T.serial+1
    return {vehicleId=v:getId(),x=x,y=y,vx=velocity:x(),vy=velocity:y(),vz=velocity:z(),serial=T.serial}
end
function T.move(v,args)
    local pos=v:getWorldPos(0,0,0,Vector3f.new())
    local dx,dy=args.x-pos:x(),args.y-pos:y()
    local pose=v:getWorldTransform(Transform.new());local origin=pose:getOrigin()
    origin:set(origin:x()+dx,origin:y(),origin:z()+dy)
    T.reset(v)
    v:setWorldTransform(pose);v:setX(args.x);v:setY(args.y)
    v:setLastX(args.x);v:setLastY(args.y)
    if VSCSyncAircraftTeleportSquare then VSCSyncAircraftTeleportSquare(v) end
    if VSCInvalidateAircraftTeleportView then VSCInvalidateAircraftTeleportView(v) end
    -- teleportTo() and the vanilla teleport packet both exit the vehicle.
    -- Shift seated characters without changing the native seat associations.
    for seat=0,v:getMaxPassengers()-1 do
        local p=v:getCharacter(seat)
        if p then
            -- The vehicle's native replication may reach a client before our
            -- command. Absolute seat positions also move a still-stale rider.
            local seated=v:getPassengerWorldPos(seat,Vector3f.new())
            p:setX(seated:x());p:setY(seated:y())
            p:setLastX(p:getX());p:setLastY(p:getY())
        end
    end
end
function T.apply(v,args)
    if type(args)~="table" or not v or not VSC.Registry.get(v) or v:getId()~=args.vehicleId or not T.destination(args.x,args.y)
        or not M.finite(args.serial) or args.serial<1 or not M.finite(args.vx) or not M.finite(args.vy) or not M.finite(args.vz)
        or M.length(M.v(args.vx,args.vy,args.vz))>5000 then return false end
    if T.seen[v] and T.seen[v]>=args.serial then return false end
    T.seen[v]=args.serial
    local owner=not isClient() or v:isLocalPhysicSim()
    local rider=false
    if isClient() then for i=0,3 do
        local p=getSpecificPlayer(i);if p and p:getVehicle()==v then rider=true end
    end end
    -- Spectators receive ordinary vehicle replication; do not move their
    -- native physics bodies into terrain outside their own streaming window.
    if not owner and not rider then return true end
    if VSCHoldAircraftTeleport then VSCHoldAircraftTeleport(v,true) end
    if owner then v:setPhysicsActive(false) end
    if T.releaseLootSelection then T.releaseLootSelection(v) end
    T.move(v,args)
    if isClient() and rider then
        local cell=getCell()
        for i=0,3 do
            local p=getSpecificPlayer(i)
            if p and p:getVehicle()==v then
                local map=cell and cell:getChunkMap(i)
                if map then map:ProcessChunkPos(p) end
            end
        end
    end
    T.pending[v]={velocity=M.v(args.vx,args.vy,args.vz),x=args.x,y=args.y,restore=owner}
    return true
end
function T.busy(v) return T.pending[v]~=nil end
function T.resume(v)
    local job=T.pending[v];if not job then return false end
    local rider=not isClient()
    if isClient() then for i=0,3 do
        local p=getSpecificPlayer(i);if p and not p:isDead() and p:getVehicle()==v then rider=true end
    end end
    if v:isRemovedFromWorld() or not rider then
        if VSCHoldAircraftTeleport then VSCHoldAircraftTeleport(v,false) end
        if not v:isRemovedFromWorld() and job.restore and (not isClient() or v:isLocalPhysicSim()) then v:setPhysicsActive(true) end
        T.pending[v]=nil;return false
    end
    if VSCHoldAircraftTeleport then VSCHoldAircraftTeleport(v,true) end
    local cell=getCell()
    if not cell or not cell:getGridSquare(math.floor(job.x),math.floor(job.y),0) then return false end
    if VSCSyncAircraftTeleportSquare and VSCSyncAircraftTeleportSquare(v)==false then return false end
    if v:isInvalidChunkAround() then return false end
    local dt=getGameTime():getPhysicsSecondsSinceLastUpdate()
    if not M.finite(dt) or dt<=0 then return false end
    if VSCHoldAircraftTeleport then VSCHoldAircraftTeleport(v,false) end
    if not job.restore or isClient() and not v:isLocalPhysicSim() then
        T.pending[v]=nil;T.reset(v);return true
    end
    v:setPhysicsActive(true)
    if job.nextAt and getTimestampMs()<job.nextAt then return false end
    local current=v:getLinearVelocity(Vector3f.new());local delta=M.sub(job.velocity,M.v(current:x(),current:y(),current:z()))
    if M.length(delta)>1 then
        -- Stock Lua impulses have a per-application bound; resume fast aircraft
        -- over multiple physics steps rather than silently clipping their speed.
        VSC.Physics.restoreMomentum(v,{velocity=M.v(current:x(),current:y(),current:z()),mass=v:getMass()},M.limit(delta,400),VSC.Registry.get(v))
        job.nextAt=getTimestampMs()+20
        return false
    end
    T.pending[v]=nil
    T.reset(v)
    return true
end
function T.clear()
    for v,job in pairs(T.pending) do
        if VSCHoldAircraftTeleport then VSCHoldAircraftTeleport(v,false) end
        if not v:isRemovedFromWorld() and job.restore and (not isClient() or v:isLocalPhysicSim()) then v:setPhysicsActive(true) end
    end
    T.pending=setmetatable({},{__mode="k"});T.seen=setmetatable({},{__mode="k"})
end
return T
