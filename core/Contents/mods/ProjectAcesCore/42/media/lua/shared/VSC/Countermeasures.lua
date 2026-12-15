require "VSC/Math"
require "VSC/CockpitState"
require "VSC/AircraftSystems"
VSC.Countermeasures={}
local C,M=VSC.Countermeasures,VSC.Math
function C.new(config)
    assert(type(config.script)=='string' and #config.dispensers>0)
    local S={config=config,last=setmetatable({},{__mode='k'}),sequence=0}
    function S.count(v)
        local count=(VSC.CockpitState and VSC.CockpitState.count(v,'flares'));if count~=nil then return count end
        local total=0
        for _,spec in ipairs(config.dispensers) do
            local p=v:getPartById(spec.part);local item=p and p:getInventoryItem()
            if item and item:getFullType()==config.item and p:getCondition()>0 then total=total+math.max(0,math.floor(item:getCurrentUses())) end
        end
        return total
    end
    function S.create(v,p)
        if isClient() or v:getScriptName()~=config.script or p:getModData().VSCFlareCreated then return end
        if not p:getInventoryItem() then
            local item=instanceItem(config.item);if not item then return end
            p:setInventoryItem(item);p:setCondition(100);v:transmitPartItem(p);v:transmitPartCondition(p)
        end
        p:getModData().VSCFlareCreated=true;v:transmitPartModData(p)
    end
    function S.ready(player)
        local v=player and player:getVehicle()
        return v and v:getScriptName()==config.script and v:getDriver()==player and v:getBatteryCharge()>0 and S.count(v)>0 or false
    end
    function S.release(player)
        if isClient() or (isGamePaused and isGamePaused()) or not S.ready(player) then return false end
        local v=player:getVehicle();local now=getTimestampMs()
        if S.last[v] and now-S.last[v]>=0 and now-S.last[v]<(config.cooldownMs or 350) then return false end
        local shots={}
        for _,spec in ipairs(config.dispensers) do
            local p=v:getPartById(spec.part);local item=p and p:getInventoryItem()
            if item and item:getFullType()==config.item and p:getCondition()>0 and item:getCurrentUses()>0 then shots[#shots+1]={part=p,item=item,spec=spec} end
        end
        local bodies=VSC.CountermeasureBodies
        if not bodies or not bodies.capacity(#shots) then return false end
        local jobs={}
        for _,shot in ipairs(shots) do
            local job=bodies.launch(v,shot.spec)
            if not job then for _,prior in ipairs(jobs)do bodies.remove(prior)end;return false end
            jobs[#jobs+1]=job
        end
        for _,shot in ipairs(shots)do
            shot.item:setCurrentUses(math.max(0,shot.item:getCurrentUses()-1));v:transmitPartUsedDelta(shot.part)
        end
        S.last[v]=now;v:updateTotalMass()
        if v.getEmitter then v:getEmitter():playSound('VSCFlareRelease') end
        return true,#shots
    end
    function S.request(player)
        if not S.ready(player) or (isGamePaused and isGamePaused()) then return false end
        if isClient() then sendClientCommand(player,'VSCCountermeasures','release',{});return true end
        return S.release(player)
    end
    VSC.AircraftSystems.bind(config.script,'countermeasures',S);return S
end
function C.service(v)local profile=VSC.AircraftSystems.get(v);return profile and profile.countermeasures end
function C.request(player)
    local service=C.service(player and player:getVehicle());return service and service.request(player) or false
end
return C
