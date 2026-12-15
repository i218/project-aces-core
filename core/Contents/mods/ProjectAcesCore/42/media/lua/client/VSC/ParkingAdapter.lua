require "VSC/AircraftIndex"
require "VSC/CoreEvents"
require "VSC/Parking"
require "VSC/PhysicsAdapter"
local function tick()
    if not getCell then return end
    local cell=getCell();if not cell then return end
    for _,vehicle in ipairs(VSC.AircraftScan.list(true)) do
        local definition=VSC.Registry.get(vehicle)
        if definition and (not isClient() or vehicle:isLocalPhysicSim()) then
            local enabled=VSC.Parking.get(vehicle)
            local runtime=VSC.Runtime
            if runtime and runtime.parkingReady and runtime.vehicleId==vehicle:getId() and vehicle:getDriver()==getPlayer() then
                enabled=runtime.parkingBrake==true and not runtime.bench
            end
            local body=enabled and VSC.Physics.read(vehicle,nil,0.01,definition,true) or nil
            VSC.Parking.native(vehicle,body,enabled)
        end
    end
end
VSC.ParkingAdapter={update=tick}
local lastError
VSC.CoreEvents.add("OnTick","VSC/ParkingAdapter",function()
    local ok,err=pcall(tick)
    if not ok and tostring(err)~=lastError then lastError=tostring(err);print("[VSC] parking adapter: "..lastError) end
end)
