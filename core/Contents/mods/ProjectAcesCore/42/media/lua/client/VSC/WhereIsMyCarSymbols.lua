require "VSC/Registry"

local function classify(original)
    return function(vehicle)
        if VSC.Registry.get(vehicle) then return "AcesAircraft" end
        return original(vehicle)
    end
end

local registered=false
local function install()
    if registered then return end
    local mods=getActivatedMods and getActivatedMods()
    if not mods or not mods:contains("twistdwimc") or not VSCInstallWhereIsMyCarSymbol then return end
    local ok, installed=pcall(VSCInstallWhereIsMyCarSymbol,classify)
    if not ok or not installed then return end
    local symbols=MapSymbolDefinitions.getInstance()
    if not symbols:getSymbolById("TTF_WIMC_TRACK_AcesAircraft") then
        symbols:addTexture("TTF_WIMC_TRACK_AcesAircraft","media/ui/VSC/MapAircraft.png","Symbols")
    end
    registered=true
end

Events.OnGameBoot.Add(install)
Events.OnCreatePlayer.Add(install)
