require "VSC/Math"
VSC.Protocol={version=1,leaseMs=1800,requestGapMs=150}
function VSC.Protocol.valid(args)
    return type(args)=="table" and args.version==1 and VSC.Math.finite(args.sequence)
        and args.sequence>=0 and args.sequence==math.floor(args.sequence)
        and type(args.enabled)=="boolean" and type(args.bench)=="boolean"
        and (args.parking==nil or type(args.parking)=="boolean")
        and VSC.Math.finite(args.vehicleId) and args.vehicleId==math.floor(args.vehicleId)
end
function VSC.Protocol.authorize(player,args,state,now)
    if not VSC.Protocol.valid(args) or not player or player:isDead() or not VSC.Math.finite(now) then return nil,"invalid request" end
    if args.bench and not (isDebugEnabled and isDebugEnabled()) then return nil,"laboratory requires debug" end
    local vehicle=player:getVehicle()
    if not vehicle or vehicle:getId()~=args.vehicleId or vehicle:getDriver()~=player
        or not VSC.Registry.get(vehicle) then return nil,"driver/vehicle mismatch" end
    if state and state.owner==player and state.vehicle==vehicle then
        if args.sequence<=state.sequence then return nil,"replayed sequence" end
        if now-state.lastRequest<VSC.Protocol.requestGapMs then return nil,"request rate" end
    end
    return {owner=player,vehicle=vehicle,sequence=args.sequence,lastRequest=now,
        enabled=args.enabled,bench=args.bench,expires=now+VSC.Protocol.leaseMs}
end
