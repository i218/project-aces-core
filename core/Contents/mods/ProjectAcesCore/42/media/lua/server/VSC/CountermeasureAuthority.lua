require "VSC/Countermeasures"
require "VSC/CountermeasureBodies"
Events.OnClientCommand.Add(function(module,command,player,args)
 if module=='VSCCountermeasures' and command=='release' and player and type(args)=='table' then
  local v=player:getVehicle();local service=VSC.Countermeasures.service(v)
  if service then service.release(player) end
 end
end)
