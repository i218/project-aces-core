require "VSC/Registry"
require "VSC/AccessCards"
require "VSC/EngineShield"
require "VSC/AircraftSystems"
VSC.MechanicsService={}
local S=VSC.MechanicsService
-- Repair fitted equipment only. Native vehicle:repair() fills every empty
-- item slot, including mutually exclusive loadout and presentation slots.
function S.repairPart(v,p)
    if not p or p:getCategory()=='nodisplay' then return false end
    if p:getId()~='Engine' and not p:getInventoryItem() then return false end
    local power,loudness
    if p:getId()=='Engine' then power=v:getEnginePower();loudness=v:getEngineLoudness() end
    p:repair()
    if power then v:setEngineFeature(100,loudness,power);v:transmitEngine() end
    return true
end
function S.refresh(v)
    VSC.EngineShield.records[v]=nil;VSC.EngineShield.fuelRecords[v]=nil
    local profile=VSC.AircraftSystems.get(v)
    if profile and profile.stores then profile.stores.init(v) end
    v:updatePartStats();v:updateBulletStats()
end
function S.run(command,player,args)
    if type(args)~='table' or type(args.vehicle)~='number' then return false end
    local v=getVehicleById(args.vehicle)
    if not v or not VSC.Registry.get(v) or not checkPermissions(player,Capability.UseMechanicsCheat) then return false end
    if command=='getKey' then
        VSC.AccessCards.install();VSC.AccessCards.track(v)
        local item=v:createVehicleKey()
        if not item then return false end
        -- Convert before container replication, retaining native item and key IDs.
        if item:getFullType()=='Base.CarKey' and not VSC.AccessCards.convert(item,VSC.AccessCards.label(v)) then return false end
        player:getInventory():AddItem(item);sendAddItemToContainer(player:getInventory(),item)
        return true
    elseif command=='repair' then
        for i=0,v:getPartCount()-1 do S.repairPart(v,v:getPartByIndex(i)) end
    elseif command=='repairPart' then
        if not S.repairPart(v,v:getPartById(args.part)) then return false end
    elseif command=='condition' then
        local p=v:getPartById(args.part);local value=args.value
        if not p or p:getCategory()=='nodisplay' or not VSC.Math.finite(value) then return false end
        p:setCondition(math.floor(VSC.Math.clamp(value,0,100)))
        p:doInventoryItemStats(p:getInventoryItem(),p:getMechanicSkillInstaller());v:transmitPartCondition(p)
    elseif command=='content' then
        local p=v:getPartById(args.part);local value=args.value
        if not p or p:getCategory()=='nodisplay' or not p:getInventoryItem() or not p:isContainer() or p:getItemContainer() or not VSC.Math.finite(value) then return false end
        p:setContainerContentAmount(VSC.Math.clamp(value,0,p:getContainerCapacity()));v:transmitPartModData(p)
    else return false end
    S.refresh(v);return true
end
return S
