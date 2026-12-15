require 'VSC/Registry'

local function install()
    local mods=getActivatedMods and getActivatedMods()
    if not mods or not mods:contains('rSemiTruck') then return end
    require 'TimedActions/MSW_ISLoadVehicle'
    local action=MSW_ISLoadVehicle
    if not action or action.vscAircraftGuard then return end
    local start,valid=action.isValidStart,action.isValid
    local function blocked(self)
        if not self.trailer or self.trailer:getScriptName()~='Base.SemiTrailerCartrailer'
            or not VSC.Registry.get(self.vehicle) then return false end
        if not self.vscBlockedNotice then
            self.vscBlockedNotice=true
            self.character:setHaloNote(getText('UI_VSC_W900AircraftBlocked'))
        end
        return true
    end
    function action:isValidStart()
        return not blocked(self) and (not start or start(self))
    end
    function action:isValid()
        return not blocked(self) and valid(self)
    end
    action.vscAircraftGuard=true
end

Events.OnGameStart.Add(install)
