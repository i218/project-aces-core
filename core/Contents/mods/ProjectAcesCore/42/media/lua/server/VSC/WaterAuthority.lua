require "VSC/Water"
require "VSC/WaterEngine"
require "VSC/Registry"
if not isServer() then return end
local last=setmetatable({},{__mode="k"})
Events.OnClientCommand.Add(function(module,command,player,args)
    if module~="VSCWater" or command~="impact" or type(args)~="table" or not VSC.Math.finite(args.sink) or args.sink<0 or args.sink>300 then return end
    local v=player and player:getVehicle();local d=VSC.Registry.get(v)
    if not d or v:getId()~=args.vehicleId or v:getDriver()~=player then return end
    if d.water and d.water.enginePoints and (not VSC.Math.finite(args.engineClearance)
        or args.engineClearance> -(d.water.floodDepth or .12) or args.engineClearance< -32)then return end
    local p=v:getWorldPos(0,0,0,Vector3f.new());local height=VSC.Math.number(p:z())*d.physics.heightScale
    if height>(d.water and d.water.contactRange or 4) or height< -32 or not VSC.Water.nearSquare(getCell(),v,d) then return end
    local now=getTimestampMs();if last[v] and now-last[v]<800 then return end;last[v]=now
    VSC.Water.hit(v,args.sink,VSC.FlightTuning.resolve(d,"WaterMode"))
end)
