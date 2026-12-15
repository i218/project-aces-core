require 'VSC/AircraftSmoking'
require 'Vehicles/ISUI/ISVehicleMenu'
require 'ISUI/ISInventoryPaneContextMenu'

local S=VSC.AircraftSmoking
local function install()
    S.install()
    local original=ISVehicleMenu.showRadialMenu
    if S.radialInstalled or type(IDNALCheckInventoryForCigarette)~='function' then return end
    local function wrapped(player,...)
        if not S.vehicle(player) then return original(player,...) end
        local menu=getPlayerRadialMenu(player:getPlayerNum())
        local wasVisible=menu:isReallyVisible()
        local add,display=menu.addSlice,menu.addToUIManager
        local priorAdd,priorDisplay=rawget(menu,'addSlice'),rawget(menu,'addToUIManager')
        local requested=false
        -- IDNAL checks visibility after the stock builder. Draw once after both
        -- builders return so its own check cannot close the menu it just opened.
        menu.addToUIManager=function()requested=true end
        if not S.allowed(player,true) then
            local label=getText('ContextMenu_CarLighter')
            menu.addSlice=function(self,text,texture,command,...)
                if command and (command==OnCarSmoking or command==IDNALOnSubMenu) or
                   type(text)=='string' and (text==label or text:sub(1,#label+1)==label..':') then return end
                return add(self,text,texture,command,...)
            end
        end
        local ok,result=pcall(original,player,...)
        menu.addSlice,menu.addToUIManager=priorAdd,priorDisplay
        if not ok then error(result) end
        if requested and not wasVisible then
            local radial=VSC.AircraftRadialMenu
            if radial and not radial.buildPlayer then radial.add(menu,player) end
            display(menu)
        end
        return result
    end
    S.radialInstalled=true
    ISVehicleMenu.showRadialMenu=wrapped
end

local function checkInventory(playerIndex,context,items)
    local player=getSpecificPlayer(playerIndex)
    if not S.vehicle(player) then return end
    local entry=items and items[1]
    local item=entry
    if type(entry)=='table' and entry.items then item=entry.items[1] end
    if not (S.smokable(item) or item and IDNALIsSmokable and IDNALIsSmokable(item)) then return end
    local label=getText('ContextMenu_Smoke')
    local lighter=getText('ContextMenu_CarLighter')
    for _,option in ipairs(context.options or {}) do
        if option.name==label or option.name and option.name:sub(1,#label+2)==label..' (' then
            if not S.allowed(player,false) then
                option.notAvailable=true
            elseif not S.allowed(player,true) and option.name==label..' ('..lighter..')' then
                local types=item:getRequireInHandOrInventory()
                if not types and item:getType()=='CigarettePack' then
                    local loose=instanceItem('Base.CigaretteSingle')
                    types=loose and loose:getRequireInHandOrInventory()
                end
                local portable
                for i=0,(types and types:size() or 0)-1 do
                    local kind=moduleDotType(item:getModule(),types:get(i))
                    portable=player:getInventory():getFirstTypeEvalRecurse(kind,function(tool)return tool:getCurrentUsesFloat()>0 end)
                    if portable then break end
                end
                option.name=label
                option.notAvailable=portable==nil
                option.target=nil
                option.onSelect=function()
                    if item:getType()=='CigarettePack' and IDNALStartPackSmoking then IDNALStartPackSmoking(player,item,nil,false)
                    else ISInventoryPaneContextMenu.eatItem(item,1,playerIndex) end
                end
            end
        end
    end
end

install()
Events.OnGameStart.Add(install)
Events.OnFillInventoryObjectContextMenu.Add(checkInventory)
