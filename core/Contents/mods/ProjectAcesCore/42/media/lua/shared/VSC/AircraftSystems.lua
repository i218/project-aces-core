VSC=VSC or {};VSC.AircraftSystems={profiles={}}
local S=VSC.AircraftSystems
function S.bind(script,key,service)
    assert(type(script)=='string' and type(key)=='string' and type(service)=='table','invalid system registration')
    local p=S.profiles[script] or {};S.profiles[script]=p;assert(not p[key] or p[key]==service,'duplicate aircraft system');p[key]=service
    return service
end
function S.get(vehicle)return vehicle and S.profiles[vehicle:getScriptName()] end
return S
