require 'VSC/AircraftStorage'

Events.OnClientCommand.Add(function(module,command,player,args)
    if module~='VSCAircraftStorage' or command~='change' or type(args)~='table' then return end
    local id=args.id
    if type(id)~='number' or id<0 or id>32767 or id~=math.floor(id) then return end
    VSC.AircraftStorage.change(player,getVehicleById(id),args.action)
end)
