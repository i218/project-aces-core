require "VSC/ModelVisibility"
require "VSC/AircraftSystems"
VSC.Stores={services={}}
function VSC.Stores.new(config)
config.signatureParts=config.signatureParts or {};config.visibleParts=config.visibleParts or {};config.spawnPairs=config.spawnPairs or {};config.auxStations=config.auxStations or {}
config.planKey=config.planKey or 'VSCLoadoutPlan';config.createdKey=config.createdKey or 'VSCStoreCreated'
config.crafting=config.crafting or {refresh=function()end};config.pods=config.pods or {sync=function()end,occupied=function()return false end}
local S={vehicles=setmetatable({},{__mode='k'}),signatureValues={},signatureIds={}};local D=config.definition;S.definition=D
for id in pairs(D.parts) do S.signatureIds[#S.signatureIds+1]=id end
for _,id in ipairs(config.signatureParts) do S.signatureIds[#S.signatureIds+1]=id end
table.sort(S.signatureIds)
local function ours(v)return v and v:getScriptName()==config.script end
local function itemType(p)local item=p and p:getInventoryItem();return item and item:getFullType() end
function S.variant(v,station,overrideId,overrideType)
    local rack=itemType(v:getPartById(station.rack));local any=false
    for _,id in ipairs(station.stores) do if id==overrideId or itemType(v:getPartById(id)) then any=true end end
    if not any then return end
    for _,entry in ipairs(station.variants) do
        local matches=(entry.rack and 'Base.'..entry.rack or nil)==rack
        for i,id in ipairs(station.stores) do
            local kind=id==overrideId and overrideType or itemType(v:getPartById(id))
            if kind and (not entry.components[i] or 'Base.'..entry.components[i].item~=kind) then matches=false end
        end
        if matches then return entry end
    end
end
function S.accepts(v,part,kind)
    if config.cargo and not config.cargo.canInstall(v,part,kind) then return false end
    local spec=D.parts[part:getId()];if not spec then return true end
    if spec.parent and not itemType(v:getPartById(spec.parent)) then return false end
    local listed=false;for _,allowed in ipairs(spec.items) do if allowed==kind then listed=true end end
    if not listed then return false end
    if spec.kind=='store' then return S.variant(v,D.byStation[tostring(spec.station)],part:getId(),kind)~=nil end
    return true
end
S.signatures=setmetatable({},{__mode="k"})
function S.visible(v,force)
    local parts=S.signatureValues
    for i,id in ipairs(S.signatureIds) do parts[i]=tostring(itemType(v:getPartById(id))) end
    local signature=table.concat(parts,"|")
    if not force and S.signatures[v]==signature then return end
    S.signatures[v]=signature
    for _,id in ipairs(config.visibleParts) do local part=v:getPartById(id);if part then VSC.ModelVisibility.all(part,itemType(part)~=nil) end end
    for _,station in ipairs(D.stations) do
        local p=v:getPartById(station.pylon);local attached=itemType(p)~=nil
        if p then VSC.ModelVisibility.all(p,attached) end
        local variant=attached and S.variant(v,station)
        local rack=v:getPartById(station.rack)
        if rack then
            VSC.ModelVisibility.all(rack,false)
            if attached and itemType(rack) then
                for _,e in ipairs(station.variants) do
                    if e.rack and 'Base.'..e.rack==itemType(rack) then
                        for _,m in ipairs(e.rackModels) do VSC.ModelVisibility.set(rack,m.model,true) end;break
                    end
                end
            end
        end
        for index,id in ipairs(station.stores) do
            local part=v:getPartById(id)
            if part then
                VSC.ModelVisibility.all(part,false)
                if attached then
                    local e=variant
                    if not e then
                        -- An individual missile can be fitted without first installing another store.
                        for _,candidate in ipairs(station.variants) do
                            local component=candidate.components[index]
                            if component and 'Base.'..component.item==itemType(part) and
                                (candidate.rack and 'Base.'..candidate.rack or nil)==itemType(rack) then e=candidate;break end
                        end
                    end
                    local component=e and e.components[index]
                    if component and 'Base.'..component.item==itemType(part) then
                        for _,m in ipairs(component.models) do VSC.ModelVisibility.set(part,m.model,true) end
                    end
                end
            end
        end
    end
end
function S.init(v,part)
    if not ours(v) then return end
    S.vehicles[v]=true;config.crafting.refresh(v);if config.cargo then config.cargo.refresh(v)end;if config.pods.init then config.pods.init(v)else config.pods.sync(v)end;S.visible(v,true)
end
local function choice(station,predicate)
    local values={};for _,e in ipairs(station.variants) do if not e.homemade and (not predicate or predicate(e)) then values[#values+1]=e end end
    return #values>0 and values[ZombRand(#values)+1]
end
-- Installation lists also include player-crafted/recovered equipment. They are
-- not a factory-spawn allowlist, even when a saved/generated plan says otherwise.
local factoryItems={}
for _,station in ipairs(D.stations)do
    factoryItems[station.pylon]={[D.parts[station.pylon].items[1]]=true}
    for _,entry in ipairs(station.variants)do if not entry.homemade then
        if entry.rack then
            factoryItems[station.rack]=factoryItems[station.rack] or {}
            factoryItems[station.rack]['Base.'..entry.rack]=true
        end
        for index,component in ipairs(entry.components)do
            local id=station.stores[index];factoryItems[id]=factoryItems[id] or {}
            factoryItems[id]['Base.'..component.item]=true
        end
    end end
end
function S.plan(mode,pick)
    local plan={};local chosen={}
    local function fit(s,e)
        plan[s.pylon]=D.parts[s.pylon].items[1]
        if e then
            if e.rack then plan[s.rack]='Base.'..e.rack end
            for i,c in ipairs(e.components) do plan[s.stores[i]]='Base.'..c.item end
        end
    end
    for _,pair in ipairs(config.spawnPairs) do
        local a,b=D.byStation[tostring(pair[1])],D.byStation[tostring(pair[2])]
        if mode>0 and (mode==1 or mode==4 or mode==2 and pair.role=="weapon" or mode==3 and pair.role=="tank") then
            local e
            if mode~=1 then
                local options={}
                for _,candidate in ipairs(a.variants) do
                    local ok=mode==3 and candidate.gallons or mode==4 and pair.role=="tank" and candidate.gallons or
                        (mode==2 or mode==4) and pair.role~="tank" and not candidate.gallons
                    if ok and not candidate.homemade then for _,other in ipairs(b.variants) do if other.key==candidate.key and not other.homemade then options[#options+1]=candidate;break end end end
                end
                if #options>0 then e=options[(pick and pick(#options) or ZombRand(#options))+1] end
            end
            fit(a,e);local mirror
            if e then for _,other in ipairs(b.variants) do if other.key==e.key and not other.homemade then mirror=other;break end end end
            fit(b,mirror)
        end
    end
    if (mode==3 or mode==4) and config.centreStation then local s=D.byStation[tostring(config.centreStation)];if s then fit(s,choice(s,function(e)return e.gallons==config.centreGallons end)) end end
    if mode==4 then
        for _,n in ipairs(config.auxStations) do local s=D.byStation[n];fit(s,choice(s)) end
    end
    return plan
end
function S.create(v,part)
    if not ours(v) or isClient() then return end
    local engine=v:getPartById('Engine');if not engine then return end
    local data=engine:getModData()
    if not data[config.planKey] then
        data[config.planKey]=S.plan(ZombRand(5))
        data.VSCFreshGroundPlacement=true
        v:transmitPartModData(engine)
    end
    local pd=part:getModData()
    if not pd[config.createdKey] then
        local kind=data[config.planKey][part:getId()]
        if kind and not(factoryItems[part:getId()] and factoryItems[part:getId()][kind])then
            print('[VSC] rejected non-factory store at creation: '..tostring(kind))
            kind=nil
        end
        -- The factory plan owns a fresh slot, including one prefilled by another
        -- creation callback. Never run this reconciliation on init/reload.
        local existing=itemType(part)
        if not kind and existing then
            part:setInventoryItem(nil);v:transmitPartItem(part)
        elseif kind and existing~=kind then
            local item=instanceItem(kind)
            if not item then return end
            part:setInventoryItem(item);part:setCondition(100);v:transmitPartItem(part);v:transmitPartCondition(part)
            if D.tanks[kind] then
                local main=v:getPartById('GasTank');local capacity=main and main:getContainerCapacity() or 0
                local fraction=capacity>0 and math.min(1,math.max(0,main:getContainerContentAmount()/capacity)) or 0
                part:setContainerContentAmount(part:getContainerCapacity()*fraction,false,true);v:transmitPartModData(part)
            end
        end
        pd[config.createdKey]=true;v:transmitPartModData(part)
    end
    S.init(v,part)
end
function S.installTest(v,part,chr)
    if not Vehicles.InstallTest.Default(v,part,chr) then return false end
    local spec=D.parts[part:getId()]
    if spec and spec.parent and not itemType(v:getPartById(spec.parent)) then return false end
    return true
end
function S.uninstallTest(v,part,chr)
    if config.cargo and not config.cargo.canRemove(v,part) then return false end
    if not Vehicles.UninstallTest.Default(v,part,chr) then return false end
    local spec=D.parts[part:getId()]
    if spec and config.pods.occupied(v,spec.station) then return false end
    for _,id in ipairs(spec and spec.children or {}) do if itemType(v:getPartById(id)) then return false end end
    -- Native uninstall removes fuel containers only when empty. Never delete fuel silently.
    if spec and spec.fuel and part:getContainerContentAmount()>0 then return false end
    return true
end
function S.structure(v,part)
    if not isClient() and config.structure then config.structure(v,part) end
    S.init(v,part)
end
function S.changed(v,part) S.init(v,part) end
function S.tick()
    if isGamePaused and isGamePaused() then return end
    for v in pairs(S.vehicles) do
        config.crafting.refresh(v)
        if config.cargo then config.cargo.refresh(v) end
        S.visible(v)
    end
end
VSC.Stores.services[#VSC.Stores.services+1]=S
return S
end
local due=0
Events.OnTick.Add(function()
    local now=getTimestampMs();if now<due and due-now<250 then return end;due=now+250
    for _,service in ipairs(VSC.Stores.services)do service.tick()end
end)
return VSC.Stores
