require 'VSC/ModelVisibility'

VSC.AircraftStorage={profiles={}}
local S=VSC.AircraftStorage
local V=VSC.ModelVisibility
local hidden={all=true}
local applied=setmetatable({},{__mode='k'})
local spawnProfile
local storageKey='VSCAircraftStorage'

local function storagePart(vehicle,profiles)
    local profile=profiles.transport or profiles.hangar
    return profile and profile.cover and vehicle:getPartById(profile.cover)
end

function S.register(script,profiles)
    S.profiles[script]=profiles
end

function S.mode(vehicle)
    -- The engine also runs fuel checks on unloaded VirtualVehicle objects.
    if not vehicle or not vehicle.getModData then return end
    local profiles=S.profiles[vehicle:getScriptName()]
    if not profiles then return end
    local part=storagePart(vehicle,profiles)
    local synchronized=part and part:getModData()[storageKey]
    if synchronized~=nil then return synchronized or nil end
    return vehicle:getModData()[storageKey]
end

-- Shared with third-party carriers that draw a stored aircraft from a manifest.
function S.presentation(script,mode)
    local profiles=S.profiles[script]
    return profiles and profiles[mode] or nil
end

function S.mask(profile,partId)
    local exact=profile.parts[partId]
    if exact then return exact end
    for _,prefix in ipairs(profile.prefixes)do
        if partId:sub(1,#prefix)==prefix then return hidden end
    end
end

function S.spawn(script,mode,create,...)
    local previous=spawnProfile
    spawnProfile={script=script,mode=mode}
    local ok,vehicle=pcall(create,...)
    spawnProfile=previous
    return ok,vehicle
end

local function initializingProfile(vehicle)
    local script=vehicle:getScriptName()
    local mode=S.mode(vehicle)
    if not mode and spawnProfile and spawnProfile.script==script then mode=spawnProfile.mode end
    return S.presentation(script,mode)
end

function S.initPart(vehicle,part,visible)
    local profile=initializingProfile(vehicle)
    if profile then
        local mask=S.mask(profile,part:getId())
        if mask then V.profile(part,mask)end
    end
    V.all(part,visible)
end

function S.apply(vehicle)
    local profile=S.presentation(vehicle:getScriptName(),S.mode(vehicle))
    local previous=applied[vehicle]
    if not profile and not previous then return end
    local script=vehicle:getScript()
    if previous and previous.profile==profile and previous.script==script then return end
    if previous then
        for part in pairs(previous.masked)do V.profile(part,nil)end
        if previous.cover then V.all(previous.cover,false)end
    end
    if not profile then applied[vehicle]=nil;return end
    local masked={}
    for index=0,vehicle:getPartCount()-1 do
        local part=vehicle:getPartByIndex(index)
        local mask=S.mask(profile,part:getId())
        if mask then V.profile(part,mask);masked[part]=true end
    end
    local cover=profile.cover and vehicle:getPartById(profile.cover)
    if cover then V.all(cover,true)end
    applied[vehicle]={profile=profile,script=script,masked=masked,cover=cover}
end

function S.initCover(vehicle,part)
    local profile=initializingProfile(vehicle)
    V.all(part,profile and profile.cover==part:getId() or false)
end

local function stopped(vehicle)
    return vehicle and not vehicle:isRemovedFromWorld() and not vehicle:isEngineRunning()
        and not vehicle:isEngineStarted() and not vehicle:isStarting() and math.abs(vehicle:getCurrentSpeedKmHour())<.5
end

local function empty(vehicle)
    for seat=0,vehicle:getMaxPassengers()-1 do if vehicle:getCharacter(seat)then return false end end
    return true
end

-- Fresh spawn sites are already validated and use this before any player can enter.
function S.initialize(vehicle,mode)
    if isClient() then return false end
    local profiles=S.profiles[vehicle:getScriptName()]
    if not profiles or mode~=nil and not profiles[mode] then return false end
    if S.mode(vehicle)==mode then return true end
    vehicle:getModData()[storageKey]=mode
    local part=storagePart(vehicle,profiles)
    if part then part:getModData()[storageKey]=mode or false end
    S.apply(vehicle)
    if isServer() and part then
        vehicle:transmitPartModData(part)
        vehicle:flagForHotSave()
    else
        vehicle:transmitModData()
    end
    return true
end

function S.set(vehicle,mode)
    if not stopped(vehicle) or not empty(vehicle) then return false end
    return S.initialize(vehicle,mode)
end

function S.canChange(player,vehicle,action)
    if not player or player:isDead() or player:getVehicle() or not stopped(vehicle) or not empty(vehicle) then return false end
    if math.floor(player:getZ())~=math.floor(vehicle:getZ())
        or (player:getX()-vehicle:getX())^2+(player:getY()-vehicle:getY())^2>49 then return false end
    local mode=S.mode(vehicle)
    if action=='hangar' then return mode=='hangar' end
    if action=='transport' then return mode=='transport' end
    if action~='pack' or mode then return false end
    local profile=S.presentation(vehicle:getScriptName(),'transport')
    return profile and (not profile.canPack or profile.canPack(vehicle)) or false
end

function S.change(player,vehicle,action)
    if not S.canChange(player,vehicle,action) then return false end
    return S.set(vehicle,action=='pack' and 'transport' or nil)
end

return S
