require "VSC/CoreEvents"
require "VSC/RetractableGear"
require "VSC/Registry"
if isClient() then return end
local G=VSC.RetractableGear
Events.OnClientCommand.Add(function(module,command,player,args)
    if module~="VSC" or command~="gear" or type(args)~="table" or type(args.down)~="boolean" then return end
    local v=player and player:getVehicle();local d=VSC.Registry.get(v)
    if not d or not d.retraction or v:getId()~=args.vehicleId or v:getDriver()~=player then return end
    -- Absolute selection is idempotent; never discard the final switch position.
    G.request(v,d,args.down)
end)
local sent=setmetatable({}, {__mode="k"})
VSC.CoreEvents.add("OnTick","VSC/RetractableGearAuthority",function()
    local cell=getCell();if not cell then return end
    if isGamePaused and isGamePaused() then return end
    local dt=VSC.Math.number(getGameTime():getRealworldSecondsSinceLastUpdate()) or 0
    if dt<=0 then return end
    local it=cell:getVehicles():iterator()
    while it:hasNext() do
        local v=it:next();local d=VSC.Registry.get(v)
        if d and d.retraction then
            local s,part=G.data(v,d)
            local position=s and G.position(v,d)
            if s and ((s.down and position<1) or (not s.down and position>0)) then
                local p=G.advance(position,s.down,dt,d.retraction.seconds)
                if p~=s.position then
                    s.position=p
                    local at=getTimestampMs()
                    if not sent[v] or at-sent[v]>=150 or p==0 or p==1 then v:transmitPartModData(part);sent[v]=at end
                end
            end
        end
    end
end)
