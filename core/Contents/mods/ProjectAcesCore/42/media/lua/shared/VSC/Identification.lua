require "VSC/Registry"
require "VSC/VehicleKeys"
-- Passive identification only. No target selection, hostility or weapon authority.
VSC.Identification={}
local I=VSC.Identification
function I.aircraft(v)
    return v and VSC.Registry.get(v) and not (VSC.DetachedBodies and VSC.DetachedBodies.profile(v))
end
function I.valid(code)
    return type(code)=="string" and #code<=64 and not code:find("[%z\1-\31\127]")
end
function I.allowed(player,v)
    return I.aircraft(v) and player and player:getVehicle()==v
        and (v:getDriver()==player or VSC.VehicleKeys.find(player,v)~=nil)
end
function I.code(v)
    local code=v and v:getModData().VSCIdentificationCode
    return I.valid(code) and code or ""
end
function I.set(player,code)
    if isClient() or not I.valid(code) then return false end
    local v=player and player:getVehicle()
    if not I.allowed(player,v) then return false end
    v:getModData().VSCIdentificationCode=code~="" and code or nil
    v:transmitModData()
    return true
end
function I.request(player,code)
    if not I.valid(code) then return false end
    local v=player and player:getVehicle()
    if not I.allowed(player,v) then return false end
    if isClient() then sendClientCommand(player,"VSCIdentification","set",{code=code});return true end
    return I.set(player,code)
end
function I.classify(observer,target)
    if not I.aircraft(observer) or not I.aircraft(target) then return nil end
    if observer==target then return "self" end
    local own,other=I.code(observer),I.code(target)
    if own=="" or other=="" then return "unknown" end
    return own==other and "friendly" or "unidentified"
end
function I.contacts(observer,limit)
    local result={}
    if not I.aircraft(observer) then return result end
    local cell=getCell();local vehicles=cell and cell:getVehicles()
    if not vehicles then return result end
    limit=math.max(1,math.min(64,tonumber(limit) or 16))
    -- Only streamed vehicles are known. No world polling, map reveals or retained references.
    local iterator=vehicles:iterator()
    while iterator:hasNext() do
        local v=iterator:next()
        if v~=observer and I.aircraft(v) then
            result[#result+1]={vehicle=v,id=v:getId(),code=I.code(v),relation=I.classify(observer,v)}
            if #result>=limit then break end
        end
    end
    return result
end
