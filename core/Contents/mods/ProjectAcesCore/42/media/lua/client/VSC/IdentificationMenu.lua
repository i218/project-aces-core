require "VSC/MenuModel"
require "VSC/Identification"
require "ISUI/ISTextBox"
local I=VSC.Identification
function I.prompt(player)
    local v=player and player:getVehicle()
    if not I.allowed(player,v) then return end
    local dialog
    dialog=ISTextBox:new(0,0,420,180,getText("UI_VSC_IdentificationPrompt"),I.code(v),player,
        function(person,button)
            if button.internal=="OK" and person:getVehicle()==v then I.request(person,dialog.entry:getText()) end
        end,player:getPlayerNum())
    dialog:initialise();dialog:addToUIManager()
    dialog.entry:setMaxTextLength(64)
    dialog:setValidateFunction(nil,function(_,text)return I.valid(text)end)
    if JoypadState and JoypadState.players[player:getPlayerNum()+1] and setJoypadFocus then setJoypadFocus(player:getPlayerNum(),dialog) end
end
function I.menu(context,player)
    local v=player and player:getVehicle()
    if not I.aircraft(v) then return end
    local root=context:addOption(getText("UI_VSC_Identification"),nil,nil)
    local sub=VSC.MenuModel.submenu(context);context:addSubMenu(root,sub)
    local function codeLabel()
        local code=I.code(v)
        return getText("UI_VSC_IdentificationCode",code~="" and code or getText("UI_VSC_IdentificationOff"))
    end
    local edit=sub:addOption(codeLabel(),player,I.prompt)
    edit.liveLabel=codeLabel
    edit.notAvailable=not I.allowed(player,v)
    local info=sub:addOption(getText("UI_VSC_IdentificationScope"),nil,nil);info.notAvailable=true
    local contacts=I.contacts(v)
    if #contacts==0 then local row=sub:addOption(getText("UI_VSC_IdentificationEmpty"),nil,nil);row.notAvailable=true end
    for _,contact in ipairs(contacts)do
        local function contactLabel()
            local relation=getText(I.classify(v,contact.vehicle)=="friendly" and "UI_VSC_IdentificationFriendly" or "UI_VSC_IdentificationUnknown")
            return getText("UI_VSC_IdentificationContact",tostring(contact.id),relation)
        end
        local row=sub:addOption(contactLabel(),nil,nil);row.notAvailable=true;row.liveLabel=contactLabel
    end
end
