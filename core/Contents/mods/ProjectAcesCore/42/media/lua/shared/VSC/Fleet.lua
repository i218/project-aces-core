require "VSC/Math"
require "VSC/Registry"
require "VSC/VehicleKeys"
VSC.Fleet={budget=8}
local F,M=VSC.Fleet,VSC.Math
function F.allowed(player,action)
    if action~="remove" and action~="recreate" and action~="anomalies" and action~="renewId" then return false end
    if not player then return false end
    if isServer and isServer() then
        if not player:isAccessLevel("admin") then return false end
        return action=="anomalies" or action=="renewId" or isDebugEnabled and isDebugEnabled()==true
    end
    return isDebugEnabled and isDebugEnabled()==true
end
function F.pose(v,d)
    local p=v:getWorldPos(0,0,0,Vector3f.new());local velocity=v:getLinearVelocity(Vector3f.new())
    local up=v:getUpVector(Vector3f.new());local forward=v:getForwardVector(Vector3f.new())
    return {x=M.number(p:x()),y=M.number(p:y()),height=M.number(p:z())*d.physics.heightScale,
        speed=M.length(M.v(M.number(velocity:x()),M.number(velocity:y()),M.number(velocity:z()))),up=M.number(up:y()),
        heading=math.atan2(M.number(forward:x()),M.number(forward:z()))}
end
function F.anomalous(v,p)
    return not v:getDriver() and (p.height<0 or p.speed<=.03 and p.height>10000)
end
function F.safe(v,p,d)
    if p.speed>.1 or p.up<.9 then return false end
    local floor=math.floor(p.height/d.physics.heightScale)
    local clearance=p.height-floor*d.physics.heightScale
    if clearance<.4 or clearance>d.physics.heightScale then return false end
    local cell=getCell();local s=cell and cell:getGridSquare(math.floor(p.x),math.floor(p.y),floor)
    if not s or not s:TreatAsSolidFloor() or s.isWaterSquare and s:isWaterSquare() then return false end
    if v.isEngineRunning and v:isEngineRunning() then return false end
    return true
end
local function occupants(v)
    local people={}
    for seat=0,v:getMaxPassengers()-1 do local p=v:getCharacter(seat);if p then people[#people+1]={player=p,seat=seat} end end
    return people
end
local function soft(fn)
    local ok,value=pcall(fn)
    return ok,value
end
local function transfer(old,new)
    local misses=0
    soft(function() new:getModData().VSCIdentificationCode=old:getModData().VSCIdentificationCode;new:transmitModData() end)
    for i=0,old:getPartCount()-1 do
        local source=old:getPartByIndex(i);local target=new:getPartById(source:getId())
        if target then
            local ok=soft(function()
                target:setInventoryItem(source:getInventoryItem());target:setCondition(source:getCondition())
                if source:isContainer() and source:getContainerCapacity()>0 then target:setContainerContentAmount(source:getContainerContentAmount(),false,true) end
                local md=source:getModData();local dest=target:getModData()
                -- Preserve pack-owned equipment/mass state, not vehicle-id/render/lease caches.
                for key,value in pairs(md) do if key~="VSCFlightState" and key~="VSC" then dest[key]=value end end
                new:transmitPartItem(target);new:transmitPartCondition(target);new:transmitPartModData(target)
            end)
            if not ok then misses=misses+1 end
            local from,to=source:getItemContainer(),target:getItemContainer()
            if from and to then
                local items=from:getItems();local list={};for j=0,items:size()-1 do list[#list+1]=items:get(j) end
                for _,item in ipairs(list) do
                    local moved=soft(function() from:Remove(item);to:AddItem(item) end)
                    if not moved then misses=misses+1;soft(function() from:AddItem(item) end) end
                end
            end
        end
    end
    soft(function() new:setSkinIndex(old:getSkinIndex());new:setColorHSV(old:getColorHue(),old:getColorSaturation(),old:getColorValue()) end)
    soft(function() new:updatePartStats();new:updateTotalMass() end)
    return misses
end
local function report() return {done=0,queued=0,skipped=0,failed=0,preservationMisses=0} end
local function integer(n)return M.finite(n) and n>=0 and n==math.floor(n) and n<9007199254740000 end
local function progress(request)
    local result=report()
    if request then
        for key,value in pairs(request.stats) do result[key]=value end
        result.queued=request.remaining;result.requestId=request.id;result.cutoff=request.cutoff;result.action=request.action
    end
    return result
end
function F.data()
    local data=ModData and ModData.getOrCreate("VSCFleetRegistry")
    if not data then F.memory=F.memory or {};data=F.memory end
    data.vehicles=data.vehicles or {};data.serial=integer(data.serial) and data.serial or 0
    data.requestSerial=integer(data.requestSerial) and data.requestSerial or 0
    if data.schema~=2 then
        local tokens={};for token in pairs(data.vehicles)do tokens[#tokens+1]=token end
        table.sort(tokens,function(a,b)
            local x=tonumber(tostring(a):match(":(%d+)$")) or math.huge
            local y=tonumber(tostring(b):match(":(%d+)$")) or math.huge
            return x==y and tostring(a)<tostring(b) or x<y
        end)
        local used={}
        for _,token in ipairs(tokens)do
            local entry=data.vehicles[token];local id=tonumber(tostring(token):match(":(%d+)$"))
            if not integer(id) or id==0 or used[id] then data.serial=data.serial+1;id=data.serial end
            entry.fleetId=id;used[id]=true;data.serial=math.max(data.serial,id)
        end
        -- Collapse old deferred jobs into the latest unambiguous request, without
        -- extending it to planes that the old command already skipped/finished.
        local latest,ambiguous
        for _,job in pairs(data.pending or {})do
            local at=M.number(job.requestedAt) or 0
            if not latest or at>latest.at then latest={at=at,action=job.action};ambiguous=false
            elseif at==latest.at and job.action~=latest.action then ambiguous=true end
        end
        if latest and not ambiguous and (latest.action=='remove' or latest.action=='recreate' or latest.action=='anomalies') then
            data.requestSerial=data.requestSerial+1
            local request={id=data.requestSerial,action=latest.action,cutoff=data.serial,requestedAt=latest.at,remaining=0,stats=report()}
            for token,entry in pairs(data.vehicles)do
                local job=data.pending[token]
                if job and job.action==latest.action and (M.number(job.requestedAt) or 0)==latest.at and not job.started then
                    request.remaining=request.remaining+1
                else entry.lastRequest=request.id;entry.status=job and job.started and 'uncertain' or 'skipped' end
            end
            if request.remaining>0 then data.request=request end
        end
        data.pending=nil;data.schema=2
    end
    return data
end
F.live=setmetatable({},{__mode="v"})
local function identify(v,data,oldToken)
    repeat data.serial=data.serial+1;assert(integer(data.serial),'fleet ID sequence exhausted') until not data.vehicles['A'..tostring(data.serial)]
    local token='A'..tostring(data.serial);local md=v:getModData()
    md.VSCFleetToken=token;md.VSCFleetId=data.serial
    if v.transmitModData then v:transmitModData() end
    return token,{fleetId=data.serial}
end
function F.remember(v)
    if v.isRemovedFromWorld and v:isRemovedFromWorld() then return end
    local d=VSC.Registry.get(v);if not d then return end
    local data=F.data();local md=v:getModData();local token=md.VSCFleetToken;local entry=data.vehicles[token]
    if type(token)~='string' or not entry or entry.script~=d.script or F.live[token] and F.live[token]~=v then token,entry=identify(v,data,token) end
    if md.VSCFleetId~=entry.fleetId then md.VSCFleetId=entry.fleetId;if v.transmitModData then v:transmitModData()end end
    local pose=F.pose(v,d)
    entry.id=v:getId();entry.script=d.script;entry.height=pose.height;entry.speed=pose.speed;entry.piloted=v:getDriver()~=nil
    data.vehicles[token]=entry;F.live[token]=v
    return token,entry
end
local function finish(request)
    local data=F.data()
    if data.request==request and request.remaining<=0 then data.lastRequest=progress(request);data.request=nil end
end
function F.renew(player)
    local result=report()
    if isClient and isClient() or not F.allowed(player,'renewId') then return result,'denied' end
    local v=player:getVehicle();local d=VSC.Registry.get(v)
    if not d or v.isRemovedFromWorld and v:isRemovedFromWorld() then return result,'no aircraft' end
    local data=F.data();local token=v:getModData().VSCFleetToken;local entry=data.vehicles[token];local request=data.request
    result.oldFleetId=entry and entry.fleetId
    if entry and request and entry.fleetId<=request.cutoff and entry.lastRequest~=request.id then request.remaining=request.remaining-1;request.stats.skipped=request.stats.skipped+1;finish(request) end
    if token then data.vehicles[token]=nil;F.live[token]=nil end
    local freshToken,fresh=identify(v,data)
    fresh.id=v:getId();fresh.script=d.script;fresh.height=entry and entry.height or 0;fresh.speed=entry and entry.speed or 0;fresh.piloted=v:getDriver()~=nil
    data.vehicles[freshToken]=fresh;F.live[freshToken]=v
    result.done=1;result.fleetId=fresh.fleetId
    return result
end
local function perform(v,action,result)
    local cell=getCell()
    local ok,err=pcall(function()
            local d=VSC.Registry.get(v);local p=F.pose(v,d);local people=occupants(v)
            if VSC.WaterDeck and VSC.WaterDeck.hasRiders(v,d) then result.skipped=result.skipped+1;return end
            if action=="anomalies" and not F.anomalous(v,p) or #people>0 and not F.safe(v,p,d) then result.skipped=result.skipped+1;return end
            local fresh
            local keys=action=="recreate" and VSC.VehicleKeys.capture(v)
            if action=="recreate" then
                local square=cell:getGridSquare(math.floor(p.x),math.floor(p.y),0)
                if not square then result.skipped=result.skipped+1;return end
                fresh=VSC.VehicleKeys.spawnReplacement(d.script,keys,function()
                    return addVehicleDebug(d.script,IsoDirections.N,v:getSkinIndex(),square)
                end)
                if not fresh then result.failed=result.failed+1;return end
                local identityOk=soft(function() VSC.VehicleKeys.identity(fresh,keys) end)
                if not identityOk then fresh:permanentlyRemove();result.failed=result.failed+1;return end
                soft(function() fresh:setX(p.x);fresh:setY(p.y);local floor=math.floor(p.height/d.physics.heightScale);fresh:setZ(floor);fresh:setDebugZ(p.height/d.physics.heightScale-floor);fresh:setAngles(0,math.deg(p.heading),0) end)
            end
            for _,person in ipairs(people) do
                if not v:exit(person.player) then
                    if fresh then fresh:permanentlyRemove() end
                    result.skipped=result.skipped+1;return
                end
            end
            if fresh then
                local copied,misses=soft(function() return transfer(v,fresh) end)
                result.preservationMisses=result.preservationMisses+(copied and misses or 1)
                local keysOk=soft(function() VSC.VehicleKeys.restore(fresh,keys);VSC.VehicleKeys.ensure(fresh) end)
                if not keysOk then result.preservationMisses=result.preservationMisses+1 end
            end
            if VSC.WaterDeck then VSC.WaterDeck.clear(v) end
            v:permanentlyRemove();result.done=result.done+1
            if fresh then F.remember(fresh);for _,person in ipairs(people) do soft(function() fresh:enter(person.seat,person.player) end) end end
    end)
    if not ok then result.failed=result.failed+1;print("[VSC] fleet operation: "..tostring(err)) end
end
local function attempt(token,v,request)
    local data=F.data();local entry=data.vehicles[token]
    if data.request~=request or not entry or entry.fleetId>request.cutoff or entry.lastRequest==request.id then return false end
    if v:getModData().VSCFleetToken~=token or entry.script~=tostring(v:getScriptName()) then return false end
    -- Persist acknowledgement BEFORE native destruction/spawn. An uncertain effect
    -- is never automatically replayed after a crash or another scan.
    entry.lastRequest=request.id;entry.status='started';request.remaining=request.remaining-1
    local result=report();perform(v,request.action,result)
    for key,value in pairs(result)do if key~='queued' then request.stats[key]=request.stats[key]+value end end
    if result.failed>0 then entry.status='uncertain'
    elseif result.skipped>0 then entry.status='skipped'
    else data.vehicles[token]=nil;F.live[token]=nil end
    finish(request);return true
end
local function loaded()
    local result={};local cell=getCell();if not cell then return result end
    local it=cell:getVehicles():iterator()
    while it:hasNext()do local v=it:next();if VSC.Registry.get(v) and not (v.isRemovedFromWorld and v:isRemovedFromWorld()) then result[#result+1]=v end end
    return result
end
function F.run(player,action,snapshot)
    if action=='renewId' then return F.renew(player) end
    if isClient and isClient() or not F.allowed(player,action) then return report(),'denied' end
    if not getCell() then return report(),'no cell' end
    local vehicles=snapshot or loaded();F.live=setmetatable({},{__mode='v'})
    for _,v in ipairs(vehicles)do F.remember(v)end
    local data=F.data();data.requestSerial=data.requestSerial+1
    local request={id=data.requestSerial,action=action,cutoff=data.serial,requestedAt=getTimestampMs(),remaining=0,stats=report()}
    data.request=request -- latest accepted command replaces ALL unfinished old work
    for _,entry in pairs(data.vehicles)do
        if action=='anomalies' and (entry.piloted or not (entry.height<0 or entry.speed<=.03 and entry.height>10000)) then
            entry.lastRequest=request.id;entry.status='skipped';request.stats.skipped=request.stats.skipped+1
        else request.remaining=request.remaining+1 end
    end
    local budget=F.budget
    for _,v in ipairs(vehicles)do
        if budget>0 and attempt(v:getModData().VSCFleetToken,v,request)then budget=budget-1 end
    end
    finish(request)
    local result=progress(request)
    print(string.format('[VSC] fleet %s through #%d: done=%d queued=%d skipped=%d failed=%d preservationMisses=%d',action,request.cutoff,result.done,result.queued,result.skipped,result.failed,result.preservationMisses))
    return result
end
function F.submit(player,action)
    if isClient and isClient() or not F.allowed(player,action) then return report(),'denied' end
    if action=='renewId' then return F.renew(player) end
    -- One transient inbox, processed by the EXISTING fleet ledger tick. Multiple
    -- clicks/players before that tick replace this slot, not add jobs or handlers.
    F.inbox={player=player,action=action}
    local result=report();result.accepted=1;result.queued=1;return result
end
function F.scan(visitor)
    if isClient and isClient() then return end
    local vehicles=loaded()
    local submitted=F.inbox;F.inbox=nil
    local processed=false
    if submitted then
        local result,why=F.run(submitted.player,submitted.action,vehicles);processed=not why
        if F.onReport then F.onReport(submitted.player,result)end
    end
    local data=F.data();F.live=setmetatable({},{__mode='v'});local budget=processed and 0 or F.budget
    for _,v in ipairs(vehicles)do
      if not (v.isRemovedFromWorld and v:isRemovedFromWorld()) then
        VSC.VehicleKeys.ensure(v)
        local token=F.remember(v)
        if visitor then
            local ok,err=pcall(visitor,v)
            if not ok and F.visitorError~=tostring(err) then F.visitorError=tostring(err);print('[VSC] fleet visitor: '..F.visitorError)end
        end
        local request=data.request
        if request and budget>0 and attempt(token,v,request)then budget=budget-1 end
      end
    end
end
return F
