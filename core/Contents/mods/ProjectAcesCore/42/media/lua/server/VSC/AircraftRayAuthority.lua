require 'VSC/CoreEvents'

local lastEnabled
VSC.CoreEvents.add('OnTick', 'VSC/AircraftRayAuthority', function()
    if not isServer() or not VSCSetServerAircraftRayLoading then return end
    local options = SandboxVars and SandboxVars.VehicleSystemsCore
    local enabled = not options or options.RayLoading ~= false
    if enabled ~= lastEnabled then
        VSCSetServerAircraftRayLoading(enabled)
        lastEnabled = enabled
    end
end)
