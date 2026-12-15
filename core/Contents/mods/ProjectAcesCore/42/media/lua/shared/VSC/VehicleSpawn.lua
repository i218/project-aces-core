require "VSC/Registry"

VSC.VehicleSpawn={}
local S=VSC.VehicleSpawn

function S.registered(script)
    return VSC.Registry.spawnScripts[script]==true
end

function S.list()
    local entries={}
    for script in pairs(VSC.Registry.spawnScripts) do entries[#entries+1]=script end
    table.sort(entries)
    return #entries>0 and table.concat(entries,", ") or "No Project Aces vehicles registered."
end

function S.spawn(script,x,y,z,direction)
    if isClient() then return nil,"Use /acesspawn on the server." end
    if not isServer() and not isDebugEnabled() then return nil,"Enable debug mode for local console spawning." end
    if not S.registered(script) then return nil,"Unknown Project Aces vehicle. Use VSC.VehicleSpawn.list()." end
    local finite=VSC.Math.finite
    if not finite(x) or not finite(y) or not finite(z) then return nil,"Supply x, y and z coordinates." end
    local facing=IsoDirections[direction or "N"]
    if not facing or direction=="Max" then return nil,"Unknown vehicle direction." end
    local square=getSquare(math.floor(x),math.floor(y),math.floor(z))
    if not square then return nil,"The destination square is not loaded." end
    local ok,vehicle=pcall(addVehicleDebug,script,facing,nil,square)
    if not ok then return nil,tostring(vehicle) end
    if not vehicle or vehicle:getId()<0 or vehicle:getSquare()~=square then return nil,"Vehicle placement failed." end
    return vehicle
end

return S
