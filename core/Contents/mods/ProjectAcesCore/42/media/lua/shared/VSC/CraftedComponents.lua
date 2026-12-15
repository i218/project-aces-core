require "VSC/Math"
VSC.CraftedComponents={}
function VSC.CraftedComponents.new(config)
local H={}
local q=config.quality or {minimumSkill=5,maximumSkill=9,base=50,step=10,maximum=90}
function H.quality(level) return q.base+q.step*(math.max(q.minimumSkill,math.min(q.maximumSkill,level))-q.minimumSkill) end
function H.spec(kind) return config.tanks[kind] and config.tanks[kind].homemade and config.tanks[kind] or nil end
function H.prepare(item,level)
    local spec=H.spec(item:getFullType());local pod=config.pods[item:getFullType()]
    if not spec and not pod then return end
    local data=item:getModData()
    local quality=data[config.qualityKey]
    if not quality then quality=H.quality(level or 5);data[config.qualityKey]=quality end
    quality=math.max(0,math.min(q.maximum,tonumber(quality) or q.base))
    data[config.qualityKey]=quality
    if spec then item:setMaxCapacity(math.floor(spec.factoryLitres*(.55+(quality-50)*.005))) end
    if item:getCondition()>quality then item:setCondition(quality) end
    return quality
end
-- Installed B42 CraftRecipeData passes (data, character) to OnCreate.
function H.onCreate(data,character)
    character=character or data:getCharacter();if not character then return end
    local level=character:getPerkLevel(Perks.MetalWelding)
    local inherited
    if data.getAllInputItems then
        local inputs=data:getAllInputItems()
        for i=0,inputs:size()-1 do
            local input=inputs:get(i)
            if config.donors[input:getFullType()] then inherited=math.min(input:getCondition(),input:getModData()[config.qualityKey] or 50) end
        end
    end
    local items=data:getAllCreatedItems()
    for i=0,items:size()-1 do
        local item=items:get(i);H.prepare(item,level)
        if inherited and config.upgrades[item:getFullType()] then
            item:getModData()[config.qualityKey]=math.min(inherited,item:getModData()[config.qualityKey]);item:setCondition(math.min(item:getCondition(),inherited))
        end
    end
end
function H.refresh(v)
    if isClient() then return end
    for _,id in ipairs(config.parts) do
        local part=v:getPartById(id);local item=part and part:getInventoryItem()
        if item and (H.spec(item:getFullType()) or config.pods[item:getFullType()]) then
            local old=item:getMaxCapacity();local condition=part:getCondition();local quality=H.prepare(item)
            if old~=item:getMaxCapacity() then
                local amount=part:getContainerContentAmount();part:setContainerCapacity(item:getMaxCapacity())
                part:setContainerContentAmount(math.min(amount,part:getContainerCapacity()),false,true)
                v:transmitPartItem(part);v:transmitPartModData(part)
            end
            if condition>quality then part:setCondition(quality);v:transmitPartCondition(part) end
        end
    end
end
return H
end
return VSC.CraftedComponents
