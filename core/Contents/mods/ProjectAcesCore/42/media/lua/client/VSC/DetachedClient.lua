require "VSC/DetachedAdapter"
require "Vehicles/TimedActions/ISEnterVehicle"
require "Vehicles/TimedActions/ISExitVehicle"
require "ISUI/ISRadialMenu"
local A,B=VSC.DetachedAdapter,VSC.DetachedBodies
local pending={};local damageSeen={}
Events.OnServerCommand.Add(function(module,command,args)
    if module~='VSCDetached' or type(args)~='table' then return end
    if command=='transfer' and type(args.token)=='string' then pending[args.token]={args=args,at=getTimestampMs()}
    elseif command=='consume' and type(args.token)=='string' then
        for i=0,3 do local p=getSpecificPlayer(i);local v=p and p:getVehicle();local state=v and A.data(v)
            if state and state.token==args.token and v:getId()==args.vehicle then
                local item=p:getClothingItem_Back()
                if item and item:getID()==args.item then p:removeWornItem(item);p:setClothingItem_Back(nil);p:getInventory():Remove(item) end
            end
        end
    elseif command=='impact' and type(args.token)=='string' and VSC.Math.finite(args.damage) then
        for i=0,3 do
            local p=getSpecificPlayer(i);local v=p and p:getVehicle();local s=v and A.data(v)
            if s and s.token==args.token and v:getId()==args.vehicle and damageSeen[args.token]~=args.seq then
                damageSeen[args.token]=args.seq;p:getBodyDamage():ReduceGeneralHealth(VSC.Math.clamp(args.damage,0,100))
            end
        end
    end
end)
Events.OnTick.Add(function()
    local person=getPlayer();local vehicle=person and person:getVehicle();local profile=B.profile(vehicle)
    local state=profile and A.data(vehicle);local now=getTimestampMs()
    if profile and profile.passenger and state and state.phase=='chute' and vehicle:getDriver()==person
        and VSC.Settings and now>=(A.controlDue or 0) then
        local turn,drive=0,0
        if not isGamePaused() and not VSC.Settings.inputBlocked() then
            local input=VSC.Settings.input();turn=input.yaw~=0 and input.yaw or input.roll;drive=input.pitch
            -- Detached carriers intentionally never enter the aircraft flight registry.
            local id=person.getJoypadBind and person:getJoypadBind()
            local pad=JoypadState and JoypadState.players and JoypadState.players[person:getPlayerNum()+1]
            if id and id>=0 and pad and not pad.focus and isJoypadConnected(id) and JoypadAxis1d then
                local x=JoypadAxis1d.LeftStickX:getValue(id);local y=JoypadAxis1d.LeftStickY:getValue(id)
                if math.abs(x)>.15 then turn=x end;if math.abs(y)>.15 then drive=-y end
            end
        end
        if isClient() then sendClientCommand(person,'VSCDetached','steer',{turn=turn,drive=drive})
        else A.steer(person,turn,drive) end
        A.controlDue=now+100
    end
    for token,entry in pairs(pending) do
        local args=entry.args;local target=getVehicleById(args.target)
        for i=0,3 do
            local p=getSpecificPlayer(i);local source=p and p:getVehicle();local s=target and A.data(target)
            local matched=p and (args.personal and not source or source and source:getId()==args.source and source:getSeat(p)==args.seat)
            if matched and B.profile(target) and s and s.token==token then
                if args.personal and A.enterPersonal(p,target,args.item) or not args.personal and A.transferLocal(p,source,args.seat,target) then pending[token]=nil
                else sendClientCommand(p,'VSCDetached','transferFailed',{token=token});pending[token]=nil end
            end
        end
        if getTimestampMs()-entry.at>10000 then pending[token]=nil end
    end
end)
local enter=ISEnterVehicle.isValid
function ISEnterVehicle:isValid()
    if B.profile(self.vehicle) and not self.started then
        local s=A.data(self.vehicle)
        if not s or (s.phase~='landed' and s.phase~='floating') then return false end
    end
    return enter(self)
end
local valid=ISExitVehicle.isValid
function ISExitVehicle:isValid()
    if B.profile(self.character:getVehicle()) then return true end
    return valid(self)
end
local perform=ISExitVehicle.perform
local start=ISExitVehicle.start
function ISExitVehicle:start()
    -- These carriers have no vehicle exit animation to finish the timed action.
    if B.profile(self.character:getVehicle()) then self:forceComplete();return end
    return start(self)
end
function ISExitVehicle:perform()
    local v=self.character:getVehicle()
    if B.profile(v) then A.exitLocal(self.character);self.vehicle=v;ISBaseTimedAction.perform(self);return end
    return perform(self)
end
local function leave(p)
    if ISTimedActionQueue and ISTimedActionQueue.clear then ISTimedActionQueue.clear(p) end
    return A.exitLocal(p)
end
-- The normal E/gamepad path checks isStopped/isExitBlocked BEFORE the exit action.
-- Released bodies have no automotive outside position; use the same verified exit as force-leave.
local function hookExit()
    if not ISVehicleMenu or not ISVehicleMenu.onExit or A.normalExit==ISVehicleMenu.onExit then return end
    local old=ISVehicleMenu.onExit
    local wrapper=function(person,...)
        if person and B.profile(person:getVehicle()) then return leave(person) end
        return old(person,...)
    end
    ISVehicleMenu.onExit=wrapper;A.normalExit=wrapper
end
hookExit();Events.OnGameStart.Add(hookExit)
Events.OnFillWorldObjectContextMenu.Add(function(index,context)
    local p=getSpecificPlayer(index)
    if p and B.profile(p:getVehicle()) then context:addOption(getText('UI_VSC_ForceLeaveDetached'),p,leave) end
end)
local display=ISRadialMenu.addToUIManager
function ISRadialMenu:addToUIManager(...)
    local p=getPlayer();local v=p and p:getVehicle()
    if B.profile(v) and self==getPlayerRadialMenu(p:getPlayerNum()) then
        -- Keep vanilla sleep eligibility/disabled explanations, discard automotive controls.
        local sleeping={}
        local texture=getTexture('media/ui/vehicles/vehicle_sleep.png')
        for _,s in ipairs(self.slices or {})do if texture and s.texture==texture or s.command and ISVehicleMenu and s.command[1]==ISVehicleMenu.onSleep and ISVehicleMenu.onSleep then sleeping[#sleeping+1]=s end end
        self:clear()
        for _,s in ipairs(sleeping)do local c=s.command or {};self:addSlice(s.text,s.texture,c[1],c[2],c[3],c[4],c[5],c[6],c[7]) end
        self:addSlice(getText('UI_VSC_LeaveDetached'),getTexture('media/ui/vehicles/vehicle_exit.png'),leave,p)
    end
    return display(self,...)
end

-- Manual activation only, available from the worn item and an unassigned binding.
Events.OnFillInventoryObjectContextMenu.Add(function(index,context,items)
    local person=getSpecificPlayer(index);local allowed,profile,item=A.canDeployPersonal(person)
    if not allowed then return end
    for _,entry in ipairs(items) do
        local selected=instanceof(entry,'InventoryItem') and entry or entry.items and entry.items[1]
        if selected==item then context:addOption(getText('UI_VSC_DeployParachute'),person,A.requestPersonal);break end
    end
end)
local held=false
Events.OnTick.Add(function()
    local down=VSC.Settings and not VSC.Settings.inputBlocked() and VSC.Settings.down('parachute') or false
    if down and not held then A.requestPersonal(getPlayer()) end
    held=down
end)
