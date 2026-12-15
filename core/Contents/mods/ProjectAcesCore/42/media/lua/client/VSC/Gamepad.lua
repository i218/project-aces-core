-- Native B42 controller input for the local aircraft pilot. No bridge dependency.
require "VSC/Math"
require "VSC/Registry"
VSC.Gamepad={wrappers=setmetatable({},{__mode="k"})}
local G,M=VSC.Gamepad,VSC.Math
G.actions={"fire","missile","nextTarget","weapon","menu","gear","level","view","brake"}
G.buttonNames={"None","A","B","X","Y","LeftStick","RightStick","DPadDown","DPadUp"}
function G.context(player)
    if not VSC.Settings or not VSC.Settings.padEnabled() then return end
    player=player or (getPlayer and getPlayer())
    -- Runtime currently owns getPlayer(), not arbitrary secondary local seats.
    if not player or player~=(getPlayer and getPlayer()) or not player.getJoypadBind then return end
    local vehicle=player:getVehicle()
    if not vehicle or vehicle:getDriver()~=player or not VSC.Registry.get(vehicle) then return end
    local id=M.number(player:getJoypadBind())
    if not id or id<0 or not isJoypadConnected or not isJoypadConnected(id) then return end
    local data=JoypadState and JoypadState.players and JoypadState.players[player:getPlayerNum()+1]
    if not data or data.id~=id then return end
    return player,vehicle,id,data
end
function G.action(button)
    for _,action in ipairs(G.actions) do
        local name=VSC.Settings.padButton(action)
        if name~="None" and JoypadButton and JoypadButton[name]==button then return action end
    end
end
local function axis(name,id,trigger)
    local api=JoypadAxis1d and JoypadAxis1d[name]
    if not api then return 0 end
    local value=M.number(api:getValue(id))
    if not value then return 0 end
    return trigger and M.clamp((value+1)/2,0,1) or M.clamp(value,-1,1)
end
local function down(name,id)
    return JoypadButton and JoypadButton[name] and JoypadButton[name]:isDown(id)==true or false
end
function G.curve(x,y,deadZone,power)
    local length=math.sqrt(x*x+y*y)
    if length<=deadZone then return 0,0 end
    local amount=((math.min(1,length)-deadZone)/(1-deadZone))^power
    return x/length*amount,y/length*amount
end
function G.reset() G.owner=nil;G.ready=false;G.bumperLevelHeld=true;G.stickChordHeld=true;G.pendingStick=nil end
function G.blocked(player,data)
    return data.focus~=nil or (isGamePaused and isGamePaused())
        or VSC.Settings.inputBlocked()
        or (player.isJoypadButtonsActive and not player:isJoypadButtonsActive())
end
function G.merge(input)
    local player,vehicle,id,data=G.context()
    if not player then G.reset();return input end
    local owner=tostring(vehicle:getId())..":"..tostring(id)
    if G.owner~=owner then G.owner=owner;G.ready=false;G.pendingStick=nil;G.stickChordHeld=true end
    local l3,r3=down('LeftStick',id),down('RightStick',id)
    if not l3 and not r3 then G.stickChordHeld=false end
    if G.blocked(player,data) then G.pendingStick=nil;G.stickChordHeld=true end
    if G.ready and l3 and r3 then
        G.pendingStick=nil
        if not G.stickChordHeld and VSC.Countermeasures then VSC.Countermeasures.request(player) end
        G.stickChordHeld=true
    elseif G.ready and G.pendingStick and (getTimestampMs and getTimestampMs() or 0)>=G.pendingStick.at then
        local pending=G.pendingStick;G.pendingStick=nil;G.runAction(player,pending.action)
    end
    local x,y=axis("LeftStickX",id),axis("LeftStickY",id)
    local rt,lt=axis("RightTrigger",id,true),axis("LeftTrigger",id,true)
    local config=VSC.Settings.padConfig()
    local brake=VSC.Settings.padButton("brake")
    local brakeDown=G.action(JoypadButton and JoypadButton[brake])=="brake" and down(brake,id)
    local fire=VSC.Settings.padButton("fire")
    local fireDown=G.action(JoypadButton and JoypadButton[fire])=="fire" and down(fire,id)
    local lb,rb=down("LeftBump",id),down("RightBump",id)
    if not lb or not rb then G.bumperLevelHeld=false end
    if G.blocked(player,data) then G.ready=false
    elseif not G.ready and math.sqrt(x*x+y*y)<=config.deadZone and rt<.08 and lt<.08 and not brakeDown and not fireDown and not lb and not rb then G.ready=true end
    if not G.ready then
        -- Menus do not disarm flight or discard its latched throttle. They only own input.
        return {pitch=0,roll=0,yaw=0,throttleDelta=0,brake=false,reverse=false,zero=false,throttleHeld=false,lift=0,gamepad=true}
    end
    x,y=G.curve(x,y,config.deadZone,config.power)
    local function prefer(key,value,axisName)
        value=VSC.Settings.orient(axisName,value)
        if math.abs(value)>math.abs(input[key] or 0) then input[key]=value end
    end
    prefer("pitch",y,"pitch");prefer("roll",x,"roll")
    prefer("yaw",(rb and 1 or 0)-(lb and 1 or 0),"yaw")
    rt=rt>.08 and (rt-.08)/.92 or 0;lt=lt>.08 and (lt-.08)/.92 or 0
    local neutral=rt>0 and lt>0
    prefer("throttleDelta",neutral and 0 or rt-lt,"throttle")
    local r=VSC.Runtime
    -- LT also opens the airbrake. During ground reverse it must release the wheel brakes.
    local reversing=r and r.body and r.body.grounded and (r.throttle or 0)<=0
    input.brake=input.brake or brakeDown or (lt>0 and not neutral and not reversing)
    input.zero=input.zero or neutral
    if input.zero then input.throttleDelta=0 end
    input.throttleHeld=input.throttleHeld or rt>0 or lt>0
    input.gamepad=true
    return input
end
function G.fireDown()
    local p,_,id,data=G.context()
    if not p or not G.ready or G.blocked(p,data) then return false end
    local name=VSC.Settings.padButton("fire")
    return G.action(JoypadButton and JoypadButton[name])=="fire" and down(name,id)
end
function G.press(player,button)
    if not player then return false end
    local p,_,id,data=G.context(player)
    if not p or G.blocked(p,data) then return false end
    local action=G.action(button)
    if button==JoypadButton.LeftBump or button==JoypadButton.RightBump then
        if down("LeftBump",id) and down("RightBump",id) then
            if G.ready and not G.bumperLevelHeld then VSC.Runtime.levelAircraft() end
            G.bumperLevelHeld=true
        else G.bumperLevelHeld=false end
        return true
    end
    if button==JoypadButton.LeftStick or button==JoypadButton.RightStick then
        if down('LeftStick',id) and down('RightStick',id) then
            G.pendingStick=nil
            if G.ready and not G.stickChordHeld and VSC.Countermeasures then VSC.Countermeasures.request(p) end
            G.stickChordHeld=true
        elseif action and G.ready then G.pendingStick={action=action,at=(getTimestampMs and getTimestampMs() or 0)+150} end
        return true
    end
    if not action then return false end
    return G.runAction(p,action)
end
function G.runAction(p,action)
    if action=="menu" then
        if VSC.Dashboard and VSC.Dashboard.focus and VSC.Dashboard.focus(p)then return true end
        if VSC.HUD and VSC.HUD.showMenu then
            local n=p:getPlayerNum()
            VSC.HUD.showMenu(p,getPlayerScreenLeft(n)+getPlayerScreenWidth(n)/2,getPlayerScreenTop(n)+getPlayerScreenHeight(n)/2)
        end
    elseif action=='weapon'then
        if VSC.Weapons then VSC.Weapons.request(p,'cycle')end
    elseif action=='missile' or action=='nextTarget' then
        local service=VSC.Weapons or VSC.Missiles
        if service then service.request(p,action=='missile' and 'launch' or 'next')end
    elseif action=="gear" then VSC.Runtime.toggleGear()
    elseif action=="level" then VSC.Runtime.levelAircraft()
    elseif action=="view" then
        if Viewpoint and Viewpoint.View and Viewpoint.View.cycle then Viewpoint.View.cycle() end
    end
    return true
end

function G.install()
    if ISButtonPrompt then
        for _,key in ipairs({"A","B","X","Y","LB","RB"}) do
            local method="set"..key.."Prompt"
            local original=ISButtonPrompt[method]
            local buttonName=({LB="LeftBump",RB="RightBump"})[key] or key
            if type(original)=="function" and not G.wrappers[original] then
                local wrapper=function(self,text,callback,...)
                    local player=type(self.player)=="number" and getSpecificPlayer(self.player)
                    if not player then return original(self,text,callback,...) end
                    local p,_,_,data=G.context(player)
                    if p and not G.blocked(p,data) then
                        local action=G.action(JoypadButton[buttonName])
                        local label=action and ("UI_VSC_Pad_"..action) or
                            (buttonName=="LeftBump" and "UI_VSC_PadYawLeft" or buttonName=="RightBump" and "UI_VSC_PadYawRight")
                        if label then return original(self,getText(label),nil) end
                    end
                    return original(self,text,callback,...)
                end
                G.wrappers[wrapper]=true;ISButtonPrompt[method]=wrapper
            end
        end
    end
    local cls=JoypadControllerData
    local original=cls and cls.onPressButtonNoFocus
    if type(original)~="function" or G.wrappers[original] then return end
    local wrapper=function(self,button,...)
        local data=self.joypad
        local player=data and type(data.player)=="number" and getSpecificPlayer(data.player)
        local _,_,id=G.context(player)
        if player and data.id==id and G.press(player,button) then return end
        local result=original(self,button,...)
        if player and data.id==id and G.blocked(player,data) then G.ready=false end
        return result
    end
    G.wrappers[wrapper]=true;cls.onPressButtonNoFocus=wrapper
end
G.install()
Events.OnGameStart.Add(G.install)
return G
