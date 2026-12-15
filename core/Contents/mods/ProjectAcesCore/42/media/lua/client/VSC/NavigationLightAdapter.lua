require "VSC/AircraftIndex"
require "VSC/NavigationLights"
require "VSC/FormationLights"
require "VSC/Registry"
local N=VSC.NavigationLights
VSC.NavigationLightAdapter={records={},formations={}}
local A=VSC.NavigationLightAdapter
local function remove(entry)
    if entry.light then entry.cell:removeLamppost(entry.light);entry.light=nil end
end
function A.clear(record)
    for _,entry in ipairs(record.entries) do remove(entry) end
end
function A.step(v,d,cell,formation)
    local records=formation and A.formations or A.records
    local record=records[v]
    if not record then record={entries={},temp=Vector3f.new()};records[v]=record end
    local active=formation and VSC.FormationLights.enabled(v,d) or not formation and N.enabled(v,d)
    for i,spec in ipairs((formation and d.formationLights or d.navigationLights).lights) do
        local entry=record.entries[i] or {};record.entries[i]=entry
        local part=v:getPartById(spec.part)
        if part and (entry.part~=part or entry.active~=active) then
            N.visual(part,active,spec)
            entry.part=part;entry.active=active
        end
        local point=active and spec.point and N.point(v,d,spec.point,record.temp)
        local x=point and math.floor(point.x);local y=point and math.floor(point.z)
        local z=point and math.floor(point.y/d.physics.heightScale)
        -- No requests for missing map data; the emissive lens still follows its native model.
        local loaded=point and cell:getGridSquare(x,y,z)~=nil
        if not loaded or entry.cell~=cell then remove(entry) end
        if loaded and (not entry.light or x~=entry.x or y~=entry.y or z~=entry.z) then
            local colour=spec.colour
            local light=IsoLightSource.new(x,y,z,colour.r,colour.g,colour.b,spec.radius)
            -- Install before removing the old point to avoid an intervening unlit frame.
            cell:addLamppost(light);remove(entry)
            entry.light=light;entry.cell=cell;entry.x=x;entry.y=y;entry.z=z
        end
    end
end
function A.tick()
    if isServer() then return end
    local cell=getCell();if not cell then A.reset();return end
    local seen={}
    for _,v in ipairs(VSC.AircraftScan.list(true)) do
        local d=VSC.Registry.get(v)
        if d and d.navigationLights then seen[v]=true;A.step(v,d,cell) end
        if d and d.formationLights then seen[v]=true;VSC.FormationLights.step(v,d);A.step(v,d,cell,true) end
    end
    for v,record in pairs(A.records) do if not seen[v] then A.clear(record);A.records[v]=nil end end
    for v,record in pairs(A.formations) do if not seen[v] then A.clear(record);A.formations[v]=nil end end
end
function A.reset() VSC.FormationLights.records=setmetatable({},{__mode="k"});for _,records in ipairs({A.records,A.formations})do for _,record in pairs(records) do A.clear(record) end end;A.records={};A.formations={} end
Events.OnTick.Add(function()
    local ok,err=pcall(A.tick)
    if not ok and A.error~=tostring(err) then A.error=tostring(err);print("[VSC] navigation lights: "..A.error) end
end)
Events.OnGameStart.Add(A.reset)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(A.reset) end
return A
