require 'VSC/OperatorManual'
require "VSC/MenuModel"
require "VSC/StoreRelease"
require "VSC/TextSymbols"
require "VSC/FormationLights"
require "VSC/SmokePods"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISContextMenu"
require "VSC/Runtime"
require "VSC/FleetMenu"
require "VSC/MovementIndicator"
require "VSC/AvionicsAdapter"
require "VSC/IdentificationMenu"
require "VSC/CockpitDebug"
require "VSC/DebugMechanics"
local HUD=ISPanel:derive("VSCPrototypeHUD")
VSC.HUD=HUD
local T=VSC.TextSymbols
function HUD:createChildren()
    ISPanel.createChildren(self)
    self.menuButton=ISButton:new(self.width-112,8,102,24,getText("UI_VSC_Menu"),self,HUD.openMenu)
    self.menuButton:initialise();self.menuButton:instantiate();self:addChild(self.menuButton)
end
function HUD:openMenu(button)
    local player=getPlayer()
    return HUD.showMenu(player,button:getAbsoluteX(),button:getAbsoluteY()+button:getHeight())
end
function HUD.fillMenu(context,player)
    if not player or not VSC.Runtime.vehicleId then return end
    local r=VSC.Runtime
    if r.debugAllowed() then
        local option=context:addOption(getText("UI_VSC_DebugMenu"),nil,nil)
        local debugMenu=VSC.MenuModel.submenu(context);context:addSubMenu(option,debugMenu)
        debugMenu:addOption(getText(r.bench and "UI_VSC_SwitchFlight" or "UI_VSC_SwitchLab"),r,
            function(runtime,bench) if runtime.debugAllowed() then runtime.setBench(bench) end end,not r.bench)
        debugMenu:addOption(getText("UI_VSC_Diagnostics"),r,r.logDiagnostics)
        debugMenu:addOption(getText("UI_VSC_DebugMechanics"),player,VSC.DebugMechanics.open)
        VSC.CockpitDebug.launchMenu(debugMenu,player)
        VSC.CockpitDebug.menu(debugMenu,player)
        VSC.CockpitDebug.flightModeMenu(debugMenu,player)
        if VSC.FleetMenu then VSC.FleetMenu.options(debugMenu,true) end
    end
    if r.adminAllowed() then
        local option=context:addOption(getText("UI_VSC_AdminMenu"),nil,nil)
        local adminMenu=VSC.MenuModel.submenu(context);context:addSubMenu(option,adminMenu)
        adminMenu:addOption(getText(r.armed and "UI_VSC_Disarm" or "UI_VSC_Arm"),r,r.toggleArmed)
        if VSC.FleetMenu then VSC.FleetMenu.options(adminMenu,false) end
    end
    context:addOption(getText(r.direct and "UI_VSC_EnableAssist" or "UI_VSC_DisableAssist"),r,r.toggleAssist)
    local dash=VSC.Dashboard and VSC.Dashboard.panels[player:getPlayerNum()]
    if not dash then context:addOption(getText("UI_VSC_Lights"),r,r.toggleLights)end
    local v=getPlayer() and getPlayer():getVehicle();local d=VSC.Registry.get(v)
    if not dash and d and d.retraction then context:addOption(getText(VSC.RetractableGear.down(v,d) and "UI_VSC_RetractGear" or "UI_VSC_ExtendGear"),r,r.toggleGear) end
    local electronicsRow=context:addOption(getText("UI_VSC_Electronics"),nil,nil)
    local electronics=VSC.MenuModel.submenu(context);context:addSubMenu(electronicsRow,electronics)
    if d and d.navigationLights then electronics:addOption(getText(VSC.NavigationLights.selected(v,d) and "UI_VSC_NavigationOff" or "UI_VSC_NavigationOn"),r,r.toggleNavigationLights) end
    if d and d.formationLights then electronics:addOption(getText(VSC.FormationLights.selected(v,d) and "UI_VSC_FormationOff" or "UI_VSC_FormationOn"),player,VSC.FormationLights.toggle) end
    local systems=v and VSC.AircraftSystems and VSC.AircraftSystems.get(v)
    if d and d.smokePods and #VSC.SmokePods.loaded(v,d.smokePods)>0 then
        local active=VSC.SmokePods.selected(v,d.smokePods);local available=false
        for _,entry in ipairs(VSC.SmokePods.loaded(v,d.smokePods))do
            available=available or VSC.SmokePods.remaining(entry,d.smokePods)>0
        end
        local key=active and 'UI_VSC_SmokeOff'or not available and 'UI_VSC_SmokeEmpty'or 'UI_VSC_SmokeOn'
        local row=context:addOption(getText(key),player,VSC.SmokePods.toggle)
        row.notAvailable=not active and (not available or v:getBatteryCharge()<=0)
    end
    if systems and systems.hud and systems.hud.configurable then
        local option=electronics:addOption(getText('UI_VSC_HUDSettings'),nil,nil)
        local sub=VSC.MenuModel.submenu(electronics);electronics:addSubMenu(option,sub)
        for _,kind in ipairs({'waterline','path'})do
            local row=sub:addOption(getText(kind=='path' and 'UI_VSC_HUDPath' or 'UI_VSC_HUDWaterline'),kind,VSC.Settings.toggleHUDMarker)
            row.checkMark=VSC.Settings.hudMarker(kind)
        end
        for _,kind in ipairs({'brightness','scale'}) do
            local value=VSC.Settings.hudStyle();if kind=='scale' then local _,scale=VSC.Settings.hudStyle();value=math.floor(scale*100+.5) end
            local title=getText(kind=='brightness' and 'UI_VSC_HUDBrightness' or 'UI_VSC_HUDScale')..': '..tostring(value)..'%'
            local row=sub:addOption(title,nil,nil);local values=VSC.MenuModel.submenu(sub);sub:addSubMenu(row,values)
            local choices=kind=='brightness' and {0,25,50,75,100,125,150,175,200} or {50,75,90,100,110,125,150}
            for _,n in ipairs(choices) do values:addOption(tostring(n)..'%',kind,function(k,x)VSC.Settings.setHUDStyle(k,x)end,n) end
        end
    end
    if VSC.Countermeasures and VSC.Countermeasures.menu then VSC.Countermeasures.menu(context,player) end
    if VSC.Dashboard then VSC.Dashboard.menu(context,player) end
    if VSC.StoreRelease then VSC.StoreRelease.menu(context,player)end
    if VSC.Identification then VSC.Identification.menu(context,player) end
    if VSC.OperatorManual then VSC.OperatorManual.menu(context,player)end
    local service=systems and systems.separations
    if service and service.canEject(player)then context:addOption(getText("UI_VSC_Eject"),player,service.request)end
    return context
end
function HUD.menuModel(player)
    return HUD.fillMenu(VSC.MenuModel.new(player and player:getPlayerNum()or 0),player)
end
function HUD.showMenu(player,x,y)
    if not player or not VSC.Runtime.vehicleId then return end
    local context=HUD.fillMenu(ISContextMenu.get(player:getPlayerNum(),x,y),player)
    if JoypadState and JoypadState.players and JoypadState.players[player:getPlayerNum()+1] and setJoypadFocus then
        local focus=JoypadState.players[player:getPlayerNum()+1].focus
        context.origin=focus~=context and focus or nil
        context.mouseOver=1
        if VSC.Gamepad then VSC.Gamepad.ready=false end
        setJoypadFocus(player:getPlayerNum(),context)
        player:setJoypadIgnoreAimUntilCentered(true)
    end
    return context
end
local function number(value,decimals)
    if not VSC.Math.finite(value) then return T.missing end
    if math.abs(value)<.5*10^-(decimals or 1) then value=0 end
    return string.format("%."..(decimals or 1).."f",value)
end
local function degrees(value) return value and math.deg(value) end
local function compass(value)
    if not VSC.Math.finite(value) then return T.missing end
    return string.format("%03d",math.floor(math.deg(value)+.5)%360)
end
function HUD.instrumentRows(i)
    i=i or {};local a=i.attitude or {}
    local rows={
        "ATT  P "..number(degrees(a.pitch))..T.degree.." / B "..number(degrees(a.roll))..T.degree,
        "HDG "..compass(i.headingRad)..T.degree.." / TRK "..compass(i.trackRad)..T.degree,
        "GS "..number(i.groundSpeedMps and i.groundSpeedMps*3.6/1.852).." kt / AIR* "..number(i.modelAirspeedMps and i.modelAirspeedMps*3.6/1.852).." kt",
        "ALT "..number(i.altitudeM).." m / AGL "..number(i.aglM).." m",
        "V/S "..number(i.verticalSpeedMps).." m/s / FPA "..number(degrees(i.flightPathRad))..T.degree,
        "TURN "..number(degrees(i.turnRateRadS))..T.degree.."/s / DRIFT "..number(degrees(i.driftRad))..T.degree,
        "AOA "..number(degrees(i.alphaRad))..T.degree.." / SLIP "..number(degrees(i.sideslipRad))..T.degree,
        "Nz "..number(i.normalG,2).." g / Ny "..number(i.lateralG,2).." g",
        "FUEL "..number(i.fuelFraction and i.fuelFraction*100).."% / "..number(i.totalFuelKg or i.internalFuelKg,0).." kg",
        "RPM "..number(i.engineRpm,0).." / ENG "..number(i.engineCondition,0).."%",
        "BAT "..number(i.batteryFraction and i.batteryFraction*100,0).."% / MASS "..number(i.massKg,0).." kg",
        "IAS "..T.missing.." / MACH "..number(i.mach,2).." / AIR*: SIM",
    }
    if i.flaperons then rows[#rows+1]="FLAPS "..number(degrees(i.flaperons.leftRad),0).." / "..number(degrees(i.flaperons.rightRad),0)..T.degree.."  "..tostring(i.flaperons.mode or "CLEAN") end
    if i.ailerons then rows[#rows+1]="AIL "..number(degrees(i.ailerons.leftRad),0).." / "..number(degrees(i.ailerons.rightRad),0)..T.degree.."  "..tostring(i.ailerons.mode or "AUTO") end
    if i.lef then rows[#rows+1]="LEF "..number(degrees(i.lef.positionRad),0)..T.degree.."  "..tostring(i.lef.mode or "AUTO") end
    if i.afterburner~=nil then rows[#rows+1]="AB "..string.format("%.0f%%",i.afterburner*100).." / THR "..string.format("%.1f",(i.thrustN or 0)/1000).." kN" end
    return rows
end
function HUD:drawInstruments(i)
    if self.width<800 then return end
    local rows=HUD.instrumentRows(i)
    local manager=getTextManager and getTextManager()
    local fontHeight=manager and manager:getFontHeight(UIFont.Small) or 16
    local step=math.max(22,fontHeight+4)
    local requiredWidth=math.max(810,self.width)
    if manager then
        for _,text in ipairs(rows) do requiredWidth=math.max(requiredWidth,510+manager:MeasureStringX(UIFont.Small,text)+12) end
    end
    local requiredHeight=math.max(327,self.height,40+(#rows-1)*step+fontHeight+12)
    if self.width~=requiredWidth then
        if self.setWidth then self:setWidth(requiredWidth) else self.width=requiredWidth end
    end
    if self.height~=requiredHeight then
        if self.setHeight then self:setHeight(requiredHeight) else self.height=requiredHeight end
    end
    if self.menuButton then
        if self.menuButton.setX then self.menuButton:setX(self.width-112) else self.menuButton.x=self.width-112 end
    end
    self:drawText("AVIONICS",510,10,1,.8,.3,1,UIFont.Small)
    for index,text in ipairs(rows) do self:drawText(text,510,40+(index-1)*step,.8,.9,1,1,UIFont.Small) end
end

function HUD.stallText(warning)
    return getText("UI_VSC_StallWarning").." | AoA "..string.format("%.0f",math.deg(warning.alpha))..T.degree
end
require "VSC/DashboardHost"
VSC.DashboardHost.bind(HUD)
