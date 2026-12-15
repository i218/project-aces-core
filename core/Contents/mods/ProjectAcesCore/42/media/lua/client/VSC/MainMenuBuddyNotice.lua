require 'ISUI/ISPanel'
require 'ISUI/ISTickBox'
require 'VSC/Settings'

if VSC.MainMenuBuddyNotice then return end
local N={}
VSC.MainMenuBuddyNotice=N
local Panel=ISPanel:derive('VSCMainMenuBuddyNotice')
local font=UIFont.Small

local function available()
    return VSCRegisterAircraftPhysics and VSCSetJavaIsometric
end

function N.close()
    local panel=N.panel
    if not panel then return end
    panel:setVisible(false)
    panel.owner:removeChild(panel)
    N.panel=nil
end

function Panel:dismiss(_,selected)
    if not selected then return end
    VSC.Settings.dismissBuddyNotice()
    N.close()
end

function Panel:createChildren()
    local checkbox=ISTickBox:new(12,10,self.width-24,24,'',self,Panel.dismiss)
    checkbox:initialise()
    checkbox:addOption(getText('UI_VSC_HideBuddyNotice'))
    self:addChild(checkbox)
    self.checkbox=checkbox
end

function Panel:prerender()
    if available() or VSC.Settings.hideBuddyNotice() then N.close();return end
    local show=self.owner:getIsVisible() and self.owner.bottomPanel and self.owner.bottomPanel:getIsVisible()
    self.checkbox:setVisible(show==true)
    if not show then return end
    -- Leave room for other mods' top-right buttons, even after a resize.
    local screenWidth=getCore():getScreenWidth()
    local width=math.min(410,screenWidth-32)
    self:setX(math.max(16,screenWidth-width-16-280))
    self:setWidth(width)
    self.checkbox:setWidth(width-24)
    local text=getText('UI_VSC_BuddyNotice');local tm=getTextManager()
    local lines,line={},''
    for word in text:gmatch('%S+') do
        local nextLine=line=='' and word or line..' '..word
        if line~='' and tm:MeasureStringX(font,nextLine)>width-24 then
            lines[#lines+1]=line;line=word
        else line=nextLine end
    end
    lines[#lines+1]=line
    local lineHeight=tm:getFontHeight(font)
    local checkboxY=12+#lines*lineHeight
    self.checkbox:setY(checkboxY)
    self:setHeight(checkboxY+lineHeight+12)
    ISPanel.prerender(self)
    for i,value in ipairs(lines) do self:drawText(value,12,8+(i-1)*lineHeight,1,1,1,1,font) end
end

function N.attach()
    local main=MainScreen and MainScreen.instance
    if not main or main.inGame or available() or VSC.Settings.hideBuddyNotice() then N.close();return end
    if N.panel and N.panel.owner==main then return end
    N.close()
    local panel=Panel:new(0,16,410,60)
    panel.owner=main
    panel:initialise()
    main:addChild(panel)
    N.panel=panel
end

Events.OnMainMenuEnter.Add(N.attach)
Events.OnGameStart.Add(N.close)
