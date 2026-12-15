if isClient() then return end
require "VSC/MechanicsService"
Events.OnClientCommand.Add(function(module,command,player,args)
    if module=='VSCMechanics' then VSC.MechanicsService.run(command,player,args) end
end)
