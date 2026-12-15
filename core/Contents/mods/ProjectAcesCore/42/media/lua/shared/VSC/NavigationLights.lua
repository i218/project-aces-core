require "VSC/ModelVisibility"
require "VSC/Math"
VSC.NavigationLights={}
local N=VSC.NavigationLights
function N.state(v,d)
    local part=d and d.navigationLights and v and v:getPartById(d.navigationLights.statePart)
    local data=part and part:getModData()
    return data and data.VSCNavigationLights,part
end
function N.selected(v,d)
    local state=N.state(v,d)
    return type(state)=="table" and state.on==true or false
end
function N.enabled(v,d) return N.selected(v,d) and v:getBatteryCharge()>0 end
function N.set(v,d,on)
    if type(on)~="boolean" then return false end
    local _,part=N.state(v,d);if not part then return false end
    if N.selected(v,d)==on then return true end
    part:getModData().VSCNavigationLights={on=on}
    v:transmitPartModData(part)
    return true
end
-- Physical metres, including roll/pitch. No heading-only or logical-floor projection.
function N.point(v,d,p,temp)
    local M=VSC.Math
    local value=v:getWorldPos(0,0,0,temp)
    local origin=M.v(value:x(),value:z()*d.physics.heightScale,value:y())
    if isClient and isClient() and v.isLocalPhysicSim and not v:isLocalPhysicSim() then
        origin.x=v:getX();origin.z=v:getY()
    end
    value=v:getForwardVector(temp);local forward=M.unit(M.v(value:x(),value:y(),value:z()))
    value=v:getUpVector(temp);local up=M.unit(M.v(value:x(),value:y(),value:z()))
    local right=M.unit(M.cross(up,forward));up=M.unit(M.cross(forward,right))
    return M.add(origin,M.add(M.scale(right,p.x),M.add(M.scale(up,p.y),M.scale(forward,p.z))))
end
-- Packs may switch the same exact surface between opaque and emissive
-- materials. Never draw both coplanar copies when replaceLens is requested.
function N.visual(part,active,light)
    VSC.ModelVisibility.set(part,"lens",not (active and light and light.replaceLens==true))
    VSC.ModelVisibility.set(part,"glow",active)
end
function N.init(v,part)
    local d=VSC.Registry and VSC.Registry.get(v)
    local spec
    for _,light in ipairs(d and d.navigationLights and d.navigationLights.lights or {}) do
        if v:getPartById(light.part)==part then spec=light;break end
    end
    N.visual(part,d and N.enabled(v,d) or false,spec)
end
-- setScript clears the native model list without replaying part init callbacks.
function N.restore(v,d)
    if not d.navigationLights then return end
    for _,light in ipairs(d.navigationLights.lights) do
        local part=v:getPartById(light.part)
        if part then N.visual(part,N.enabled(v,d),light) end
    end
end
function N.consume(v,d,minutes)
    if isClient() or not N.enabled(v,d) or v:isEngineRunning() or not VSC.Math.finite(minutes) or minutes<=0 then return end
    VehicleUtils.chargeBattery(v,-(d.navigationLights.batteryDrainPerMinute or .00001)*math.min(minutes,5))
end
return N
