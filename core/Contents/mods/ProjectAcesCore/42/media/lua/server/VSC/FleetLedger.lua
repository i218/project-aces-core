require "VSC/Fleet"
require "VSC/WaterState"
require "VSC/CoreEvents"
if isClient() then return end
local last=-10000
VSC.CoreEvents.add('OnTick','VSC/FleetLedger',function()
    local at=getTimestampMs();if at>=last and at-last<1000 then return end;last=at
    local ok,err=pcall(function()
        VSC.Fleet.scan(VSC.WaterState.guard)
    end)
    if not ok then print("[VSC] fleet registry: "..tostring(err)) end
end)
