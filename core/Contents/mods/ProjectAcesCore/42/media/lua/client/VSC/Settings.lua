require "PZAPI/ModOptions"
require "VSC/Math"
require "VSC/Gamepad"
require "VSC/FlightHardware"
VSC.Settings={}
local S=VSC.Settings
local options=PZAPI.ModOptions:create("VehicleSystemsCore","UI_VSC_SettingsGeneral")
local controls=PZAPI.ModOptions:create("VehicleSystemsCoreControls","UI_VSC_SettingsControls")
S.options=controls
options:addDescription("UI_VSC_SettingsDescription")
local menuBrand=options:addTickBox("mainMenuBrand","UI_VSC_MainMenuBrand",true)
function S.mainMenuBrand()return menuBrand:getValue()==true end
local hideBuddyNotice=options:addTickBox('hideBuddyNotice','UI_VSC_HideBuddyNotice',false)
function S.hideBuddyNotice()return hideBuddyNotice:getValue()==true end
function S.dismissBuddyNotice()
    hideBuddyNotice:setValue(true)
    PZAPI.ModOptions:save()
end
local luaIsometric=options:addTickBox("luaIsometric","UI_VSC_LuaIsometric",true,"UI_VSC_LuaIsometricTooltip")
function S.luaIsometric()return luaIsometric:getValue()==true end
local javaIsoHeight=options:addTickBox('javaIsoHeight','UI_VSC_JavaIsoHeight',true,'UI_VSC_JavaIsoHeightTooltip')
local javaIsoTerrain=options:addTickBox('javaIsoTerrain','UI_VSC_JavaIsoTerrain',true,'UI_VSC_JavaIsoTerrainTooltip')
function S.javaIsometric()return javaIsoHeight:getValue()==true,javaIsoTerrain:getValue()==true end
options:addTitle('UI_VSC_AudioTitle')
local muteMenuBackground=options:addTickBox('muteMenuBackground','UI_VSC_MuteMenuBackground',true)
function S.muteMenuBackground()return muteMenuBackground:getValue()==true end
local engineAudio=options:addSlider('aircraftEngineVolume','UI_VSC_EngineVolume',0,100,1,75)
local windAudio=options:addSlider('aircraftWindVolume','UI_VSC_WindVolume',0,100,1,60)
local effectsAudio=options:addSlider('aircraftEffectsVolume','UI_VSC_EffectsVolume',0,100,1,80)
function S.audioLevels()
 local M=VSC.Math
 return {engine=M.clamp(M.number(engineAudio:getValue()) or 75,0,100)/100,
  wind=M.clamp(M.number(windAudio:getValue()) or 60,0,100)/100,effects=M.clamp(M.number(effectsAudio:getValue()) or 80,0,100)/100}
end
options:addTitle('UI_VSC_HUDSettings')
local stableFiltering=options:addTickBox('cockpitStableFiltering','UI_VSC_CockpitStableFiltering',false,'UI_VSC_CockpitStableFilteringTooltip')
function S.cockpitStableFiltering()return stableFiltering:getValue()==true end
local hudBrightness=options:addSlider('hudBrightness','UI_VSC_HUDBrightness',0,200,25,150)
local hudScale=options:addSlider('hudScale','UI_VSC_HUDScale',50,150,5,100)
local hudWaterline=options:addTickBox('hudWaterline','UI_VSC_HUDWaterline',true)
local hudPath=options:addTickBox('hudPath','UI_VSC_HUDPath',true)
function S.hudMarker(kind)
 return (kind=='path' and hudPath or hudWaterline):getValue()==true
end
function S.toggleHUDMarker(kind)
 local option=kind=='path' and hudPath or hudWaterline
 option:setValue(not option:getValue())
 if PZAPI.ModOptions.save then PZAPI.ModOptions:save() end
end
function S.hudStyle()
 local M=VSC.Math
 return math.floor(M.clamp(M.number(hudBrightness:getValue()) or 150,0,200)/25+.5)*25,M.clamp(M.number(hudScale:getValue()) or 100,50,150)/100
end
function S.setHUDStyle(kind,value)
 if not VSC.Math.finite(value) then return false end
 if kind=='brightness' then hudBrightness:setValue(math.floor(VSC.Math.clamp(value,0,200)/25+.5)*25)
 elseif kind=='scale' then hudScale:setValue(VSC.Math.clamp(value,50,150)) else return false end
 if PZAPI.ModOptions.save then PZAPI.ModOptions:save() end
 return true
end
options:addTitle("UI_VSC_Dash_Title")
local dashboardStyle=options:addComboBox('dashboardStyle','UI_VSC_Dash_Style')
for i,key in ipairs({'Hybrid','Analog','Glass','Strip'}) do dashboardStyle:addItem('UI_VSC_Dash_'..key,i==1) end
local dashboardScale=options:addSlider('dashboardScale','UI_VSC_Dash_Scale',75,150,5,100)
local drawerOpacity=options:addSlider('dashboardDrawerOpacity','UI_VSC_Dash_DrawerOpacity',0,100,1,70)
function S.dashboardDrawerOpacity()return VSC.Math.clamp(tonumber(drawerOpacity:getValue()) or 70,0,100)/100 end
function S.dashboardScale()return VSC.Math.clamp(VSC.Math.number(dashboardScale:getValue())or 100,75,150)/100 end
function S.dashboardStyle()
    local value=VSC.Math.number(dashboardStyle:getValue())
    return value and value==math.floor(value) and value>=1 and value<=4 and value or 1
end
controls:addTitle("UI_VSC_Bindings")
local bindings={
    {"parachute","UI_VSC_DeployParachute",0},
    {"gear","UI_VSC_GearBinding",0},
    {"flares","UI_VSC_FlareBinding",Keyboard.KEY_NUMPAD0},
    {"fire","UI_VSC_FireBinding",Keyboard.KEY_SPACE},
    {"missile","UI_VSC_MissileBinding",Keyboard.KEY_B or 0},
    {"weapon","UI_VSC_WeaponCycle",Keyboard.KEY_C or 0},
    {"nextTarget","UI_VSC_TargetBinding",Keyboard.KEY_TAB or 0},
    {"pitchUp","UI_VSC_PitchUp",Keyboard.KEY_S},
    {"pitchDown","UI_VSC_PitchDown",Keyboard.KEY_W},
    {"rollLeft","UI_VSC_RollLeft",Keyboard.KEY_A},
    {"rollRight","UI_VSC_RollRight",Keyboard.KEY_D},
    {"yawLeft","UI_VSC_YawLeft",Keyboard.KEY_NUMPAD4},
    {"yawRight","UI_VSC_YawRight",Keyboard.KEY_NUMPAD6},
    {"throttleUp","UI_VSC_ThrottleUp",Keyboard.KEY_ADD},
    {"throttleDown","UI_VSC_ThrottleDown",Keyboard.KEY_SUBTRACT},
    {"groundBrake","UI_VSC_GroundBrake",Keyboard.KEY_NUMPAD5},
    {"groundReverse","UI_VSC_GroundReverse",0},
}
for _,binding in ipairs(bindings) do controls:addKeyBind(binding[1],binding[2],binding[3]) end
controls:addTitle("UI_VSC_PadTitle")
controls:addTickBox("padEnabled","UI_VSC_PadEnabled",true,"UI_VSC_PadDescription")
controls:addSlider("padDeadZone","UI_VSC_PadDeadZone",.05,.35,.01,.12)
local response=controls:addComboBox("padResponse","UI_VSC_PadResponse")
for i,key in ipairs({"Linear","Gentle","Precise"}) do response:addItem("UI_VSC_Pad"..key,i==2) end
local defaults={menu=6,brake=8,gear=1,level=1,view=7,fire=2,missile=3,nextTarget=5,weapon=4}
local padNames={"UI_VSC_Unbound","UI_VSC_PadButtonA","UI_VSC_PadButtonB","UI_VSC_PadButtonX","UI_VSC_PadButtonY","UI_VSC_PadButtonL3","UI_VSC_PadButtonR3","UI_VSC_PadButtonDown","UI_VSC_PadButtonUp"}
for _,action in ipairs({"menu","gear","level","view","brake","fire","missile","nextTarget","weapon"}) do
    local option=controls:addComboBox("pad_"..action,"UI_VSC_Pad_"..action)
    for i,name in ipairs(padNames) do option:addItem(name,i==defaults[action]) end
end
controls:addTitle("UI_VSC_Inversion")
for _,axis in ipairs({"pitch","roll","yaw","throttle"}) do
    controls:addTickBox("invert_"..axis,"UI_VSC_Invert_"..axis,false)
end
-- The native loader looks in the dictionary, while the UI and save writer use data.
-- Old section IDs still load their saved values. The next save writes the new page.
for id,option in pairs(controls.dict) do options.dict[id]=option end
VSC.FlightHardware.addOptions(controls)
options:addTitle("UI_VSC_TelemetryTitle")
local telemetry=options:addComboBox("telemetry","UI_VSC_TelemetryMode","UI_VSC_TelemetryTooltip")
telemetry:addItem("UI_VSC_TelemetryOff",true)
telemetry:addItem("UI_VSC_TelemetryNormal")
telemetry:addItem("UI_VSC_TelemetryDetailed")
local fullImpulseLog
if isDebugEnabled and isDebugEnabled() then
    fullImpulseLog=options:addTickBox("fullImpulseLog","UI_VSC_FullImpulseLog",false,"UI_VSC_FullImpulseLogTooltip")
end
function S.fullImpulseLog()
    return isDebugEnabled and isDebugEnabled()==true and fullImpulseLog~=nil and fullImpulseLog:getValue()==true or false
end
function S.telemetryMode()
    local selected=VSC.Math.number(telemetry:getValue())
    if selected and selected==math.floor(selected) and selected>=1 and selected<=3 then return selected-1 end
    return 0
end
function S.syncTelemetry()
    if VSC.FlightRecorder then VSC.FlightRecorder.configure(S.telemetryMode()) end
end
function S.key(id)
    local option=controls:getOption(id)
    local key=option and VSC.Math.number(option:getValue())
    if key and key>=0 and key<=255 and key==math.floor(key) then return key end
    return 0
end
function S.weaponRadialKey()
    if KeybindId and KeybindId.RELOAD_WEAPON then return getCore():getKey(KeybindId.RELOAD_WEAPON) end
    return Keyboard.KEY_R or 0
end
function S.down(id)
    local key=S.key(id)
    if key<=0 or S.inputBlocked()then return false end
    if id=='missile' and key==S.weaponRadialKey() then return false end
    -- Native isKeyDown suppresses keys for even a read-only stale text focus,
    -- while Core.isDoingTextEntry correctly rejects that same focus. Keep our
    -- explicit menu/chat/editable-text gate, then read the actual key state.
    if GameKeyboard and GameKeyboard.isKeyDownRaw then
        local raw=GameKeyboard.isKeyDownRaw(key)
        if raw and not isKeyDown(key)and not S.rawMismatchLogged then
            S.rawMismatchLogged=true;print('[VSC] recovered aircraft key input from native text-focus filter')
        end
        return raw
    end
    return isKeyDown(key)
end
-- S/pitchUp must request nose-up; the solver uses negative local-X torque for it.
-- Keep the existing roll/yaw baseline. Inversion remains a user preference.
local axisDirection={pitch=1,roll=-1,yaw=-1}
function S.orient(axis,value)
    value=value*(axisDirection[axis] or 1)
    if controls:getOption("invert_"..axis):getValue()==true then value=-value end
    return value
end
function S.axis(axis,positive,negative)
    local value=(S.down(positive) and 1 or 0)-(S.down(negative) and 1 or 0)
    return S.orient(axis,value)
end
function S.input()
    local input={pitch=S.axis("pitch","pitchUp","pitchDown"),roll=S.axis("roll","rollRight","rollLeft"),
        yaw=S.axis("yaw","yawRight","yawLeft"),throttleDelta=S.axis("throttle","throttleUp","throttleDown"),
        brake=S.down("groundBrake"),reverse=S.down("groundReverse") and S.key("groundReverse")~=S.key("flares"),
        zero=S.down("throttleUp") and S.down("throttleDown"),
        throttleHeld=S.down("throttleUp") or S.down("throttleDown"),lift=0}
    return VSC.Gamepad and VSC.Gamepad.merge(input) or input
end
function S.padEnabled() return controls:getOption("padEnabled"):getValue()==true end
function S.padButton(action)
    local option=controls:getOption("pad_"..action)
    local n=option and VSC.Math.number(option:getValue())
    return n and n==math.floor(n) and VSC.Gamepad.buttonNames[n] or "None"
end
function S.padLabel(action)
    local name=S.padButton(action)
    return ({None=getText("UI_VSC_Unbound"),LeftStick="L3",RightStick="R3"})[name] or name
end
function S.padConfig()
    local dead=VSC.Math.number(controls:getOption("padDeadZone"):getValue()) or .12
    local n=VSC.Math.number(response:getValue())
    return {deadZone=VSC.Math.clamp(dead,.05,.35),power=({1,1.5,2})[n or 0] or 1.5}
end
function S.keyName(id)
    local key=S.key(id)
    if key==0 then return getText("UI_VSC_Unbound") end
    return tostring(getKeyName(key))
end
function S.inputBlocked()
    if VSC.OperatorManual and VSC.OperatorManual.blocking()then return true end
    if ISChat and ISChat.focused then return true end
    if MainOptions and MainOptions.instance and MainOptions.instance:getIsVisible() then return true end
    return getCore():isDoingTextEntry()
end
-- Older releases saved the default A/menu binding. Free the cannon button
-- without stealing any explicitly occupied alternative controller button.
function S.reconcilePadBindings()
    local weapon=controls:getOption('pad_weapon');local gear=controls:getOption('pad_gear')
    -- Migrate the previous default, retaining explicitly remapped alternatives.
    if weapon:getValue()==9 then weapon:setValue(4)end
    if weapon:getValue()==4 and gear:getValue()==4 then gear:setValue(1)end
    local missile=controls:getOption('pad_missile');local brake=controls:getOption('pad_brake')
    if missile:getValue()~=1 and missile:getValue()==brake:getValue()then brake:setValue(8)end
    local menu=controls:getOption('pad_menu');local fire=controls:getOption('pad_fire')
    if menu:getValue()~=fire:getValue()or fire:getValue()==1 then return end
    local used={}
    for _,id in ipairs({'gear','level','view','brake','fire'})do local option=controls:getOption('pad_'..id);used[option:getValue()]=true end
    for _,candidate in ipairs({6,7})do if not used[candidate]then menu:setValue(candidate);return end end
    menu:setValue(1)
end
function S.load()
    PZAPI.ModOptions:load()
    -- Older releases used R for launch. Preserve other custom bindings.
    if S.key('missile')==Keyboard.KEY_R and S.key('missile')==S.weaponRadialKey()
        and Keyboard.KEY_B~=S.weaponRadialKey() then
        controls:getOption('missile'):setValue(Keyboard.KEY_B)
    end
    S.reconcilePadBindings()
    VSC.FlightHardware.refresh()
    telemetry:setValue(S.telemetryMode()+1) -- Invalid/old persistence fails closed.
    S.syncTelemetry()
end
function controls:apply()
    S.rawMismatchLogged=nil
    S.reconcilePadBindings()
    VSC.FlightHardware.refresh()
end
function options:apply()
    S.syncTelemetry()
    if VSC.MainMenuBrand then VSC.MainMenuBrand.attach() end
    if VSC.MainMenuBuddyNotice then VSC.MainMenuBuddyNotice.attach() end
    -- Presentation/audio options must not reset flight controls or the throttle.
    -- Keyboard bindings are read live after vanilla saves the UI values.
end
Events.OnGameStart.Add(S.load)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(S.load)end
