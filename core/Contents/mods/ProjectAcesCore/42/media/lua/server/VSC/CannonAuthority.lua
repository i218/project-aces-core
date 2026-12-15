require "VSC/Weapons/Cannon"
require "VSC/CannonDamage"
local C=VSC.Cannon
Events.OnClientCommand.Add(function(module,command,player,args)
 if module~='VSCCannon'or command~='trigger'or not player or type(args)~='table'or type(args.on)~='boolean'then return end
 -- No client-supplied position, target, damage or ammunition is accepted.
 C.trigger(player,args.on)
end)
Events.OnTick.Add(C.tick)
Events.OnGameStart.Add(C.reset)
if Events.OnServerStarted then Events.OnServerStarted.Add(C.reset)end
