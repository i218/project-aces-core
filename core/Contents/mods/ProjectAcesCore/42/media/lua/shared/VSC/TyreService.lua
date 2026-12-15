-- Inventory tyre work only: installed wheels continue to use the native mechanics system.
VSC=VSC or {};VSC.TyreService={}
function VSC.TyreService.new(config)
    local T={};local tyres,rims={},{}
    for wheel,pair in pairs(config.wheels)do tyres[pair.tyre]=wheel;rims[pair.rim]=wheel end
    local function find(items,kinds)
        for i=0,items:size()-1 do local item=items:get(i);if kinds[item:getFullType()]then return item end end
    end
    local function condition(target,source)
        local ratio=math.max(0,math.min(1,source:getCondition()/source:getConditionMax()))
        target:setCondition(math.floor(target:getConditionMax()*ratio+.5));target:syncItemFields()
    end
    function T.dismantle(data)
        local wheel=find(data:getAllConsumedItems(),config.wheels);if not wheel then return end
        local pair=config.wheels[wheel:getFullType()]
        local made=data:getAllCreatedItems()
        for i=0,made:size()-1 do
            local item=made:get(i)
            if item:getFullType()==pair.tyre then condition(item,wheel)
            elseif item:getFullType()==pair.rim then
                local saved=tonumber(wheel:getModData().vscRimCondition)
                if saved then item:setCondition(math.floor(item:getConditionMax()*math.max(0,math.min(1,saved))+.5));item:syncItemFields()end
            end
        end
    end
    function T.assemble(data)
        local used=data:getAllConsumedItems();local tyre=find(used,tyres);local rim=find(used,rims)
        if not tyre or not rim or tyres[tyre:getFullType()]~=rims[rim:getFullType()]then return end
        local made=data:getAllCreatedItems()
        for i=0,made:size()-1 do
            local wheel=made:get(i)
            if wheel:getFullType()==tyres[tyre:getFullType()]then
                wheel:getModData().vscRimCondition=rim:getCondition()/rim:getConditionMax()
                condition(wheel,tyre)
            end
        end
    end
    function T.gain(level,kit)
        local skill=math.max(3,math.min(7,math.floor(level)))
        return kit and 25+(skill-3)*10 or 10+(skill-3)*5
    end
    local function repair(data,character,kit)
        character=character or data:getCharacter();if not character then return end
        local level=character:getPerkLevel(Perks.Mechanics);if level<3 then return end
        local item=data:getFirstInputItemWithFlag('IsDamaged')
        if not item or not tyres[item:getFullType()]then return end
        local amount=math.max(1,math.floor(item:getConditionMax()*T.gain(level,kit)/100+.5))
        item:setCondition(math.min(item:getConditionMax(),item:getCondition()+amount));item:syncItemFields()
    end
    function T.repairTape(data,character)return repair(data,character,false)end
    function T.repairKit(data,character)return repair(data,character,true)end
    -- A disabled native recipe reserves the name without referring to absent mod items.
    -- Fill that same registered object only once the optional kit's real scripts exist.
    function T.enableKitRecipe()
        local kit=config.kit;if not kit then return false end
        local manager=ScriptManager.instance
        for _,name in ipairs(kit.items)do
            local item=manager:getItem(name)
            if not item or item:getFullName()~=name then return false end
        end
        local recipe=manager:getCraftRecipe(kit.recipe)
        if not recipe then return false end
        if recipe:isEnabled()then return true end
        local name=recipe:getName()
        recipe:PreReload();recipe:Load(name,kit.body);recipe:OnPostWorldDictionaryInit();recipe:calculateScriptVersion()
        return recipe:isEnabled()
    end
    return T
end
return VSC.TyreService
