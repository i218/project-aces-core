require "VSC/Fleet"
if not isServer() then return end
VSC.Fleet.onReport=function(player,report)sendServerCommand(player,"VSCFleet","result",report)end
Events.OnClientCommand.Add(function(module,command,player,args)
    if module~="VSCFleet" or command~="run" or type(args)~="table" or not VSC.Fleet.allowed(player,args.action) then return end
    local report=VSC.Fleet.submit(player,args.action)
    sendServerCommand(player,"VSCFleet","result",report)
end)
