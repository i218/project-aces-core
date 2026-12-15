require "VSC/Math"
require "VSC/NavigationLights"
require "VSC/FormationLights"
VSC.PrivateContactScript={slots={},internal={}}
local S=VSC.PrivateContactScript
function S.prepare(owned,source)
    local bodies=source:getLoadedScriptBodies();local name=source:getName()
    owned:InitLoadPP(name);owned:resetLoadedScriptBodies()
    for i=0,bodies:size()-1,2 do
        owned:addLoadedScriptBody(bodies:get(i),bodies:get(i+1))
        owned:Load(name,bodies:get(i+1))
    end
    owned:Loaded()
    -- Runtime additions (e.g. snow shells) are not in loadedScriptBodies.
    -- Copy native parts AFTER Loaded: their model offsets are already scaled.
    -- Native makeCopy isolates mutable models/tables from the canonical script.
    owned:copyPartsFrom(source,"*")
    if owned:getPartCount()~=source:getPartCount() or owned:getWheelCount()~=source:getWheelCount() then
        return nil,"private script does not match canonical parts/wheels (source="..source:getPartCount().."/"..source:getWheelCount()..", private="..owned:getPartCount().."/"..owned:getWheelCount()..")"
    end
    for i=0,source:getPartCount()-1 do
        if owned:getPart(i):getId()~=source:getPart(i):getId() then return nil,"private script part order mismatch at "..i end
    end
    return true
end
local function restoreVisuals(vehicle,d)
    if isServer() then return end
    if d.restoreVisuals then d.restoreVisuals(vehicle) end
    VSC.NavigationLights.restore(vehicle,d)
    VSC.FormationLights.restore(vehicle,d)
    -- Native setScript also replaced the script-part objects held by animation.
    if VSC.MotionAdapter then
        local id=vehicle:getId()
        VSC.MotionAdapter.records[id]=nil;VSC.MotionAdapter.failed[id]=nil
    end
end
-- Production uses only exposed B42 methods. No reflection, debug mode, Java agent or registry replacement.
function S.install(vehicle,d)
    local c=d.contacts;local source=getScriptManager():getVehicle(d.script)
    if not source then return nil,"canonical script missing" end
    local bodies=source:getLoadedScriptBodies()
    if bodies:size()<2 then return nil,"canonical script bodies unavailable" end
    local bank=S.slots[d.script] or {};S.slots[d.script]=bank
    local index
    for i=1,c.poolSize do if not bank[i] then index=i;break end end
    if not index then return nil,"private contact script pool exhausted ("..c.poolSize..")" end
    local alias=c.poolPrefix..string.format("%03d",index)
    local owned=getScriptManager():getVehicle(alias)
    if not owned or owned==source then return nil,"private contact slot unavailable: "..alias end
    -- Each pool entry is leased by one loaded aircraft only. Canonical network/save names stay unchanged.
    S.internal[owned]=true
    -- Complete PZ's scale, seat references and mechanic item-type resolution before attachment.
    -- On clients Loaded also registers the identical, positive canonical Bullet prototype;
    -- existing bodies/controllers are untouched. Never register negative scan extents.
    local prepared,why=S.prepare(owned,source)
    if not prepared then return nil,why end
    local ext=source:getExtents()
    local record={vehicle=vehicle,source=source,owned=owned,alias=alias,slot=index,canonical=d.script,definition=d,
        full={VSC.Math.number(ext:x()),VSC.Math.number(ext:y()),VSC.Math.number(ext:z())},clear=false}
    bank[index]=record
    local ok,err=pcall(function()
        -- Runtime script replay creates fresh Skin objects after startup's global
        -- texture pass. Resolve their actual cached textures before attachment;
        -- otherwise the body loses its atlas and shadow falls back to a car.
        -- Static Java method is already exposed on BaseVehicle in vanilla B42.
        if not isServer() then BaseVehicle.LoadVehicleTextures(owned) end
        vehicle:setScript(alias)
        restoreVisuals(vehicle,d)
        if vehicle:getScript()~=owned or vehicle:getScriptName()~=d.script then error("private script identity mismatch") end
    end)
    if not ok then
        pcall(function()
            vehicle:setScript(d.script)
            restoreVisuals(vehicle,d)
        end);bank[index]=nil
        return nil,tostring(err)
    end
    return record
end
function S.set(record,clear)
    if record.clear==clear then return false end
    -- Stock tree probes use radius 2: -3 extents still hit near the inverted
    -- rectangle's corner. -6 also empties those probes (verified natively).
    local e=record.owned:getExtents();local f=record.full
    e:set(clear and -6 or f[1],f[2],clear and -6 or f[3])
    record.clear=clear
    -- PZ scales spotlight offsets by extents. Compensate in this aircraft's private part table.
    for i=0,record.vehicle:getPartCount()-1 do
        local part=record.vehicle:getPartByIndex(i);local h=part:getTable("headlight")
        if h then
            record.lights=record.lights or {}
            local original=record.lights[part:getId()]
            if not original then original={x=h.xOffset or .5,y=h.yOffset or 2};record.lights[part:getId()]=original end
            h.xOffset=clear and original.x*f[1]/-6 or original.x
            h.yOffset=clear and original.y*f[3]/-6 or original.y
            local light=part:getLight();local active=light and light:getActive() or false
            local x=tonumber(h.xOffset)
            if part:getId()=="HeadlightRight" then x=-x end
            part:createSpotLight(x,tonumber(h.yOffset),tonumber(h.distance) or 36,
                tonumber(h.intensity) or .75,tonumber(h.dot) or .75,0)
            part:setLightActive(active)
        end
    end
    return true
end
function S.release(record)
    S.set(record,false)
    if record.vehicle:getScript()==record.owned then
        record.vehicle:setScript(record.canonical)
        local d=record.definition
        restoreVisuals(record.vehicle,d)
    end
    local bank=S.slots[record.canonical]
    if bank and bank[record.slot]==record then bank[record.slot]=nil end
end
-- Alias keys stay available for leases; consumers must not offer them as spawn choices.
function S.isInternalName(name)
    if type(name)~="string" then return false end
    for _,d in pairs(VSC.Registry.vehicles) do
        if d.contacts and name:sub(1,#d.contacts.poolPrefix)==d.contacts.poolPrefix then return true end
    end
    return false
end
return S
