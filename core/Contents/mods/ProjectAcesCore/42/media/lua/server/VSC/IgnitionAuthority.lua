require "VSC/Registry"
if not isServer() then return end
Events.OnClientCommand.Add(function(module,command,player,args)
    local keyRemoved=module=="vehicle" and command=="removeKeyFromIgnition"
    local stopRequested=module=="VSC" and command=="engineStop"
    if not keyRemoved and not stopRequested then return end
    local v=player and player:getVehicle()
    if not v or v:getDriver()~=player or not VSC.Registry.get(v) then return end
    if stopRequested and (type(args)~="table" or args.vehicleId~=v:getId()) then return end
    if v:isEngineRunning() or v:isEngineStarted() or v:isStarting() then v:shutOff() end
end)
