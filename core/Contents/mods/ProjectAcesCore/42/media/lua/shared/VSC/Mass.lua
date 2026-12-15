require "VSC/Registry"
require "VSC/Fuel"
-- Authority-owned additive load ledger; optional passive native internal-tank mapping.
VSC.Mass={maxEntries=128,maxEntryKg=100000}
local S,M=VSC.Mass,VSC.Math
local function weights(values)
    assert(type(values)=="table","invalid mass ledger")
    local total,count=0,0
    for id,kg in pairs(values) do
        assert(type(id)=="string" and #id>0 and #id<=80,"invalid mass entry ID")
        assert(M.finite(kg) and kg>=0 and kg<=S.maxEntryKg,"invalid mass entry weight")
        count=count+1;assert(count<=S.maxEntries,"too many mass entries");total=total+kg
    end
    return total
end
function S.nativeWeights(vehicle)
    local parts,cargo=0,0
    for i=0,vehicle:getPartCount()-1 do
        local part=vehicle:getPartByIndex(i)
        local item=part:getInventoryItem();local container=part:getItemContainer()
        if item then parts=parts+assert(M.number(item:getWeight()),"invalid installed item weight") end
        if container then cargo=cargo+assert(M.number(container:getCapacityWeight()),"invalid cargo weight") end
    end
    assert(parts>=0 and cargo>=0,"negative native weight")
    return parts,cargo
end
-- Cache only installed-item/cargo weights. Fuel and authority-owned ledgers are
-- still read on every sync. Periodic discovery covers silent third-party edits.
S.nativeCache=setmetatable({},{__mode="k"});S.nativeEpoch=0
function S.invalidateNative(vehicle)
    if vehicle then S.nativeCache[vehicle]=nil else S.nativeEpoch=S.nativeEpoch+1 end
end
function S.cachedWeights(vehicle)
    if not getTimestampMs then return S.nativeWeights(vehicle)end
    local at=getTimestampMs();local count=vehicle:getPartCount()
    local mass=vehicle:getMass();local initial=vehicle:getInitialMass()
    local record=S.nativeCache[vehicle]
    if not record or record.count~=count or record.epoch~=S.nativeEpoch or at<record.at
        or mass~=record.mass or initial~=record.initial or at-record.discovered>=1000 then
        local entries={}
        for i=0,count-1 do
            local part=vehicle:getPartByIndex(i)
            if part:getInventoryItem()or part:getItemContainer()then entries[#entries+1]=part end
        end
        record={entries=entries,count=count,discovered=at,at=at-250,epoch=S.nativeEpoch}
        S.nativeCache[vehicle]=record
    end
    if at-record.at>=250 then
        local parts,cargo=0,0
        for _,part in ipairs(record.entries)do
            local item=part:getInventoryItem();local container=part:getItemContainer()
            if item then parts=parts+assert(M.number(item:getWeight()),"invalid installed item weight")end
            if container then cargo=cargo+assert(M.number(container:getCapacityWeight()),"invalid cargo weight")end
        end
        assert(parts>=0 and cargo>=0,"negative native weight")
        record.parts=parts;record.cargo=cargo;record.at=at
    end
    record.mass=mass;record.initial=initial
    return record.parts,record.cargo
end
if Events then
    if Events.OnContainerUpdate then Events.OnContainerUpdate.Add(function()S.invalidateNative()end)end
    if Events.OnMechanicActionDone then Events.OnMechanicActionDone.Add(function()S.invalidateNative()end)end
    if Events.OnGameStart then Events.OnGameStart.Add(function()S.nativeCache=setmetatable({},{__mode="k"});S.nativeEpoch=0 end)end
end
local function resolve(vehicle)
    local d=VSC.Registry.get(vehicle);if not d or not d.mass then return end
    local part=vehicle:getPartById(d.mass.statePart);if not part then return end
    return d.mass,part,part:getModData()
end
function S.state(vehicle)
    local profile,part,data=resolve(vehicle);if not profile then return end
    local state=data.VSCMass
    if not state and not isClient() then
        local baseline=S.nativeWeights(vehicle)
        for _,id in ipairs(profile.managedParts or {}) do
            local managed=vehicle:getPartById(id);local item=managed and managed:getInventoryItem()
            if item then baseline=baseline-item:getWeight() end
        end
        state={schema=1,fuelPreset=profile.defaultFuelPreset,baselinePartsKg=baseline,payload={},modifications={}}
        data.VSCMass=state;vehicle:transmitPartModData(part)
    end
    return state,profile,part
end
-- Only the pack-selected internal tank contributes. Never write tank contents/capacity.
local function fuelReading(vehicle,profile,state)
    if not profile.nativeFuelPart then
        return state.fuelPreset=="full" and 1 or 0,state.fuelPreset
    end
    local tank=vehicle:getPartById(profile.nativeFuelPart)
    if not tank or not tank:getInventoryItem() then return 0,"native" end
    local capacity=assert(M.number(tank:getContainerCapacity()),"invalid native fuel capacity")
    assert(capacity>=0,"negative native fuel capacity")
    if capacity==0 then return 0,"native" end
    local amount=assert(M.number(tank:getContainerContentAmount()),"invalid native fuel amount")
    return M.clamp(amount/capacity,0,1),"native"
end
function S.breakdown(vehicle,cached)
    local state,profile=S.state(vehicle);if not state then return end
    assert(state.schema==1,"unsupported aircraft mass schema")
    assert(state.fuelPreset=="full" or state.fuelPreset=="empty","invalid fuel mass preset")
    assert(M.finite(state.baselinePartsKg) and state.baselinePartsKg>=0,"invalid mass baseline")
    local parts,cargo
    if cached then parts,cargo=S.cachedWeights(vehicle)else parts,cargo=S.nativeWeights(vehicle)end
    local payload,mods=weights(state.payload),weights(state.modifications)
    local fraction,mode=fuelReading(vehicle,profile,state)
    local internalFuel=fraction*profile.fullInternalFuelKg
    local definition=VSC.Registry.get(vehicle)
    local externalFuel=definition.fuel and VSC.Fuel.read(vehicle,definition).externalKg or 0
    local fuel=internalFuel+externalFuel
    local initial=profile.emptyKg+fuel+payload+mods-state.baselinePartsKg
    assert(initial>0,"invalid initial aircraft mass")
    local total=math.floor(initial+parts+cargo+0.5)
    return {emptyKg=profile.emptyKg,internalFuelKg=internalFuel,externalFuelKg=externalFuel,fuelKg=fuel,fuelPreset=mode,fuelFraction=fraction,payloadKg=payload,
        modificationsKg=mods,nativePartsDeltaKg=parts-state.baselinePartsKg,cargoKg=cargo,
        initialKg=initial,totalKg=total,overweight=total>profile.ratedTakeoffKg}
end
function S.sync(vehicle)
    local b=S.breakdown(vehicle,true);if not b then return end
    -- setMass alone does not update Bullet. updateTotalMass handles both fields/body.
    if math.abs(vehicle:getInitialMass()-b.initialKg)>0.01 or math.abs(vehicle:getMass()-b.totalKg)>0.1 then
        local bodyChanged=math.abs(vehicle:getMass()-b.totalKg)>0.1
        vehicle:setInitialMass(b.initialKg);vehicle:updateTotalMass()
        -- Sub-kilogram fuel changes must not repeatedly release ground rest.
        if bodyChanged then
            if VSC.Physics and VSC.Physics.invalidate then VSC.Physics.invalidate(vehicle)end
            if VSC.RestAdapter then VSC.RestAdapter.records[vehicle:getId()]=nil end
            if not isServer() and (not isClient() or vehicle:isLocalPhysicSim()) then vehicle:setPhysicsActive(true,false) end
        end
    end
    local record=S.nativeCache[vehicle]
    if record then
        local native=vehicle:getMass()
        -- updateTotalMass may discover a silent cargo edit while applying fuel.
        -- Do not bless that discrepancy as our own write and repeat it each tick.
        if math.abs(native-b.totalKg)>.1 then S.invalidateNative(vehicle)
        else record.mass=native;record.initial=vehicle:getInitialMass()end
    end
    return b
end
local function edit(vehicle,kind,id,kg)
    if isClient() then return false,"mass changes require server authority" end
    assert(type(id)=="string" and #id>0 and #id<=80,"invalid mass entry ID")
    assert(M.finite(kg) and kg>=0 and kg<=S.maxEntryKg,"invalid mass entry weight")
    local state,profile,part=S.state(vehicle);if not state then return false,"mass profile unavailable" end
    S.breakdown(vehicle) -- validate existing data before mutation
    local ledger=state[kind];local before=ledger[id]
    if kg>0 and before==nil then
        local count=0;for _ in pairs(ledger) do count=count+1 end
        assert(count<S.maxEntries,"too many mass entries")
    end
    ledger[id]=kg>0 and kg or nil
    S.sync(vehicle)
    if ledger[id]~=before then vehicle:transmitPartModData(part) end
    return true
end
function S.setPayload(vehicle,id,kg) return edit(vehicle,"payload",id,kg) end
function S.setModification(vehicle,id,kg) return edit(vehicle,"modifications",id,kg) end
function S.setFuelPreset(vehicle,preset)
    if isClient() then return false,"mass changes require server authority" end
    assert(preset=="full" or preset=="empty","invalid fuel mass preset")
    local state,profile,part=S.state(vehicle);if not state then return false,"mass profile unavailable" end
    S.breakdown(vehicle)
    if profile.nativeFuelPart then return false,"fuel mass follows the native internal tank" end
    local changed=state.fuelPreset~=preset;state.fuelPreset=preset;S.sync(vehicle)
    if changed then vehicle:transmitPartModData(part) end
    return true
end
return S
