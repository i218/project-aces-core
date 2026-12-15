require 'VSC/Registry'
require 'TimedActions/ISEatFoodAction'

VSC.AircraftSmoking={wrapped=setmetatable({},{__mode='k'})}
local S=VSC.AircraftSmoking

function S.vehicle(character)
    local v=character and character:getVehicle()
    return v and VSC.Registry.get(v) and v or nil
end

function S.allowed(character,lighter)
    local vehicle=S.vehicle(character)
    if not vehicle then return true end
    local options=SandboxVars and SandboxVars.VehicleSystemsCore
    if not options or options.AllowAircraftSmoking~=true then return false end
    if not lighter then return true end
    local seat=vehicle:getSeat(character)
    return options.AircraftCigaretteLighter==true and (seat==0 or seat==1) and vehicle:getBatteryCharge()>0
end

function S.smokable(item)
    return item and item.hasTag and item:hasTag(ItemTag.SMOKABLE)
end

local function guard(owner,name,predicate)
    local original=owner and owner[name]
    if type(original)~='function' or S.wrapped[original] then return end
    local function wrapped(action,...)
        if not predicate(action) then return false end
        return original(action,...)
    end
    owner[name]=wrapped;S.wrapped[wrapped]=true
end

function S.install()
    local eat=ISEatFoodAction
    local new=eat.new
    if not S.wrapped[new] then
        local function wrapped(self,character,item,...)
            local action=new(self,character,item,...)
            if S.vehicle(character) and S.smokable(item) then action.carLighter=S.allowed(character,true) end
            return action
        end
        eat.new=wrapped;S.wrapped[wrapped]=true
    end
    local function food(action)
        if not S.vehicle(action.character) or not S.smokable(action.item) then return true end
        return S.allowed(action.character,action.carLighter==true)
    end
    local function canStart(action)
        if not food(action) then return false end
        if not S.vehicle(action.character) or not S.smokable(action.item) then return true end
        return action.carLighter or action.openFlame or not action.item:getRequireInHandOrInventory() or action:getRequiredItem()~=nil
    end
    guard(eat,'isValidStart',canStart)
    guard(eat,'start',canStart)
    for _,method in ipairs({'isValid','complete','eat'}) do guard(eat,method,food) end
    local function car(action)
        return S.allowed(action.character,true)
    end
    local function stove(action)
        return S.allowed(action.character,false)
    end
    for _,method in ipairs({'isValid','complete'}) do
        guard(IsCarLighting,method,car)
        guard(IsCarSmoking,method,car)
        guard(IsStoveLighting,method,stove)
        guard(IsStoveSmoking,method,stove)
        guard(IDNALTakeCigarette,method,function(action)return S.allowed(action.character,action.useCar==true)end)
    end
    if isClient() or not isServer() then
        for name,lighter in pairs({OnCarSmoking=true,IDNALOnSubMenu=true,IDNALOnStoveSmoking=false,IDNALOnLighterSmoking=false}) do
            local original=_G[name]
            if type(original)=='function' and not S.wrapped[original] then
                local function wrapped(character,...)
                    if S.allowed(character,lighter) then return original(character,...) end
                end
                _G[name]=wrapped;S.wrapped[wrapped]=true
            end
        end
        local pack=IDNALStartPackSmoking
        if type(pack)=='function' and not S.wrapped[pack] then
            local function wrapped(character,item,heat,useCar,...)
                if S.allowed(character,useCar==true) then return pack(character,item,heat,useCar,...) end
            end
            IDNALStartPackSmoking=wrapped;S.wrapped[wrapped]=true
        end
    end
end
S.install()
Events.OnGameStart.Add(S.install)
if Events.OnServerStarted then Events.OnServerStarted.Add(S.install) end
