require "VSC/Registry"
VSC.ViewpointAdapter={ready=false}
local A=VSC.ViewpointAdapter
function A.register()
    if not VSCRegisterAircraftRender then
        print("[VSC] aircraft render bridge missing; approve Aces Core - Java Bridge in ZombieBuddy and restart")
        return
    end
    if VSCClearAircraftEmissive then VSCClearAircraftEmissive() end
    if VSCClearAircraftTransparent then VSCClearAircraftTransparent() end
    for _,body in pairs(VSC.DetachedBodies and VSC.DetachedBodies.profiles or {})do
        local ok,err=pcall(function()
            for _,texture in ipairs(body.transparentTextures or {})do if VSCRegisterAircraftTransparent then VSCRegisterAircraftTransparent(texture)end end
        end)
        if not ok then print("[VSC] detached material profile "..tostring(body.script).." unavailable: "..tostring(err))end
    end
    for _,d in pairs(VSC.Registry.vehicles) do
        local ok,err=pcall(function()
        for _,texture in ipairs(d.instrumentTextures or {}) do
            if VSCRegisterAircraftInstrument then VSCRegisterAircraftInstrument(texture)
            elseif VSCRegisterAircraftEmissive then VSCRegisterAircraftEmissive(texture) end
            if VSCRegisterAircraftTransparent then VSCRegisterAircraftTransparent(texture) end
        end
        for _,texture in ipairs(d.effects and d.effects.textures or {}) do
            if VSCRegisterAircraftTransparent then VSCRegisterAircraftTransparent(texture) end
            if VSCRegisterAircraftEmissive then VSCRegisterAircraftEmissive(texture) end
        end
        for _,texture in ipairs(d.transparentTextures or {}) do
            if VSCRegisterAircraftTransparent then VSCRegisterAircraftTransparent(texture) end
        end
        if VSCRegisterAircraftWalkSurface and d.walkSurfaces then
            VSCRegisterAircraftWalkSurface(d.script,d.walkSurfaces.triangles,d.walkSurfaces.noStep)
        end
        local eye=d.cockpit and d.cockpit.eye
        if eye then VSCRegisterAircraftRender(d.script,eye.x,eye.y,eye.z,d.cockpit.renderRadius or 7.5) end
        if VSCRegisterAircraftLandingLight then
            for part,point in pairs(d.landingLights or {}) do VSCRegisterAircraftLandingLight(d.script,part,point.x,point.y,point.z) end
        end
        if VSCRegisterAircraftEmissive and d.navigationLights then
            for _,light in ipairs(d.navigationLights.lights) do VSCRegisterAircraftEmissive(light.glowTexture) end
        end
        if VSCRegisterAircraftEmissive and d.formationLights then
            for _,light in ipairs(d.formationLights.lights) do VSCRegisterAircraftEmissive(light.glowTexture) end
        end
        end)
        if not ok then print("[VSC] render profile "..tostring(d.script).." unavailable: "..tostring(err)) end
    end
    A.ready=true
    print("[VSC] aircraft render profiles registered; fixed cockpit eye and aircraft-sized chase camera")
end
Events.OnGameStart.Add(A.register)
