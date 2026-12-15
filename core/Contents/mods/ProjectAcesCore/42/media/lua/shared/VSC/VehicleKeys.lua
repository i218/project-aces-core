require "VSC/Registry"
require "VSC/AccessCards"
VSC.VehicleKeys={}
local K=VSC.VehicleKeys

local function authority() return not (isClient and isClient()) end
function K.find(player,v)
    local inventory=player and player:getInventory()
    if not inventory or not v then return end
    local id=v:getKeyId()
    local key=inventory:haveThisKeyId(id)
    if key then return key end
    -- Native haveThisKeyId descends through keyrings only, not ordinary bags.
    return inventory:getFirstEvalRecurse(function(item)
        return instanceof(item,"Key") and item:getKeyId()==id
    end)
end
function K.prepare(player,v)
    local key=K.find(player,v);if not key then return false end
    local root=player:getInventory();local source=key:getContainer()
    if root:haveThisKeyId(v:getKeyId()) then return true end
    if source and source~=root then
        source:Remove(key)
        local ok=pcall(function()root:AddItem(key)end)
        if not ok or key:getContainer()~=root then
            if key:getContainer() then key:getContainer():Remove(key)end
            source:AddItem(key);return false
        end
        if isClient() then sendRemoveItemFromContainer(source,key);sendAddItemToContainer(root,key) end
    end
    return true
end
function K.capture(v)
    return {id=v:getKeyId(),key=v:getCurrentKey(),door=v:isKeyIsOnDoor(),
        provisioned=v:getModData().VSCKeyProvisioned==true or v:getKeySpawned(),
        hotwired=v:isHotwired(),broken=v:isHotwiredBroken()}
end

-- Lock identity is persistent equipment state. The native vehicle/network ID is not.
function K.identity(v,state)
    v:setKeyId(state.id)
    assert(v:getKeyId()==state.id,"aircraft lock identity was not restored")
    if VSC.AccessCards then VSC.AccessCards.track(v) end
end

function K.spawning(v)
    if authority() and K.pending and tostring(v:getScriptName())==K.pending.script then
        K.identity(v,K.pending)
        if K.pending.marker then v:getModData()[K.pending.marker]=K.pending.stage end
    end
end
-- Apply the original lock before native spawn placement can create a key nearby.
function K.spawnReplacement(script,state,spawn)
    local previous=K.pending
    K.pending={script=script,id=state.id,marker=state.marker,stage=state.stage}
    local ok,value=pcall(spawn)
    K.pending=previous
    if not ok then error(value) end
    return value
end
if Events and Events.OnSpawnVehicleStart then Events.OnSpawnVehicleStart.Add(K.spawning) end

local function publish(v)
    -- The native alarm/appearance transmitters all schedule the same Properties
    -- update (4096), which includes ignition/key state; no alarm value is changed.
    v:transmitAlarmed()
    v:transmitModData()
end

function K.restore(v,state)
    K.identity(v,state)
    local generated=v:getCurrentKey()
    local keepGenerated=not state.key and not state.provisioned and generated and generated:getKeyId()==state.id
    if generated and generated~=state.key and not keepGenerated then
        local container=generated:getContainer()
        if container then container:Remove(generated) end
    end
    if state.key then
        local container=state.key:getContainer()
        if container then container:Remove(state.key) end
        v:setCurrentKey(state.key)
    end
    v:setKeyIsOnDoor(state.door)
    v:setHotwired(state.hotwired)
    v:setHotwiredBroken(state.broken)
    v:getModData().VSCKeyProvisioned=state.provisioned or state.key~=nil or keepGenerated==true
    publish(v)
end

-- One-time provision, not a replacement service for lost or stolen keys.
-- Existing native spawn evidence also counts: that key may be outside the aircraft.
function K.ensure(v)
    if not authority() or not VSC.Registry.get(v) then return false end
    if VSC.AccessCards then VSC.AccessCards.track(v);VSC.AccessCards.install() end
    local md=v:getModData()
    if md.VSCKeyProvisioned then return false end
    if v:getKeySpawned() or v:getCurrentKey() then
        md.VSCKeyProvisioned=true
        v:transmitModData()
        return false
    end
    local square=v:getSquare()
    if not square then return false end
    -- Unlike createVehicleKey alone, this native placement also persists
    -- keySpawned, avoiding another vanilla roll when an untouched plane reloads.
    v:putKeyToWorld(square)
    assert(v:getKeySpawned(),"aircraft key placement failed")
    md.VSCKeyProvisioned=true
    publish(v)
    return true
end
return K
