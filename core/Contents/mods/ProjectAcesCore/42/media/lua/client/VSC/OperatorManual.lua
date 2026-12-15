require 'VSC/FlightTuning'
require 'VSC/Registry'
require 'ISUI/ISPanel'
require 'VSC/AircraftSystems'
VSC.OperatorManual={}
local M=VSC.OperatorManual
local Panel=ISPanel:derive('VSCOperatorManual')
local font=UIFont.Small
function M.profile(player)
 local v=player and player:getVehicle();local p=VSC.AircraftSystems.get(v)
 return v and v:getDriver()==player and p and p.manual,v
end
function M.blocking()
 if M.panel then return true end
 if not M.closedAt then return false end
 local elapsed=getTimestampMs()-M.closedAt
 if elapsed<0 or elapsed>=300 then M.closedAt=nil;return false end
 return true
end
function M.close()
 local panel=M.panel;if not panel then return end
 M.panel=nil;M.closedAt=getTimestampMs()
 pcall(function()panel:setVisible(false);panel:removeFromUIManager()end)
 local data=JoypadState and JoypadState.players[panel.player:getPlayerNum()+1]
 if data and data.focus==panel and setJoypadFocus then setJoypadFocus(panel.player:getPlayerNum(),nil)end
end
function M.open(player)
 local config,vehicle=M.profile(player);if not config or type(config.pages)~='table'or #config.pages==0 then return false end
 M.close()
 local panel=Panel:new(player,vehicle,config);panel:initialise();panel:instantiate()
 panel:setAlwaysOnTop(true);panel:setWantKeyEvents(true);panel:addToUIManager();panel:bringToTop();M.panel=panel
 local data=JoypadState and JoypadState.players[player:getPlayerNum()+1]
 if data and setJoypadFocus then setJoypadFocus(player:getPlayerNum(),panel)end
 return true
end
function M.menu(context,player)
 if M.profile(player)then context:addOption(getText('UI_VSC_OperatorManual'),player,M.open)end
end
function M.hints(vehicle)
 local weapons={{heading=true,text='UI_VSC_ManualWeapons'}}
 if VSC.Missiles and VSC.Missiles.config(vehicle)then weapons[#weapons+1]={text='UI_VSC_HintMissiles',formatKeys={'nextTarget','missile'}}end
 if VSC.Bombs and VSC.Bombs.config(vehicle)then weapons[#weapons+1]={text='UI_VSC_HintBombs',formatKeys={'weapon','missile'}}end
 return {title='UI_VSC_Hints',columns={
  {{heading=true,text='UI_VSC_Hints'},{text='UI_VSC_HintCard'},{text='UI_VSC_HintGear'},{text='UI_VSC_HintEscape'}},
  {{heading=true,text='UI_VSC_ManualSettings'},{text='UI_VSC_BuddyNotice'},{text='UI_VSC_HintControls'},{text='UI_VSC_SettingsLocation'}},weapons}}
end
function Panel:new(player,vehicle,config)
 local o=ISPanel.new(self,0,0,getCore():getScreenWidth(),getCore():getScreenHeight())
 o.player=player;o.vehicle=vehicle;o.config=config;o.pages={}
 for _,page in ipairs(config.pages)do o.pages[#o.pages+1]=page end
 o.pages[#o.pages+1]=M.hints(vehicle)
 o.page=1;o.scroll=0;o.openedAt=getTimestampMs();return o
end
function Panel:change(delta)
 self.page=(self.page-1+delta+#self.pages)%#self.pages+1;self.scroll=0;self.plan=nil
end
local function wrap(value,width)
 local lines={};local line='';local tm=getTextManager()
 for word in tostring(value):gmatch('%S+')do
  local candidate=line=='' and word or line..' '..word
  if line~='' and tm:MeasureStringX(font,candidate)>width then lines[#lines+1]=line;line=word else line=candidate end
 end
 if line~=''then lines[#lines+1]=line end
 return lines
end
function M.performance(vehicle)
 local d=vehicle and VSC.Registry.get(vehicle)
 if not d or not d.flight then return nil end
 VSC.FlightTuning.apply(d)
 local mass=vehicle:getMass();local c=d.flight.takeoffCalibration
 local speed=d.flight.takeoffSpeedKmh
 if speed and c and c.referenceMassKg and mass>0 then speed=speed*math.sqrt(mass/c.referenceMassKg)end
 local function number(v)return VSC.Math.finite(v)and getText('UI_VSC_ManualSpeed',string.format('%.0f',v))or getText('UI_VSC_ManualUnknown')end
 local maximum=VSC.FlightTuning.maximum(d,mass)
 local requested=VSC.FlightTuning.resolve(d,'TakeoffSpeedKmh')
 local limit=VSC.FlightTuning.resolve(d,'MaxSpeedKmh')
 return {takeoff={number(speed),requested>0 and number(requested)or getText('UI_VSC_ManualProfile')},
  maximum={maximum>0 and number(maximum)or getText('UI_VSC_ManualUnlimited'),limit>0 and number(limit)or getText('UI_VSC_ManualUnlimited')}}
end
function M.rows(page,vehicle)
 local columns={};local performance
 for i,column in ipairs(page.columns)do
  local rows={};columns[i]=rows
  for _,entry in ipairs(column)do
   local value
   if entry.metric then
    performance=performance or M.performance(vehicle)or {}
    local pair=performance[entry.metric]or {getText('UI_VSC_ManualUnknown'),getText('UI_VSC_ManualUnknown')}
    value=getText(entry.text,pair[1],pair[2])
   elseif entry.formatKeys then
    local keys={};for _,id in ipairs(entry.formatKeys)do keys[#keys+1]=VSC.Settings.keyName(id)end
    value=getText(entry.text,unpack(keys))
   else value=getText(entry.text)end
   if entry.keys then
    local keys={};for _,id in ipairs(entry.keys)do keys[#keys+1]=VSC.Settings.keyName(id)end
    value=table.concat(keys,' / ')..'  |  '..value
   elseif entry.pad then value=VSC.Settings.padButton(entry.pad)..'  |  '..value end
   rows[#rows+1]={value=value,heading=entry.heading}
  end
 end
 return columns
end
function M.arrange(columns,width,lineHeight)
 local plans={};local maximum=0
 for i,rows in ipairs(columns)do
  local y=0;local list={};plans[i]=list
  for _,row in ipairs(rows)do
   y=y+(row.heading and 16 or 8)
   for _,line in ipairs(wrap(row.value,width-26))do list[#list+1]={text=line,y=y,heading=row.heading};y=y+lineHeight end
   y=y+(row.heading and 10 or 2)
  end
  maximum=math.max(maximum,y+14)
 end
 return plans,maximum
end
function Panel:drawCard()
 if self.player:getVehicle()~=self.vehicle or self.vehicle:getDriver()~=self.player then M.close();return end
 local n=self.player:getPlayerNum();local core=getCore()
 local left=getPlayerScreenLeft and getPlayerScreenLeft(n)or 0;local top=getPlayerScreenTop and getPlayerScreenTop(n)or 0
 local sw=getPlayerScreenWidth and getPlayerScreenWidth(n)or core:getScreenWidth()
 local sh=getPlayerScreenHeight and getPlayerScreenHeight(n)or core:getScreenHeight()
 self:setWidth(core:getScreenWidth());self:setHeight(core:getScreenHeight())
 local w=math.floor(math.min(1560,sw*.94));local h=math.floor(sh*.92)
 local x=math.floor(left+(sw-w)/2);local y=math.floor(top+(sh-h)/2)
 self.card={x=x,y=y,w=w,h=h}
 self:drawRect(left,top,sw,sh,.65,0,0,0)
 self:drawRect(x,y,w,h,1,.025,.055,.075);self:drawRectBorder(x,y,w,h,1,.3,.65,.7)
 self:drawRect(x+2,y+2,w-4,6,1,.7,.78,.4)
 self:drawText(getText(self.config.title),x+22,y+20,.84,.91,.75,1,UIFont.Large)
 self:drawText(getText(self.pages[self.page].title),x+22,y+57,.4,.85,.87,1,UIFont.Medium)
 local columnWidth=(w-48)/3;local bodyY=y+94;local bodyH=h-154
 local now=getTimestampMs()
 if not self.plan or self.planWidth~=w or now<(self.planAt or 0)or now-(self.planAt or 0)>=1000 then
  local rows=M.rows(self.pages[self.page],self.vehicle);local signature={tostring(w),tostring(getTextManager():getFontHeight(font))}
  for _,column in ipairs(rows)do for _,row in ipairs(column)do signature[#signature+1]=row.value end end
  signature=table.concat(signature,'\n')
  if not self.plan or signature~=self.signature then self.plan,self.contentHeight=M.arrange(rows,columnWidth,getTextManager():getFontHeight(font)+3);self.signature=signature end
  self.planAt=now;self.planWidth=w
 end
 self.scroll=math.max(-math.max(0,self.contentHeight-bodyH),math.min(0,self.scroll))
 self:setStencilRect(x+12,bodyY,w-24,bodyH)
 for i,column in ipairs(self.plan)do
  local cx=x+16+(i-1)*columnWidth
  self:drawRect(cx,bodyY,columnWidth-8,bodyH,1,.015,.035,.045)
  self:drawRectBorder(cx,bodyY,columnWidth-8,bodyH,.8,.13,.32,.36)
  for _,line in ipairs(column)do
   local py=bodyY+self.scroll+line.y
   if py>=bodyY-20 and py<=bodyY+bodyH then
    if line.heading then self:drawRect(cx+8,py-3,columnWidth-24,getTextManager():getFontHeight(font)+6,.8,.12,.25,.28)end
    self:drawText(line.text,cx+13,py,line.heading and .87 or .6,line.heading and .9 or .86,line.heading and .62 or .8,1,font)
   end
  end
 end
 self:clearStencilRect()
 self:drawText('<  '..tostring(self.page)..' / '..tostring(#self.pages)..'  >',x+22,y+h-42,.85,.9,.65,1,UIFont.Medium)
 for i,line in ipairs(wrap(getText('UI_VSC_ManualFooter'),w-195))do
  if i<=2 then self:drawText(line,x+180,y+h-44+(i-1)*(getTextManager():getFontHeight(font)+1),.6,.75,.78,1,font)end
 end
end
function Panel:prerender()
 local ok,err=pcall(Panel.drawCard,self)
 if not ok then
  pcall(function()self:clearStencilRect()end);M.close()
  if M.error~=tostring(err)then M.error=tostring(err);print('[VSC] operator manual: '..M.error)end
 end
end
function Panel:render()end
function Panel:onMouseDown()return true end
function Panel:onMouseUp(mx,my)
 if getTimestampMs()-self.openedAt<150 then return true end
 local c=self.card;if not c then return true end
 if my>=c.y+c.h-55 and my<=c.y+c.h and mx>=c.x and mx<=c.x+170 then self:change(mx<c.x+80 and -1 or 1)
 elseif mx<c.x or mx>c.x+c.w or my<c.y or my>c.y+c.h then M.close()end
 return true
end
function Panel:onRightMouseDown()return true end
function Panel:onRightMouseUp()return true end
function Panel:onMouseWheel(delta)self.scroll=self.scroll+delta*36;return true end
function Panel:isKeyConsumed()return true end
function Panel:onKeyRelease(key)
 if key==Keyboard.KEY_ESCAPE then M.close()
 elseif key==Keyboard.KEY_RIGHT or key==Keyboard.KEY_NEXT then self:change(1)
 elseif key==Keyboard.KEY_LEFT or key==Keyboard.KEY_PRIOR then self:change(-1)end
end
function Panel:onJoypadDown(button)if button==Joypad.BButton then M.close()elseif button==Joypad.AButton then self:change(1)end end
function Panel:onJoypadDirLeft()self:change(-1)end
function Panel:onJoypadDirRight()self:change(1)end
function Panel:onJoypadDirUp()self.scroll=self.scroll+72 end
function Panel:onJoypadDirDown()self.scroll=self.scroll-72 end
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(M.close)end
M.Panel=Panel
return M
