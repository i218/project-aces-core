require 'VSC/AircraftSystems'
require 'VSC/DetachedBodies'
VSC.SeatAccess={}
local A=VSC.SeatAccess
function A.detached(vehicle)
    if not vehicle then return false end
    if VSC.DetachedBodies.profile(vehicle) then return true end
    -- Native body/occupant can arrive before its optional pack profile.
    local part=vehicle.getPartById and vehicle:getPartById('VSCBody')
    return part and part.getModData and part:getModData().VSCDetached~=nil or false
end
function A.external(person)
    local vehicle=person and person:getVehicle()
    if A.detached(vehicle) then return true end
    local systems=VSC.AircraftSystems.get(vehicle)
    return systems and systems.pods and systems.pods.spec(vehicle:getSeat(person))~=nil or false
end
function A.cockpit(person)
    local vehicle=person and person:getVehicle()
    return vehicle and not A.external(person) and VSC.AircraftSystems.get(vehicle)
        and vehicle:getDriver()==person and vehicle or nil
end
return A
