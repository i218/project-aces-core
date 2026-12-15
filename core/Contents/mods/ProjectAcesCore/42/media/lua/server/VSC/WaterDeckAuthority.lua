require "VSC/WaterDeck"
require "VSC/CoreEvents"
local nextScan=0
VSC.CoreEvents.add("OnTick","VSC/WaterEngineGuard",function()
    if isClient() or isGamePaused and isGamePaused() then return end
    local cell=getCell();if not cell then return end
    local it=cell:getVehicles():iterator()
    while it:hasNext() do local v=it:next();if VSC.Registry.get(v) then VSC.WaterState.guard(v) end end
    local now=getTimestampMs();if now<nextScan then return end;nextScan=now+1000
    VSC.WaterDeck.tick()
end)
