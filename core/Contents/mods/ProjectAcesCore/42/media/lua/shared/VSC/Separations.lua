require "VSC/DetachedAdapter"
require "VSC/AircraftSystems"
VSC.Separations={}
function VSC.Separations.new(config)
    config.types=config.types or {};config.stations=config.stations or {}
    local S={};local A,M=VSC.DetachedAdapter,VSC.Math
    local function point(profile)local c=profile.centre;return M.v(c[1],c[2],c[3])end
    function S.canEject(player)
        if not config.seat then return false end
        local v=player and player:getVehicle();local part=v and v:getPartById(config.seat.part)
        return v and v:getScriptName()==config.script and v:getDriver()==player and part and part:getInventoryItem()~=nil or false
    end
    function S.eject(player)
        if isClient() or not S.canEject(player) then return false end
        local v=player:getVehicle();local chair=v:getPartById(config.seat.part);local profile=config.profiles[config.seat.profile]
        local job,reason=A.prepare(v,chair,profile,point(profile),player,0);if not job then print('[VSC] ejection failed: '..tostring(reason));return false,reason end
        local canopy=config.canopy and v:getPartById(config.canopy.part)
        if canopy and canopy:getInventoryItem() then
            local p=config.profiles[config.canopy.profile]
            local glass=A.prepare(v,canopy,p,point(p),nil,nil,{impulse=config.canopy.impulse or 0})
            if not glass then A.cancel(job);return false end
            if not A.begin(glass) then A.cancel(glass);A.cancel(job);return false end
        end
        return A.begin(job)
    end
    function S.privileged(player)
        local level=player and player.getAccessLevel and player:getAccessLevel()or ''
        return level=='admin'or level=='moderator'or not isClient()and not isServer()and getDebug and getDebug()or false
    end
    local function resolve(station,item)
        local kind=item and item:getFullType();local legacy=kind and config.types[kind]
        local spec=legacy and (station.variant and legacy[station.variant]or legacy)
        return spec or station.types and station.types[kind]
    end
    function S.available(v)
        local rows={};if not v or v:getScriptName()~=config.script then return rows end
        for _,station in ipairs(config.stations)do
            local part=v:getPartById(station.part);local item=part and part:getInventoryItem();local spec=resolve(station,item)
            local profile=spec and config.profiles[spec.script]
            if item and profile and not part:getModData().VSCSeparation then rows[#rows+1]={part=part,item=item,profile=profile,station=station,scope=station.part}end
        end
        return rows
    end
    function S.allowed(v,player,part,near)
        if not player or player:isDead()or not v or v:isRemovedFromWorld()then return false end
        if S.privileged(player)then return true end
        if player:getVehicle()==v and v:getDriver()==player then return true end
        if player:getVehicle()or math.abs(v:getCurrentSpeedKmHour())>.5 then return false end
        return not near or v:isInArea(part:getArea(),player)
    end
    function S.release(v,player,scope,expected)
        if isClient() or not v or v:getScriptName()~=config.script or not player then return false,'aircraft required' end
        scope=scope or 'all';local jobs={};local available=S.available(v)
        for _,entry in ipairs(available)do
            local station=entry.station
            if scope=='all'or scope==entry.scope or scope==tostring(station.id)then
                if not S.allowed(v,player,entry.part,true)or expected and entry.item:getID()~=expected then
                    for _,job in ipairs(jobs)do A.cancel(job)end;return false,'release not allowed'
                end
                local job=A.prepare(v,entry.part,entry.profile,point(entry.profile),station.seat and v:getCharacter(station.seat),station.seat)
                if not job then for _,prior in ipairs(jobs)do A.cancel(prior)end;return false,'carrier preparation failed' end
                jobs[#jobs+1]=job
            end
        end
        if #jobs==0 then return false,'no releasable stores' end
        local count=0;for _,job in ipairs(jobs)do if A.begin(job)then count=count+1 else A.cancel(job)end end
        return count>0,count
    end
    function S.request(player)
        if not player then return false end
        if isClient()then sendClientCommand(player,'VSCSeparations','eject',{});return true end
        local ok,reason=S.eject(player)
        if not ok and player.Say then player:Say(getText('UI_VSC_EjectionUnavailable'))end
        return ok,reason
    end
    function S.requestRelease(player,scope,vehicle,expected)
        if not player then return false end
        if isClient()then sendClientCommand(player,'VSCSeparations','release',{scope=scope or 'all',vehicle=vehicle and vehicle:getId(),item=expected});return true end
        return S.release(vehicle or player:getVehicle(),player,scope,expected)
    end
    VSC.AircraftSystems.bind(config.script,'separations',S);return S
end
return VSC.Separations
