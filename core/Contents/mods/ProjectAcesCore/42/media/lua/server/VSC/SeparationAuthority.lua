require "VSC/Separations"
Events.OnClientCommand.Add(function(module,command,player,args)
 if module~='VSCSeparations' or type(args)~='table' or not player then return end
 local vehicle=player:getVehicle()
 if command=='release'and type(args.vehicle)=='number'then vehicle=getVehicleById(args.vehicle)end
 local systems=VSC.AircraftSystems.get(vehicle);local service=systems and systems.separations
 if not service then return end
 if command=='eject' then service.eject(player)elseif command=='release' then service.release(vehicle,player,args.scope,args.item)end
end)
