require "VSC/NavigationLights"
require "VSC/FormationLights"
require "VSC/Registry"
if isClient() then return end
local N=VSC.NavigationLights
Events.OnClientCommand.Add(function(module,command,player,args)
    if module~="VSC" or (command~="navigationLights" and command~="formationLights") or type(args)~="table" or type(args.on)~="boolean" then return end
    local v=player and player:getVehicle();local d=VSC.Registry.get(v)
    local formation=command=="formationLights"
    if not d or not (formation and d.formationLights or not formation and d.navigationLights) or v:getId()~=args.vehicleId or v:getDriver()~=player then return end
    -- Absolute, idempotent state requests must not discard another circuit's
    -- change, or a final OFF immediately after ON. Setters avoid duplicate sync.
    if formation then VSC.FormationLights.set(v,d,args.on) else N.set(v,d,args.on) end
end)

if Events.EveryOneMinute then Events.EveryOneMinute.Add(function()
    local cell=getCell();if not cell then return end
    local it=cell:getVehicles():iterator()
    while it:hasNext() do local v=it:next();local d=VSC.Registry.get(v)
        if d and d.navigationLights then N.consume(v,d,1) end
        if d and d.formationLights then VSC.FormationLights.consume(v,d,1) end
    end
end) end
