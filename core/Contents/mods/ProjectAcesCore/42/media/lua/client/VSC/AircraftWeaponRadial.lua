require 'ISUI/ISFirearmRadialMenu'
require 'VSC/Weapons/Selection'
require 'VSC/SeatAccess'
require 'VSC/Settings'

local stock=ISFirearmRadialMenu
local pressed,repeatKey,released=stock.onKeyPressed,stock.onKeyRepeat,stock.onKeyReleased
local held
local visible

local function aircraft(player)
    local v=VSC.SeatAccess.cockpit(player)
    local d=v and VSC.Registry.get(v)
    return d and d.weapons and v
end

local function owns(menu)
    return visible and visible.menu==menu and visible.slices==menu.slices
end

local function show(frm,v)
    local player=frm.character
    if aircraft(player)~=v then return end
    local menu=getPlayerRadialMenu(frm.playerNum)
    local weapons=VSC.Weapons
    menu:clear()
    local mode=weapons.mode(v)
    local bomb=VSC.Bombs.config(v)
    for _,kind in ipairs(weapons.options(v)) do
        local label=VSC.Missiles.label(kind) or bomb.types[kind].label
        local icon=getTexture('media/ui/FirearmRadial_BulletsIntoFirearm.png')
        menu:addSlice((mode==kind and '✓ ' or '')..label,icon,function()
            if aircraft(player)==v then weapons.select(player,kind) end
        end)
    end
    local weapon=frm:getWeapon()
    if weapon then
        menu:addSlice(weapon:getDisplayName(),weapon:getTexture(),function()
            if aircraft(player)~=v or frm:getWeapon()~=weapon then return end
            frm:fillMenu()
            menu:addSlice(getText('UI_VSC_WeaponRadialBack'),nil,show,frm,v)
            visible={menu=menu,slices=menu.slices}
            frm:display()
        end)
    end
    if menu:isEmpty() then menu:addSlice(getText('UI_VSC_WeaponRadialEmpty'),nil) end
    visible={menu=menu,slices=menu.slices}
    frm:display()
end

-- Native keyboard callbacks register these functions on world entry.
-- Keep the normal reload delay/toggle and let stock own R everywhere else.
function stock.onKeyPressed(key)
    local player=getSpecificPlayer(0)
    local v=aircraft(player)
    if not getCore():isKey(KeybindId.RELOAD_WEAPON,key) then return pressed(key) end
    if not v then
        if visible and owns(visible.menu) and visible.menu:isReallyVisible() then visible.menu:undisplay() end
        held=nil;visible=nil
        return pressed(key)
    end
    held=nil
    if VSC.Settings.inputBlocked() or not stock.checkKey(key) then return end
    local menu=getPlayerRadialMenu(0)
    if menu:isReallyVisible() and owns(menu) then
        visible=nil
        menu:undisplay()
        return
    end
    held={vehicle=v,player=player,at=getTimestampMs(),key=key}
    if getCore():getOptionReloadRadialInstant() then stock.onKeyRepeat(key) end
end

function stock.onKeyRepeat(key)
    if not held or held.key~=key then
        if not (aircraft(getSpecificPlayer(0)) and getCore():isKey(KeybindId.RELOAD_WEAPON,key)) then return repeatKey(key) end
        return
    end
    if held.opened or aircraft(held.player)~=held.vehicle or VSC.Settings.inputBlocked() then return end
    local delay=getCore():getOptionReloadRadialInstant() and 0 or 500
    if getTimestampMs()-held.at<delay or getPlayerRadialMenu(0):isReallyVisible() then return end
    held.opened=true
    show(stock:new(held.player),held.vehicle)
end

function stock.onKeyReleased(key)
    if not held or held.key~=key then
        if not (aircraft(getSpecificPlayer(0)) and getCore():isKey(KeybindId.RELOAD_WEAPON,key)) then return released(key) end
        return
    end
    local state=held;held=nil
    local menu=getPlayerRadialMenu(0)
    if state.opened then
        if owns(menu) and not getCore():getOptionRadialMenuKeyToggle() then menu:undisplay();visible=nil end
    elseif not menu:isReallyVisible() and aircraft(state.player)==state.vehicle and not VSC.Settings.inputBlocked() then
        show(stock:new(state.player),state.vehicle)
    end
end

local function reset()
    held=nil;visible=nil
end
Events.OnGameStart.Add(reset)
if Events.OnDisconnect then Events.OnDisconnect.Add(reset) end
