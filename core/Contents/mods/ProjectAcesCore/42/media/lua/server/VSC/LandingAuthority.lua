require "VSC/CoreEvents"
require "VSC/Landing"
require "VSC/Registry"
if isClient() then return end
local records={};local last
local function tick()
    local at=getTimestampMs();local dt=last and (at-last)/1000 or 0;last=at
    if dt<=0 then return end
    local cell=getCell();if not cell then records={};return end
    local seen={};local it=cell:getVehicles():iterator()
    while it:hasNext() do
        local v=it:next();local d=VSC.Registry.get(v)
        if d and d.gear and d.gear.landing then
            seen[v]=true
            local r=records[v] or {};local sample=VSC.Landing.sample(v,d,r.sample,dt)
            local state,hits=VSC.Landing.step(r.state,sample,d,dt)
            VSC.Landing.apply(v,hits);records[v]={state=state,sample=sample}
        end
    end
    for v in pairs(records) do if not seen[v] then records[v]=nil end end
end
VSC.CoreEvents.add("OnTick","VSC/LandingAuthority",function() local ok,err=pcall(tick);if not ok then if VSC.Landing.error~=tostring(err) then VSC.Landing.error=tostring(err);print("[VSC] landing authority: "..VSC.Landing.error) end end end)
Events.OnGameStart.Add(function() records={};last=nil end)
