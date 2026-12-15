-- Optional bridge: native headlights remain the baseline when it is absent.
local previous=setmetatable({}, {__mode="k"})
Events.OnTick.Add(function()
    if not VSCSetAircraftLightRest then return end
    local seen={};local cell=getCell();local it=cell and cell:getVehicles():iterator()
    while it and it:hasNext() do
        local v=it:next();local d=VSC.Registry.get(v)
        if d then
            if VSCSetAircraftLandingLightsDeployed then VSCSetAircraftLandingLightsDeployed(v,not d.retraction or VSC.RetractableGear.position(v,d)>.95)end
            seen[v]=true
            local r=VSC.RestAdapter and VSC.RestAdapter.records[v:getId()]
            local rest=r and r.vehicle==v and (r.sleeping or r.supportRest) or false
            if previous[v]~=rest then VSCSetAircraftLightRest(v,rest);previous[v]=rest end
        end
    end
    for v in pairs(previous) do if not seen[v] then VSCSetAircraftLightRest(v,false);previous[v]=nil end end
end)
Events.OnGameStart.Add(function() for v in pairs(previous) do VSCSetAircraftLightRest(v,false) end;previous=setmetatable({}, {__mode="k"}) end)
