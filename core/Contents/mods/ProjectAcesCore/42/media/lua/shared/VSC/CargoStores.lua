require "VSC/AircraftSystems"
-- Mounted holds and recovered inventory containers share the original items;
-- they never keep a second copy of cargo. No extra world/tick scan.
VSC.CargoStores={types={},portable={}}
local C=VSC.CargoStores
local function empty(c)return not c or c:getItems():isEmpty()end
local function capacity(item)
    local spec=item and C.types[item:getFullType()];if not spec then return 0 end
    if not spec.homemade then return spec.capacity end
    local quality=tonumber(item:getModData()[spec.qualityKey]) or 50
    if quality~=quality or quality==math.huge or quality==-math.huge then quality=50 end
    quality=math.max(50,math.min(90,quality))
    return math.floor(spec.litres*(.45+(quality-50)*.005)*(spec.unitsPerLitre or 1))
end
C.capacity=capacity
function C.new(config)
    local S={config=config};local reverse={}
    for kind,spec in pairs(config.items)do
        assert(spec.capacity>=0 and spec.capacity<=1000,'cargo exceeds native vehicle container capacity')
        C.types[kind]=spec;spec.qualityKey=config.qualityKey
        if kind==spec.recoveryItem and VSCRegisterCargoContainer then
            VSCRegisterCargoContainer(kind,spec.capacity,spec.litres,spec.unitsPerLitre or 1,spec.qualityKey,spec.homemade==true)
        end
    end
    for host,hold in pairs(config.bindings)do reverse[hold]=host end
    function S.container(v,host)
        local id=config.bindings[host];local p=id and v:getPartById(id)
        return p and p:getItemContainer(),p
    end
    function S.canRemove(v,part)
        local item=part:getInventoryItem();local bag=item and item.getInventory and item:getInventory()
        return empty(S.container(v,part:getId())) and empty(bag)
    end
    function S.canInstall(v,part,kind)
        if C.types[kind] and not S.container(v,part:getId()) then return false end
        return S.canRemove(v,part)
    end
    function S.refresh(v)
        for host,hold in pairs(config.bindings)do
            local root=v:getPartById(host);local item=root and root:getInventoryItem()
            local cap=capacity(item);local c,p=S.container(v,host)
            if c and c:getCapacity()~=cap then
                p:setContainerCapacity(cap);c:setCapacity(cap)
                if not isClient() then v:transmitPartModData(p) end
            end
            local bag=item and item.getInventory and item:getInventory()
            if not isClient() and c and bag and not empty(bag) then
                local moved=C.transfer(bag,c)
                if moved then v:transmitPartItem(root);v:transmitPartModData(p) end
            end
        end
    end
    function S.access(v,p,chr)
        local host=reverse[p:getId()];local root=host and v:getPartById(host)
        if not root or capacity(root:getInventoryItem())<=0 or not chr or chr:getVehicle() then return false end
        return math.abs(v:getCurrentSpeedKmHour())<=.5 and math.abs(chr:getZ()-v:getZ())<=1.1 and v:isInArea(p:getArea(),chr)
    end
    function S.onCreate(data,character)
        config.crafting.onCreate(data,character)
        local inputs=data:getAllInputItems();local outputs=data:getAllCreatedItems()
        for i=0,outputs:size()-1 do
            local output=outputs:get(i);local spec=config.items[output:getFullType()]
            if spec and spec.donor then
                for j=0,inputs:size()-1 do local input=inputs:get(j)
                    if input:getFullType()==spec.donor then output:setCondition(math.min(output:getCondition(),input:getCondition())) end
                end
            end
        end
    end
    VSC.AircraftSystems.bind(config.script,'cargo',S);return S
end
function C.access(v,p,chr)
    local systems=VSC.AircraftSystems.get(v);return systems and systems.cargo and systems.cargo.access(v,p,chr) or false
end
function C.init(v)
    local systems=VSC.AircraftSystems.get(v);if systems and systems.cargo then systems.cargo.refresh(v) end
end
local function setHold(v,cap)
    local p=v:getPartById('CargoHold');local c=p and p:getItemContainer()
    if c and c:getCapacity()~=cap then p:setContainerCapacity(cap);c:setCapacity(cap) end
    return c,p
end
function C.detachedInit(v)
    local root=v:getPartById('Cargo');local item=root and root:getInventoryItem();local cap=capacity(item)
    local hold,part=setHold(v,cap);local bag=item and item.getInventory and item:getInventory()
    if not isClient() and cap>0 and hold and bag and not empty(bag) and C.transfer(bag,hold) then
        v:transmitPartItem(root);v:transmitPartModData(part)
    end
end
function C.detachedAccess(v,p,chr)
    local root=v:getPartById('Cargo');local state=VSC.DetachedAdapter and VSC.DetachedAdapter.data(v)
    if chr and chr:getVehicle()==v then return capacity(root and root:getInventoryItem())>0 end
    return chr and not chr:getVehicle() and state and (state.phase=='landed' or state.phase=='floating')
        and capacity(root and root:getInventoryItem())>0 and math.abs(chr:getZ()-v:getZ())<=1.1 and v:isInArea(p:getArea(),chr) or false
end
function C.detachedEmpty(v)
    local root=v:getPartById('Cargo');local item=root and root:getInventoryItem()
    if item and item.getInventory and not empty(item:getInventory()) then return false end
    for i=0,v:getPartCount()-1 do
        if not empty(v:getPartByIndex(i):getItemContainer()) then return false end
    end
    return true
end
-- A reversible move of actual items, including nested containers. Network
-- messages are delayed until publication; a failed transfer leaves both owners.
local function move(from,to)
    local tx={items={},from=from,to=to}
    for i=0,from:getItems():size()-1 do tx.items[#tx.items+1]=from:getItems():get(i) end
    local moved={};local current
    function tx.rollback()
        if current then to:Remove(current);assert(from:AddItem(current),'cargo rollback failed');current=nil end
        for i=#moved,1,-1 do local item=moved[i];to:Remove(item);assert(from:AddItem(item),'cargo rollback failed')end
        moved={}
    end
    local ok=pcall(function()
        for _,item in ipairs(tx.items)do current=item;from:Remove(item)
            assert(to:AddItem(item),'cargo transfer failed');moved[#moved+1]=item;current=nil
        end
    end)
    if not ok then tx.rollback();return end
    return tx
end
function C.transfer(from,to)
    if from==to then return true end
    local tx=move(from,to);if not tx then return false end
    if isServer() then for _,item in ipairs(tx.items)do sendRemoveItemFromContainer(from,item);sendAddItemToContainer(to,item)end end
    return true
end
function C.packReleased(v,item)
    local spec=C.types[item:getFullType()];local recovered=item
    local bag=item.getInventory and item:getInventory()
    if spec and not bag then
        if C.portable[item:getFullType()]==false or capacity(item)>50 and not VSCRegisterCargoContainer then
            if C.detachedEmpty(v) then return item end
            return
        end
        -- Separate types preserve the saved class of legacy normal items.
        recovered=spec.recoveryItem and instanceItem(spec.recoveryItem)
        if not recovered or not recovered.getInventory then return end
        bag=recovered:getInventory();if not bag then return end
        recovered:copyConditionModData(item);recovered:setID(item:getID())
        if item:isCustomName() then recovered:setName(item:getName());recovered:setCustomName(true) end
        if item:isCustomWeight() then recovered:setActualWeight(item:getActualWeight());recovered:setCustomWeight(true) end
        if item:isCustomColor() then recovered:setColor(item:getColor());recovered:setCustomColor(true) end
    end
    if spec and bag then
        bag:setCapacity(capacity(item))
        -- Native portable-container caps are smaller than aircraft holds. Without
        -- the optional opt-in capacity support, keep a full hold recoverable as
        -- a world body; an empty legacy component may still become an item.
        if recovered:getCapacity()<capacity(item) or bag:getCapacity()<capacity(item) then
            C.portable[item:getFullType()]=false
            if C.detachedEmpty(v) then return item end
            return
        end
    end
    local moves,seen={},{}
    for i=0,v:getPartCount()-1 do
        local hold=v:getPartByIndex(i):getItemContainer()
        if hold and hold~=bag and not seen[hold] and not empty(hold) then
            if not bag then return end
            seen[hold]=true;moves[#moves+1]=hold
        end
    end
    local done={}
    local tx={}
    function tx.rollback()for i=#done,1,-1 do done[i].rollback()end;done={}end
    for _,hold in ipairs(moves)do
        local part=move(hold,bag)
        if not part then tx.rollback();return end
        done[#done+1]=part
    end
    function tx.commit()
        -- AddWorldInventoryItem already publishes the bag with its contents.
        -- Sending additional bag additions would duplicate that snapshot.
        if isServer() then for _,part in ipairs(done)do for _,entry in ipairs(part.items)do
            pcall(sendRemoveItemFromContainer,part.from,entry)
        end end end
        done={}
    end
    return recovered,tx
end
function C.detach(source,part,target)
    local systems=VSC.AircraftSystems.get(source);local service=systems and systems.cargo
    if not service or capacity(part:getInventoryItem())==0 then return true,0 end
    service.refresh(source)
    local bag=part:getInventoryItem().getInventory and part:getInventoryItem():getInventory()
    if not empty(bag) then return false,0 end
    local from=service.container(source,part:getId());local to,p=setHold(target,capacity(part:getInventoryItem()))
    if not from or not to or not empty(to) then return false,0 end
    local mass=from:getCapacityWeight()
    if not C.transfer(from,to) then return false,0 end
    target:transmitPartModData(p)
    return true,mass
end
return C
