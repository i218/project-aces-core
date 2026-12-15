require "VSC/MassAdapter"
require "VSC/Registry"
require "VSC/Protocol"
require "VSC/Parking"
require "VSC/Motion"
require "VSC/FlightPersistence"
if not isServer() then return end
local leases={}
local motion={}
local motionEpoch=0
local function now() return assert(VSC.Math.number(getTimestampMs())) end
local function clearLease(id,state)
    leases[id]=nil
    motion[id]=nil
    VSC.EnginePower.records[state.vehicle]=nil
end
local function command(module,command,player,args)
    if module~="VSC" or not player or player:isDead() then return end
    if command=="motion" then
        if type(args)~="table" or args.version~=1 or not VSC.Motion.valid(args.targets)
            or not VSC.Math.finite(args.sequence) or args.sequence<0 or args.sequence~=math.floor(args.sequence) then return end
        local v=player and player:getVehicle()
        if not v or v:getId()~=args.vehicleId or v:getDriver()~=player then return end
        local id=v:getId();local lease=leases[id];local at=now()
        local definition=VSC.Registry.get(v)
        if not lease or lease.owner~=player or lease.vehicle~=v or not lease.enabled or at>=lease.expires
            or not definition or not definition.motion then return end
        local previous=motion[id]
        if previous and previous.owner==player and (args.sequence<=previous.sequence or at-previous.at<150) then return end
        local epoch=previous and previous.owner==player and previous.epoch
        if not epoch then motionEpoch=motionEpoch+1;epoch=motionEpoch end
        motion[id]={owner=player,sequence=args.sequence,epoch=epoch,at=at}
        VSC.EnginePower.accept(v,player,lease.bench and {} or args.targets,at,definition)
        sendServerCommand("VSC","motion",{version=1,vehicleId=id,sequence=args.sequence,epoch=epoch,targets=args.targets})
        return
    end
    if command~="lease" and command~="parking" then return end
    local vehicle=player and player:getVehicle()
    if not vehicle then return end
    local id=vehicle:getId()
    local previous=leases[id]
    local sameLease=previous and previous.owner==player and previous.vehicle==vehicle
    local at=now()
    if command=="parking" then
        if not sameLease or not previous.enabled or at>=previous.expires
            or type(args)~="table" or type(args.parking)~="boolean"
            or not VSC.Math.finite(args.sequence) or args.sequence<=previous.sequence then return end
    end
    -- Parking transitions must persist immediately even just after a lease renewal.
    local rateState=previous
    if command=="parking" then rateState=nil end
    local state=VSC.Protocol.authorize(player,args,rateState,at)
    if not state then return end
    if previous and not sameLease then clearLease(id,previous) end
    leases[id]=state
    if not state.enabled or state.bench then VSC.EnginePower.records[vehicle]=nil end
    if sameLease and args.parking~=nil then VSC.Parking.set(vehicle,args.parking) end
    local data=vehicle:getModData()
    data.VSC={schema=1,prototype=true,lastBench=state.bench}
    local checkpoint
    if command=="lease" and state.enabled and not state.bench and VSC.FlightPersistence then
        local d=VSC.Registry.get(vehicle)
        if d then
            if not sameLease then checkpoint=VSC.FlightPersistence.reconnect(vehicle,d,player) end
            if args.flight~=nil then VSC.FlightPersistence.accept(vehicle,d,args.flight,at,player) end
        end
    end
    sendServerCommand(player,"VSC","lease",{version=1,vehicleId=id,sequence=state.sequence,
        enabled=state.enabled,bench=state.bench,parking=VSC.Parking.get(vehicle),leaseMs=VSC.Protocol.leaseMs,flight=checkpoint})
end
Events.OnClientCommand.Add(command)
Events.OnTick.Add(function()
    local time=now()
    for id,state in pairs(leases) do
        if time>=state.expires or state.owner:isDead()
            or state.owner:getVehicle()~=state.vehicle or state.vehicle:getDriver()~=state.owner then
            clearLease(id,state)
        end
    end
end)
print("[VSC] Prototype authority loaded; physical movement uses PZ's authorized pilot client.")
-- This controls cooperative clients, not a replacement for PZ movement anti-cheat.
-- BaseVehicle discards this impulse queue on dedicated, so no server flight fallback is claimed.
