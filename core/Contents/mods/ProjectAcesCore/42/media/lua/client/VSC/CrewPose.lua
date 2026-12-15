require "VSC/AircraftSystems"
VSC.CrewPose=VSC.CrewPose or {active=setmetatable({}, {__mode="k"})}
local C=VSC.CrewPose
function C.update(player)
    if not player then return end
    local v=player:getVehicle();local systems=VSC.AircraftSystems.get(v)
    local config=systems and systems.crewPose
    local detached=VSC.DetachedBodies and VSC.DetachedBodies.profile(v)
    if not config and detached and detached.kind=='seat' then config={seat=0,restingHands=true} end
    local enabled=config and config.restingHands==true and v:getSeat(player)==(config.seat or 0)
    if enabled then
        if not C.active[player] then player:setVariable("VSCSeatedRestingHands",true);C.active[player]=true end
    elseif C.active[player] then
        player:clearVariable("VSCSeatedRestingHands");C.active[player]=nil
    end
end
if not C.hooked then
    C.hooked=true
    Events.OnPlayerUpdate.Add(function(player)C.update(player)end)
end
