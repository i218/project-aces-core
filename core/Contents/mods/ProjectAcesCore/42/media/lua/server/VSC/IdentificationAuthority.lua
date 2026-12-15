require "VSC/Identification"
if isClient() then return end
local requests=setmetatable({}, {__mode="k"})
Events.OnClientCommand.Add(function(module,command,player,args)
    if module~="VSCIdentification" or command~="set" or type(args)~="table" or not player then return end
    local now=getTimestampMs();local previous=requests[player]
    if previous and now>=previous and now-previous<500 then return end
    if VSC.Identification.set(player,args.code) then requests[player]=now end
end)
