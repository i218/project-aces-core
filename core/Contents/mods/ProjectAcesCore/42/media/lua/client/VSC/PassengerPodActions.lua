require "Vehicles/TimedActions/ISEnterVehicle"
require "Vehicles/TimedActions/ISExitVehicle"
require "Vehicles/TimedActions/ISSwitchVehicleSeat"
require "VSC/AircraftSystems"
require "Vehicles/ISUI/ISVehicleMenu"
require "ISUI/ISRadialMenu"
local function pods(v)local s=VSC.AircraftSystems.get(v);return s and s.pods end
local function ours(v)return pods(v)~=nil end
local valid=ISEnterVehicle.isValid
function ISEnterVehicle:isValid()
    if ours(self.vehicle) and pods(self.vehicle).spec(self.seat) and not self.started and not pods(self.vehicle).canBoard(self.vehicle,self.seat) then return false end
    return valid(self)
end
local enter=ISEnterVehicle.start
function ISEnterVehicle:start()
    if ours(self.vehicle) and pods(self.vehicle).spec(self.seat) and not pods(self.vehicle).canBoard(self.vehicle,self.seat) then self:forceStop();return end
    return enter(self)
end
local exit=ISExitVehicle.isValid
function ISExitVehicle:isValid()
    local v=self.character:getVehicle()
    if ours(v) and pods(v).spec(v:getSeat(self.character)) then return true end
    return exit(self)
end
local start=ISExitVehicle.start
function ISExitVehicle:start()
    local v=self.character:getVehicle()
    if ours(v) and pods(v).spec(v:getSeat(self.character)) then self:forceComplete();return end
    return start(self)
end
local perform=ISExitVehicle.perform
function ISExitVehicle:perform()
    local v=self.character:getVehicle();local seat=v and v:getSeat(self.character)
    if ours(v) and pods(v).spec(seat) then
        pods(v).exitLocal(v,self.character,seat);self.vehicle=v;ISBaseTimedAction.perform(self);return
    end
    return perform(self)
end
local switch=ISSwitchVehicleSeat.isValid
function ISSwitchVehicleSeat:isValid()
    local v=self.character:getVehicle()
    if ours(v) and (pods(v).spec(self.seatFrom) or pods(v).spec(self.seatTo)) then return false end
    return switch(self)
end
local function leave(character)
    local v=character:getVehicle();local seat=v and v:getSeat(character)
    if ours(v) and pods(v).spec(seat) then
        if ISTimedActionQueue and ISTimedActionQueue.clear then ISTimedActionQueue.clear(character) end
        return pods(v).exitLocal(v,character,seat)
    end
end
-- Native onExit checks speed/door positions before creating the action.
-- A pod has its own verified exit and deliberately permits leaving in flight.
local hooked
local function hookExit()
    if not ISVehicleMenu or not ISVehicleMenu.onExit or ISVehicleMenu.onExit==hooked then return end
    local original=ISVehicleMenu.onExit
    hooked=function(character,...)
        local v=character and character:getVehicle()
        if ours(v) and pods(v).spec(v:getSeat(character)) then return leave(character) end
        return original(character,...)
    end
    ISVehicleMenu.onExit=hooked
end
hookExit();Events.OnGameStart.Add(hookExit)
Events.OnFillWorldObjectContextMenu.Add(function(index,context)
    local p=getSpecificPlayer(index);local v=p and p:getVehicle()
    if ours(v) and pods(v).spec(v:getSeat(p)) then context:addOption(getText('UI_VSC_LeavePod'),p,leave) end
end)
local display=ISRadialMenu.addToUIManager
function ISRadialMenu:addToUIManager(...)
    local p=getPlayer();local v=p and p:getVehicle()
    if ours(v) and self==getPlayerRadialMenu(p:getPlayerNum()) and pods(v).spec(v:getSeat(p)) then
        local sleeping={}
        for _,slice in ipairs(self.slices or {})do
            if slice.command and slice.command[1]==ISVehicleMenu.onSleep then sleeping[#sleeping+1]=slice end
        end
        self:clear()
        for _,slice in ipairs(sleeping)do local c=slice.command;self:addSlice(slice.text,slice.texture,c[1],c[2],c[3],c[4],c[5],c[6],c[7])end
        self:addSlice(getText('UI_VSC_LeavePod'),getTexture('media/ui/vehicles/vehicle_exit.png'),leave,p)
    end
    return display(self,...)
end
