require "VSC/AircraftIndex"
require "VSC/Mass"
VSC.MassAdapter={records={}}
local A=VSC.MassAdapter
function A.scan()
    local cell=getCell();if not cell then return end
    local seen={}
    for _,vehicle in ipairs(VSC.AircraftScan.list(true)) do
        local d=VSC.Registry.get(vehicle)
        if d and d.mass then
            local id=vehicle:getId();seen[id]=true
            local ok,result=pcall(VSC.Mass.sync,vehicle)
            local record=A.records[id]
            if not record or record.vehicle~=vehicle then record={vehicle=vehicle};A.records[id]=record end
            if not ok then
                if record.error~=tostring(result) then record.error=tostring(result);print("[VSC] mass adapter: "..record.error) end
            elseif result and record.mass~=result.totalKg then
                record.error=nil;record.mass=result.totalKg
                print(string.format("[VSC] mass id=%s total=%.0f empty=%.0f fuel=%s/%.0f fill=%.1f%% payload=%.0f modifications=%.0f partsDelta=%.1f cargo=%.1f overweight=%s",
                    tostring(id),result.totalKg,result.emptyKg,result.fuelPreset,result.fuelKg,100*result.fuelFraction,result.payloadKg,
                    result.modificationsKg,result.nativePartsDeltaKg,result.cargoKg,tostring(result.overweight)))
            end
        end
    end
    for id in pairs(A.records) do if not seen[id] then VSC.Mass.invalidateNative(A.records[id].vehicle);A.records[id]=nil end end
end
Events.OnTick.Add(A.scan)
Events.OnGameStart.Add(function() A.records={} end)
