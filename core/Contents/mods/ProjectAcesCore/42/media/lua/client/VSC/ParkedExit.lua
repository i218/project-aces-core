require 'VSC/Parking'
require 'VSC/Registry'
require 'VSC/Simulation/Ground'
require 'Vehicles/ISUI/ISVehicleMenu'
require 'Vehicles/TimedActions/ISExitVehicle'
VSC.ParkedExit={}
local E=VSC.ParkedExit
function E.ready(v)
    local d=VSC.Registry.get(v)
    if not d or not d.ground or not VSC.Parking.get(v) then return false end
    local indicated=v:getCurrentSpeedKmHour()
    if not VSC.Math.finite(indicated) or math.abs(indicated)>.8 then return false end
    local temp=Vector3f.new();local velocity=v:getLinearVelocity(temp)
    local speed=velocity:x()^2+velocity:y()^2+velocity:z()^2
    if not VSC.Math.finite(speed) or speed>.25^2 then return false end
    local u=v:getUpVector(temp);local up=VSC.Math.v(u:x(),u:y(),u:z())
    if up.y<.7 then return false end
    return VSC.Ground.contact(v,d,up,VSC.Math.v(0,0,0))==true
end
local valid=ISExitVehicle.isValid
function ISExitVehicle:isValid()
    local v=self.character:getVehicle()
    if E.ready(v) then self.vehicle=v;return true end
    return valid(self)
end
local function install()
    if ISVehicleMenu.onExit==E.hook then return end
    local original=ISVehicleMenu.onExit
    E.hook=function(p,seat,...)
        local v=p and p:getVehicle()
        if not E.ready(v) then return original(p,seat,...)end
        if p:isBlockMovement() then return end
        local menu=getPlayerRadialMenu(p:getPlayerNum());if menu and menu:isReallyVisible() then menu:undisplay()end
        v:updateHasExtendOffsetForExit(p)
        seat=seat or v:getSeat(p)
        if v:isExitBlocked(p,seat) then
            local other=ISVehicleMenu.getBestSwitchSeatExit(p,v,seat)
            if not other then v:updateHasExtendOffsetForExitEnd(p);return end
            ISTimedActionQueue.add(ISSwitchVehicleSeat:new(p,other));seat=other
        end
        -- Keep native door unlock/open, exit animation, obstacle checks and
        -- exit packets. Only the parked micro-speed gate is relaxed.
        return ISVehicleMenu.onExitAux(p,seat)
    end
    ISVehicleMenu.onExit=E.hook
end
install();Events.OnGameStart.Add(install)
