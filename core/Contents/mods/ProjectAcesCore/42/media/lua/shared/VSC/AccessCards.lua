require "VSC/Registry"
VSC.AccessCards={itemType="Base.VSCAircraftAccessCard",pending={},locks=setmetatable({},{__mode="v"}),notices={}}
local A=VSC.AccessCards
local function clock() return getTimestampMs() end
function A.track(v)
    if v and VSC.Registry.get(v) then A.locks[v:getKeyId()]=v end
end
local function resolve(name)
    local value=_G
    for part in name:gmatch("[^%.]+") do value=type(value)=="table" and value[part] or nil end
    return type(value)=="function" and value or nil
end
function A.created(item)
    if A.originalCreate then local fn=resolve(A.originalCreate);if fn then fn(item) end end
    if item and item:getFullType()=="Base.CarKey" then A.pending[item]={} end
end
function A.install()
    local script=ScriptManager.instance:getItem("Base.CarKey")
    if not script then return false end
    local current=script:getLuaCreate()
    if current=="VSC.AccessCards.created" then return true end
    -- Install once; another mod may deliberately replace the callback later.
    if A.installed then return false end
    A.originalCreate=current;script:setLuaCreate("VSC.AccessCards.created");A.installed=true
    return true
end
function A.convert(item,label)
    if not item or item:getFullType()~="Base.CarKey" then return false end
    local script=ScriptManager.instance:getItem(A.itemType)
    if not script then return false end
    local icon=getTexture("media/textures/Item_VSCAircraftAccessCard.png")
    item:setModule("Base");item:setType("VSCAircraftAccessCard")
    item:setScriptItem(script);item:setRegistry_id(script)
    item:setWorldStaticModel("Base.VSCAccessCardGround")
    item:setWorldTexture("media/textures/Item_VSCAircraftAccessCard.png")
    item:setCustomColor(false)
    item:setColorRed(1);item:setColorGreen(1);item:setColorBlue(1)
    if icon then item:setTexture(icon);item:setIcon(icon) end
    if not item:isCustomName() then item:setName(label or getItemNameFromFullType(A.itemType)) end
    item:getModData().VSCAccessCard=true
    local container=item:getContainer()
    if container then container:setDrawDirty(true);container:setDirty(true) end
    if not isServer() then local world=item:getWorldItem();if world then world:updateSprite() end end
    return true
end
function A.label(v)
    local base=getItemNameFromFullType(A.itemType)
    local script=v:getScript();local name=script and script:getName()
    return name and base.." ("..getText("IGUI_VehicleName"..name)..")" or base
end
function A.step()
    local now=clock()
    for item,entry in pairs(A.pending) do
        if item:getFullType()~="Base.CarKey" then A.pending[item]=nil
        else
            local vehicle=A.locks[item:getKeyId()]
            if vehicle and vehicle:getKeyId()~=item:getKeyId() then vehicle=nil end
            local notice=A.notices[item:getID()]
            local matched=notice and notice.keyId==item:getKeyId()
            if vehicle or matched then
                local label=matched and notice.label or A.label(vehicle)
                if A.convert(item,label) then
                    if isServer() then
                        -- Initial native world/container packets may precede the next
                        -- tick. Clients transform that same item ID, without remove/add.
                        sendServerCommand("VSCAccessCards","convert",{id=item:getID(),keyId=item:getKeyId(),label=label})
                    end
                    A.pending[item]=nil
                end
            elseif entry.expires and now>entry.expires then A.pending[item]=nil
            elseif not entry.expires then entry.expires=now+5000 -- loading time is not world-tick time
            end
        end
    end
    for id,notice in pairs(A.notices) do if now>notice.expires then A.notices[id]=nil end end
end
if Events then
    for _,event in ipairs({"OnGameBoot","OnGameStart","OnServerStarted"}) do
        if Events[event] then Events[event].Add(A.install) end
    end
    if Events.OnTick then Events.OnTick.Add(A.step) end
    if Events.OnSpawnVehicleStart then Events.OnSpawnVehicleStart.Add(A.track) end
    if Events.OnSpawnVehicleEnd then Events.OnSpawnVehicleEnd.Add(A.track) end
    if Events.OnServerCommand then Events.OnServerCommand.Add(function(module,command,args)
        if module=="VSCAccessCards" and command=="convert" and type(args)=="table" and type(args.id)=="number" and type(args.keyId)=="number" then
            A.notices[args.id]={keyId=args.keyId,label=args.label,expires=clock()+10000}
        end
    end) end
end
return A
