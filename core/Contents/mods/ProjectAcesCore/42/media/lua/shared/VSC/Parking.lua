require "VSC/Registry"
require "VSC/Simulation/Ground"
VSC.Parking={nativeForce=200}
local P=VSC.Parking
function P.get(vehicle)
    local part=vehicle:getPartById("BrakeFrontLeft")
    return part and part:getModData().VSCParkingBrake==true or false
end
function P.set(vehicle,enabled)
    local part=vehicle:getPartById("BrakeFrontLeft")
    if not part then return end
    local data=part:getModData()
    if data.VSCParkingBrake==(enabled==true) then return end
    data.VSCParkingBrake=enabled==true
    vehicle:transmitPartModData(part)
end
function P.native(vehicle,body,enabled)
    -- Per-instance force, never alter the shared aircraft script or freeze its body.
    vehicle:setBrakingForce(enabled and body.fullContact==true and P.nativeForce*math.max(1,(body.mass or 1000)/1000) or 0)
    if enabled and body.fullContact==true then vehicle:setForceBrake() end
end
