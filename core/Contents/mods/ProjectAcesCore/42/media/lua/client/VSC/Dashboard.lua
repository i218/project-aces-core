require "ISUI/ISPanel"
require "ISUI/ISButton"
require "VSC/DashboardData"
require "VSC/DashboardGuard"
require "VSC/MenuModel"
require "Vehicles/ISUI/ISVehicleMenu"
VSC.Dashboard={state={collapsed=false,condition=false,menu=false,expanded={Powerplant=true}},panels={}}
local D,M=VSC.Dashboard,VSC.Math
local T=VSC.TextSymbols
local small=UIFont.NewSmall or UIFont.Small
local large=UIFont.Large or UIFont.Medium or small
local function tr(key)return getText('UI_VSC_Dash_'..key)end
local function num(value,n)
    if not M.finite(value) then return T.missing end
    if math.abs(value)<.5*10^-(n or 0) then value=0 end
    return string.format('%.'..(n or 0)..'f',value)
end
local function text(p,value,x,y,color,font)
    color=color or {0.87,0.92,0.83};p:drawText(tostring(value or T.missing),x,y,color[1],color[2],color[3],1,font or small)
end
local function fit(value,width,font)
    value=tostring(value or T.missing);local tm=getTextManager()
    if tm:MeasureStringX(font or small,value)<=width then return value end
    while #value>0 and tm:MeasureStringX(font or small,value..T.ellipsis)>width do
        local last=#value
        while last>1 and string.byte(value,last)>=128 and string.byte(value,last)<192 do last=last-1 end
        value=string.sub(value,1,last-1)
    end
    return value..T.ellipsis
end
local function viewport(p)
    local n=p and p:getPlayerNum() or 0;local c=getCore()
    return getPlayerScreenLeft and getPlayerScreenLeft(n) or 0,getPlayerScreenTop and getPlayerScreenTop(n) or 0,
        getPlayerScreenWidth and getPlayerScreenWidth(n) or c:getScreenWidth(),getPlayerScreenHeight and getPlayerScreenHeight(n) or c:getScreenHeight()
end
D.viewport=viewport
function D.radioPart(player)
    local vehicle=player and player:getVehicle()
    if not vehicle or vehicle:getDriver()~=player or not VSC.Registry.get(vehicle) or not vehicle.getPartCount then return end
    for i=0,vehicle:getPartCount()-1 do
        local part=vehicle:getPartByIndex(i)
        if part and part:getInventoryItem() and part.getDeviceData and part:getDeviceData()then return part end
    end
end
function D.radio(player)
    local part=D.radioPart(player)
    if not part or not ISVehicleMenu or not ISVehicleMenu.onSignalDevice then return false end
    ISVehicleMenu.onSignalDevice(player,part);return true
end
function D.toggleMenu(panel)
    D.state.menu=not D.state.menu
    if panel.menuPanel then panel.menuPanel.root=nil;panel.menuPanel.path={} end
    if D.state.menu and panel.joypadData and panel.menuPanel and setJoypadFocus then
        setJoypadFocus(panel.playerNum,panel.menuPanel)
    end
end
function D.style()return VSC.Settings and VSC.Settings.dashboardStyle and VSC.Settings.dashboardStyle() or 1 end
local function button(self,id,title,callback)
    local b=ISButton:new(0,0,40,20,title,self,callback);b:initialise();b:instantiate();self:addChild(b);b:setFont(small)
    b.backgroundColor={r=.055,g=.095,b=.12,a=1};b.backgroundColorMouseOver={r=.12,g=.32,b=.39,a=1};b.borderColor={r=.23,g=.43,b=.48,a=1};self.buttons[id]=b;return b
end
function D.createChildren(self)
    ISPanel.createChildren(self);self.buttons={};self.playerNum=0
    button(self,'fold','',function(panel) D.state.collapsed=not D.state.collapsed;D.layout(panel) end)
    button(self,'condition',tr('Condition'),function() D.state.condition=not D.state.condition end)
    button(self,'gear',tr('Gear'),function()VSC.Runtime.toggleGear()end)
    local gearTexture=getTexture('media/ui/VSC/GearUp.png')
    if gearTexture then
        local gear=self.buttons.gear;gear.vscGearIcon=true;gear:setTitle('');gear.tooltip=tr('Gear')
        local render=gear.render
        gear.render=function(b)
            render(b);local size=math.min(b.height-2,b.width-4)
            b:drawTextureScaled(b.vscGearTexture or gearTexture,(b.width-size)/2,(b.height-size)/2,size,size,1,1,1,1)
        end
    end
    button(self,'radio',tr('Radio'),function()D.radio(getPlayer())end)
    button(self,'lights',tr('Lights'),function()VSC.Runtime.toggleLights()end)
    button(self,'engine',tr('Start'),function()VSC.AircraftCardReader.engine(getPlayer())end)
    button(self,'card',tr('Card'),function()VSC.AircraftCardReader.toggle(getPlayer())end)
    self.menuButton=button(self,'menu',getText('UI_VSC_Menu'),function(panel)D.toggleMenu(panel)end)
    local foldRender=self.buttons.fold.render
    self.buttons.fold.render=function(b)
        foldRender(b);local s=self.scale or 1;b.scale=s;local x=b.width/2
        D.triangle(b,x,b.height/2,D.state.collapsed and 'up' or 'down')
    end
    self.buttons.card.render=function(b)
        local data=D.data;if not data then return end;local s=self.scale or 1
        local hover=b:isMouseOver() or b.joypadFocused
        b:drawRect(0,0,b.width,b.height,1,.025,.045,.055)
        b:drawRectBorder(0,0,b.width,b.height,1,hover and .4 or .16,hover and .88 or .35,hover and 1 or .4)
        -- A recessed reader, with the physical card protruding from its slot.
        local slot=b.width*.60
        b:drawRect(6*s,14*s,slot,4*s,1,.005,.012,.018)
        b:drawRect(7*s,14*s,slot-2*s,s,1,.25,.43,.48)
        if data.card.inserted then
            b:drawRect(7*s,13*s,22*s,6*s,1,.55,.68,.72)
            b:drawRect(10*s,15*s,5*s,2*s,1,.85,.70,.35)
            b:drawRect(20*s,15*s,6*s,s,1,.20,.32,.35)
        end
        b:drawText(fit(b.title,b.width-14*s),6*s,1*s,.69,.88,.92,1,small)
        b:drawRect(b.width-8*s,13*s,3*s,4*s,1,data.card.inserted and .25 or .7,data.card.inserted and 1 or .4,.3)
    end
    self.backgroundColor={r=0,g=0,b=0,a=0};self.borderColor={r=0,g=0,b=0,a=0};self.moveWithMouse=false;self.keepOnScreen=false
end
function D.layout(self)
    local player=getPlayer();local left,top,w,h=viewport(player)
    local fh=getTextManager():getFontHeight(small);local s=math.max(1,fh/12)*(VSC.Settings.dashboardScale and VSC.Settings.dashboardScale()or 1)
    s=math.min(s,math.max(.6,(w-8)/552));self.scale=s
    local key=table.concat({left,top,w,h,fh,s,D.state.collapsed and 1 or 0},':')
    if self.layoutKey==key then return end;self.layoutKey=key
    local height=(D.state.collapsed and 38 or 121)*s
    self:setWidth(552*s);self:setHeight(height);self:setX(left+(w-self.width)/2);self:setY(top+h-height)
    local x=8
    local positions={{'condition',56},{'gear',60},{'radio',56},{'lights',48},{'engine',57},{'card',100}}
    for _,entry in ipairs(positions) do
        local b=self.buttons[entry[1]];b:setX(x*s);b:setY(97*s);b:setWidth(entry[2]*s);b:setHeight(21*s);b:setVisible(not D.state.collapsed);x=x+entry[2]+5
    end
    local menu=self.buttons.menu;menu:setX(493*s);menu:setY(97*s);menu:setWidth(52*s);menu:setHeight(21*s);menu:setVisible(not D.state.collapsed)
    local fold=self.buttons.fold;fold:setX(529*s);fold:setY((D.state.collapsed and 8 or 0)*s);fold:setWidth(22*s);fold:setHeight((D.state.collapsed and 22 or 18)*s)
    fold:setTitle(D.state.collapsed and '^' or 'v') -- actual triangle is drawn below; no font-glyph dependency
    fold.textColor={r=0,g=0,b=0,a=0}
    fold.tooltip=tr(D.state.collapsed and 'Expand' or 'Collapse')
end
local function line(p,x,y,x2,y2,color)
    -- drawLine2's quad overload takes screen coordinates; DrawLine applies the panel origin.
    p:drawLine(nil,x,y,x2,y2,1,1,color[1],color[2],color[3])
end
function D.triangle(p,x,y,right)
    local s=math.max(1,p.scale or 1)
    for i=0,4 do
        if right==true or right=='right' or right=='left' then
            p:drawRect(x+(right=='left' and -1 or 1)*(i-2)*s,y-(4-i)*s,s,(9-2*i)*s,1,.72,.83,.63)
        else
            local half=right=='up' and i or 4-i
            p:drawRect(x-half*s,y+(i-2)*s,(half*2+1)*s,s,1,.72,.83,.63)
        end
    end
end
function D.pitchLadder(p,x,y,w,h,pitch,roll)
    if not M.finite(pitch) or not M.finite(roll) then return end
    local si,co=math.sin(roll),math.cos(roll)
    local fh=getTextManager():getFontHeight(small)
    local xmin,xmax,ymin,ymax=x+2,x+w-2,y+2,y+h-fh-3
    local color={.70,.85,.75}
    local function clipped(ax,ay,bx,by)
        local dx,dy=bx-ax,by-ay;local lo,hi=0,1
        for _,v in ipairs({{-dx,ax-xmin},{dx,xmax-ax},{-dy,ay-ymin},{dy,ymax-ay}})do
            if math.abs(v[1])<1e-8 then if v[2]<0 then return end
            else local t=v[2]/v[1];if v[1]<0 then lo=math.max(lo,t)else hi=math.min(hi,t)end end
        end
        if lo<=hi then line(p,ax+lo*dx,ay+lo*dy,ax+hi*dx,ay+hi*dy,color) end
    end
    for degrees=-90,90,10 do
        local offset=(pitch-math.rad(degrees))*h
        local cx,cy=x+w/2+si*offset,y+h/2+co*offset
        local half=(degrees%20==0 and .23 or .16)*w;local gap=.06*w
        clipped(cx-co*half,cy+si*half,cx-co*gap,cy+si*gap)
        clipped(cx+co*gap,cy-si*gap,cx+co*half,cy-si*half)
        if degrees~=0 and degrees%20==0 then
            local label=string.format('%+d',degrees);local tw=getTextManager():MeasureStringX(small,label)
            local tx,ty=cx+co*(half+2)-tw/2,cy-si*(half+2)-fh/2
            if tx>=xmin and tx+tw<=xmax and ty>=ymin and ty+fh<=ymax then text(p,label,tx,ty,color)end
        end
    end
end
function D.horizon(p,x,y,w,h,data,mono)
    local roll=data.roll;local pitch=data.pitch;local si,co=math.sin(roll),math.cos(roll)
    local sky=mono and {.10,.19,.13} or {.15,.26,.33};local ground=mono and {.16,.19,.12} or {.30,.26,.20}
    local steps=math.max(1,math.floor(w));local step=w/steps
    for k=0,steps-1 do
        local cut
        if math.abs(co)<.015 then cut=si*(k*step-w/2)<pitch*h and h or 0
        else cut=h/2+(pitch*h-si*(k*step-w/2))/co end
        cut=M.clamp(cut,0,h);local a,b=sky,ground;if co<0 then a,b=b,a end
        p:drawRect(x+k*step,y,step,cut,1,a[1],a[2],a[3]);p:drawRect(x+k*step,y+cut,step,h-cut,1,b[1],b[2],b[3])
    end
    D.pitchLadder(p,x,y,w,h,pitch,roll)
    p:drawRectBorder(x,y,w,h,1,.31,.39,.28)
    local c={.90,.79,.49};line(p,x+w*.12,y+h*.5,x+w*.4,y+h*.5,c);line(p,x+w*.6,y+h*.5,x+w*.88,y+h*.5,c)
    line(p,x+w*.4,y+h*.5,x+w*.45,y+h*.57,c);line(p,x+w*.45,y+h*.57,x+w*.55,y+h*.57,c);line(p,x+w*.55,y+h*.57,x+w*.6,y+h*.5,c)
    local heading=M.finite(data.heading) and string.format('%03d',math.floor(math.deg(data.heading)+.5)%360)..T.degree or T.missing
    p:drawTextCentre(heading,x+w/2,y+h-getTextManager():getFontHeight(small)-1,.8,.9,.76,1,small)
end
local function metric(p,label,value,unit,x,y,w,secondary)
    local s=p.scale;text(p,fit(label,w*s),x*s,y*s,{.60,.68,.56})
    text(p,fit(num(value)..(unit and ' '..unit or ''),w*s,large),x*s,(y+13)*s,nil,large)
    if secondary then text(p,fit(secondary,w*s),x*s,(y+43)*s,{.60,.68,.56}) end
end
local green,orange={.63,.78,.50},{1,.48,.12}
local function bar(p,x,y,w,value,color)
 local s=p.scale;p:drawRect(x*s,y*s,w*s,3*s,.3,.5,.6,.4)
 if M.finite(value)then p:drawRect(x*s,y*s,w*s*M.clamp(value/100,0,1),3*s,1,color[1],color[2],color[3])end
end
local function meter(p,label,value,x,y,w,color,caption)
 local s=p.scale;text(p,fit(caption or label..' '..num(value)..'%',w*s),x*s,y*s)
 bar(p,x,y+16,w,value,color or green)
end
local function throttleMeter(p,data,x,y,w)
 local ab=M.clamp(data.afterburner or 0,0,100)
 local caption=tr('Throttle')..' '..num(data.throttle)..'%'..(ab>0 and ' + AR '..num(ab)..'%' or '')
 local s=p.scale
 text(p,fit(tr('Throttle'),w*s),x*s,y*s,{.60,.68,.56})
 text(p,num(data.throttle)..'%'..(ab>0 and ' + AR '..num(ab)..'%'or ''),x*s,(y+12)*s,ab>0 and orange or nil)
 bar(p,x,y+26,w,ab>0 and ab or data.throttle,ab>0 and orange or green)
end
local function fuelMeter(p,data,x,y,w)
 local internal=data.internalFuel or data.fuel;local external=data.externalFuel
 local caption=tr('Fuel')..' '..num(internal)..'%'..(external~=nil and ' + '..num(external)..'%'or '')
 local s=p.scale;text(p,fit(tr('Fuel'),w*s),x*s,y*s,{.60,.68,.56})
 text(p,num(internal)..'%',x*s,(y+10)*s,green)
 if external~=nil then p:drawTextRight(num(external)..'%',(x+w)*s,(y+10)*s,orange[1],orange[2],orange[3],1,small)end
 bar(p,x,y+23,w,internal,green)
 if external~=nil then bar(p,x,y+27,w,external,orange)end
end
D.throttleMeter=throttleMeter;D.fuelMeter=fuelMeter
local function dial(p,label,value,maximum,x,y)
    local s=p.scale;local cx,cy=(x+42)*s,(y+29)*s;local r=27*s
    for k=0,12 do
        local a=math.rad(-220+k*260/12);local c={.53,.64,.45}
        line(p,cx+math.cos(a)*(r-4*s),cy+math.sin(a)*(r-4*s),cx+math.cos(a)*r,cy+math.sin(a)*r,c)
    end
    local a=math.rad(-220+M.clamp((value or 0)/maximum,0,1)*260);line(p,cx,cy,cx+math.cos(a)*r*.8,cy+math.sin(a)*r*.8,{.88,.92,.80})
    p:drawRect(cx-22*s,cy+9*s,44*s,16*s,1,.06,.09,.06)
    p:drawTextCentre(num(value),cx,cy+8*s,.88,.92,.80,1,small)
    p:drawTextCentre(label,cx,(y+59)*s,.64,.73,.59,1,small)
end
local function status(data)
    return tr(data.status)..(data.afterburner>0 and ' AR '..num(data.afterburner)..'%' or '')
end
function D.render(self)
    local data=D.data;if not data then return end
    local s=self.scale or 1;local i=data.instruments
    self:drawRect(0,0,self.width,self.height,1,.085,.12,.085);self:drawRectBorder(0,0,self.width,self.height,1,.34,.39,.29)
    local warn=data.status=='Stall' or data.status=='EngineOff';local color=warn and {1,.43,.33} or {.68,.83,.55}
    local unit=getText(data.unit);local secondary=data.secondaryUnit and num(data.secondary)..' '..getText(data.secondaryUnit) or data.target and tr('Target')..' '..num(data.target)..' '..unit or ''
    self:drawRect(1,1,self.width-2,self.height-2,1,.025,.045,.06)
    self:drawRectBorder(0,0,self.width,self.height,1,.2,.43,.48)
    self:drawRect(0,0,self.width,2*s,1,.28,.72,.79)
    if not D.state.collapsed and D.style()==1 then
        for _,x in ipairs({104,240,345,445})do self:drawRect(x*s,25*s,s,65*s,.45,.2,.43,.48)end
    end
    if D.state.collapsed then
        local values={{tr('Speed'),num(data.speed)..' '..unit},{tr('Altitude'),num(data.altitude)..' m'},{tr('Throttle'),num(data.throttle)..'%'..(data.afterburner>0 and ' + AR '..num(data.afterburner)..'%'or '')},{tr('Fuel'),num(data.internalFuel or data.fuel)..'%'..(data.externalFuel~=nil and ' + '..num(data.externalFuel)..'%'or '')},{status(data),data.gear and getText('UI_VSC_Gear_'..data.gear) or ''}}
        local xs={8,108,208,350,440};local widths={94,94,136,84,86}
        for n,value in ipairs(values) do text(self,fit(value[1],widths[n]*s),xs[n]*s,3*s,n==5 and color or {.60,.68,.56});text(self,fit(value[2],widths[n]*s),xs[n]*s,17*s) end
        bar(self,208,33,136,data.afterburner>0 and data.afterburner or data.throttle,data.afterburner>0 and orange or green)
        bar(self,350,30,84,data.internalFuel or data.fuel,green)
        if data.externalFuel~=nil then bar(self,350,34,84,data.externalFuel,orange)end
    else
        text(self,tr('Title'),8*s,1*s);text(self,fit(status(data),190*s),190*s,1*s,color)
        text(self,fit(tr('Target')..' '..num(data.target)..' '..unit,133*s),390*s,1*s,{.60,.68,.56})
        self:drawRect(0,18*s,self.width,1,1,.20,.25,.18)
        local style=D.style()
        if style==2 then
            dial(self,unit,data.speed,600,8,23);D.horizon(self,111*s,24*s,116*s,66*s,data,false);dial(self,tr('Altitude'),data.altitude,5000,233,23);dial(self,'RPM',data.rpm,6000,333,23);throttleMeter(self,data,433,24,105);fuelMeter(self,data,433,58,105)
        elseif style==3 then
            metric(self,tr('Speed'),data.speed,unit,8,24,88,secondary);D.horizon(self,111*s,24*s,190*s,66*s,data,true)
            text(self,fit(num(data.speed)..' '..unit,80*s),115*s,25*s);text(self,fit(num(data.altitude)..' m',80*s),218*s,25*s)
            meter(self,'RPM',data.rpm and data.rpm/60,314,25,103);fuelMeter(self,data,433,25,105);throttleMeter(self,data,433,62,105)
            text(self,'AGL '..num(data.agl)..' m',314*s,57*s);text(self,'V/S '..num(data.vertical,1)..' m/s',314*s,75*s)
        elseif style==4 then
            D.horizon(self,8*s,26*s,82*s,62*s,data,true);metric(self,tr('Speed'),data.speed,unit,100,26,110,secondary)
            metric(self,tr('Altitude'),data.altitude,'m',218,26,105,'AGL '..num(data.agl)..' m');throttleMeter(self,data,337,27,100);fuelMeter(self,data,337,62,100)
            text(self,'V/S '..num(data.vertical,1),446*s,33*s);text(self,'AoA '..num(data.alpha)..T.degree,446*s,56*s)
        else
            metric(self,tr('Speed'),data.speed,unit,8,24,92,secondary);D.horizon(self,110*s,24*s,126*s,66*s,data,false)
            metric(self,tr('Altitude'),data.altitude,'m',246,24,94,'AGL '..num(data.agl)..' m');throttleMeter(self,data,351,27,94);fuelMeter(self,data,351,62,94)
            text(self,'V/S',449*s,25*s,{.60,.68,.56});text(self,num(data.vertical,1)..' m/s',449*s,42*s);text(self,num(data.g,1)..' g',449*s,62*s)
            text(self,fit(data.gear and getText('UI_VSC_Gear_'..data.gear) or '',93*s),449*s,79*s,{.60,.68,.56})
        end
        self:drawRect(0,95*s,self.width,1,1,.22,.28,.19)
        local b=self.buttons
        b.gear.vscGearTexture=getTexture('media/ui/VSC/'..(VSC.RetractableGear.down(data.vehicle,data.definition)and 'GearUp' or 'GearDown')..'.png')
        b.gear:setTitle(b.gear.vscGearIcon and '' or tr('Gear'));b.gear:setEnable(data.definition.retraction~=nil and VSC.RetractableGear.canRetract(data.vehicle,data.definition))
        local radio=D.radioPart(getPlayer());b.radio:setEnable(radio~=nil)
        local device=radio and radio:getDeviceData()
        for _,entry in ipairs({{b.radio,device and device:getIsTurnedOn()},{b.lights,data.lights},{b.gear,data.gear=='DOWN'},{b.menu,D.state.menu}}) do
            entry[1].backgroundColor=entry[2] and {r=.10,g=.25,b=.28,a=1} or {r=.055,g=.095,b=.12,a=1}
        end
        b.engine:setTitle(tr(data.card.running and 'Stop' or 'Start'))
        b.card:setTitle(tr(data.card.inserted and 'CardIn' or data.card.bypass and 'Bypass' or data.card.available and 'Insert' or 'NoCard'))
        b.card:setEnable(data.card.inserted or not data.card.busy and data.card.available)
        b.card.tooltip=tr(data.card.inserted and 'EjectHint' or 'InsertHint')
        text(self,fit(data.parking and tr('Parking') or data.brake and tr('Brake') or data.instruments.controls and data.instruments.controls.airbrake>0 and tr('Airbrake') or '',70*s),417*s,100*s,data.parking and {.91,.74,.4} or {.60,.68,.56})
    end
end
-- Separate UI root: it can slide behind the opaque dashboard without expanding
-- its mouse hitbox over the world or being clipped by its parent.
function D.conditionColor(value)
    if not M.finite(value)then return {.70,.77,.80}end
    local stops={{1,.42,.45},{1,.62,.34},{1,.84,.35},{.71,.90,.42},{.43,.90,.74}}
    local at=M.clamp(value/25,0,4);local lo=math.min(4,math.floor(at)+1);local t=at-(lo-1)
    local a,b=stops[lo],stops[lo+1];return {a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t,a[3]+(b[3]-a[3])*t}
end
local Drawer=ISPanel:derive('VSCAircraftConditionDrawer')
function Drawer:onMouseDown(x,y)
    if y<self.rowHeight then D.state.condition=false;return true end
    for _,hit in ipairs(self.hits or {}) do if y>=hit.y and y<hit.y+self.rowHeight then D.state.expanded[hit.key]=not D.state.expanded[hit.key];return true end end
    return true
end
function Drawer:onMouseWheel(delta)self.offset=math.max(0,math.min(self.maxOffset or 0,(self.offset or 0)-delta*self.rowHeight*3));return true end
function Drawer:render()
    local groups=D.groups or {};local fh=getTextManager():getFontHeight(small);local row=fh+9;self.rowHeight=row;self.hits={}
    local lines={};for _,group in ipairs(groups) do
        lines[#lines+1]={group=group}
        if D.state.expanded[group.key] then for _,part in ipairs(group.parts) do lines[#lines+1]={part=part} end end
    end
    self.maxOffset=math.max(0,#lines*row-(self.height-row));self.offset=math.min(self.offset or 0,self.maxOffset)
    local opacity=VSC.Settings.dashboardDrawerOpacity()
    self:drawRect(0,0,self.width,self.height,opacity,.025,.045,.06);self:drawRectBorder(0,0,self.width,self.height,1,.2,.43,.48)
    self:drawRect(0,0,self.width,2*(self.scale or 1),1,.28,.72,.79)
    self:drawRect(1,row-1,self.width-2,1,1,.2,.43,.48)
    text(self,tr('Condition'),7,2);D.triangle(self,self.width-15,9,true)
    self:setStencilRect(0,row,self.width,self.height-row)
    for n,entry in ipairs(lines) do
        local y=row+(n-1)*row-self.offset
        if y+row>row and y<self.height then
            local group=entry.group;local value=group and group.condition or entry.part and entry.part.condition
            self:drawRect(1,y,self.width-2,row,opacity*.25,group and .06 or n%2==0 and .035 or .025,group and .12 or n%2==0 and .065 or .045,group and .15 or n%2==0 and .085 or .06)
            self:drawRect(5,y+row-1,self.width-10,1,1,.12,.23,.28)
            if group then self:drawRect(1,y,self.width-2,2,1,.2,.4,.46)end
            local missing=entry.part and entry.part.missing
            local status=missing and getText('UI_VSC_ComponentMissing') or value and num(value)..'%'
            local color=D.conditionColor(value)
            self:drawRect(group and 3 or 12,y+4,group and 3 or 2,row-8,1,color[1],color[2],color[3])
            local width=self.width-(status and math.max(55,getTextManager():MeasureStringX(small,status)+16) or 15)
            if group then D.triangle(self,10,y+row/2,D.state.expanded[group.key] and 'down' or 'right') end
            text(self,fit(group and group.name or entry.part.name,width-10),group and 22 or 25,y+3,color)
            if status then self:drawTextRight(status,self.width-7,y+3,color[1],color[2],color[3],1,small) end
            if group then self.hits[#self.hits+1]={y=math.max(row,y),key=group.key} end
        end
    end
    self:clearStencilRect()
end
local MenuDrawer=ISPanel:derive('VSCAircraftMenuDrawer')
function MenuDrawer:rows()
    if not self.root then
        self.root=VSC.HUD and VSC.HUD.menuModel(getPlayer()) or VSC.MenuModel.new(self.playerNum)
    end
    local current=self.root;local title=getText('UI_VSC_Menu')
    for _,index in ipairs(self.path or {})do
        local row=current.options[index]
        if not row or not row.subOption then self.path={};return self:rows()end
        title=row.name;current=row.subOption
    end
    self.title=title;return current.options
end
function MenuDrawer:measure()
    local layout={};local y=self.rowHeight;local width=self.width-36;local tm=getTextManager()
    for index,entry in ipairs(self:rows())do
        local lines={};local current=''
        local label=entry.liveLabel and entry.liveLabel() or entry.name
        for word in string.gmatch(tostring(label or ''),'%S+')do
            local next=current=='' and word or current..' '..word
            if current~='' and tm:MeasureStringX(small,next)>width then lines[#lines+1]=current;current=word else current=next end
        end
        lines[#lines+1]=current
        local height=math.max(1,#lines)*self.rowHeight+6
        layout[#layout+1]={entry=entry,index=index,y=y,height=height,lines=lines};y=y+height
    end
    return layout,y
end
function MenuDrawer:back()
    if #(self.path or {})>0 then table.remove(self.path);self.offset=0;self.selected=1
    else D.state.menu=false;if self.joypadData and setJoypadFocus then setJoypadFocus(self.playerNum,self.owner)end end
end
function MenuDrawer:activate(index)
    local row=self:rows()[index];if not row or row.notAvailable or row.isDisabled then return end
    if row.subOption then
        self.path=self.path or {};self.path[#self.path+1]=index;self.selected=1;self.offset=0
    else
        local ok,err=pcall(VSC.MenuModel.invoke,row)
        self.root=nil
        if not ok and self.lastError~=tostring(err)then self.lastError=tostring(err);print('[VSC] aircraft menu: '..self.lastError)end
    end
end
function MenuDrawer:onMouseDown(x,y)
    if y<self.rowHeight then self:back()
    else for _,hit in ipairs(self:measure())do local top=hit.y-(self.offset or 0);if y>=top and y<top+hit.height then self:activate(hit.index);break end end end
    return true
end
function MenuDrawer:onMouseWheel(delta)
    self.offset=M.clamp((self.offset or 0)-delta*self.rowHeight*3,0,self.maxOffset or 0);return true
end
function MenuDrawer:onGainJoypadFocus(data)self.joypadData=data;self.selected=self.selected or 1 end
function MenuDrawer:onLoseJoypadFocus()self.joypadData=nil end
function MenuDrawer:move(step)
    local count=#self:rows();if count==0 then return end
    self.selected=((self.selected or 1)-1+step+count)%count+1
    local hits=self:measure();local hit=hits[self.selected];local top=hit.y-self.rowHeight
    if top<(self.offset or 0)then self.offset=top elseif top+hit.height>(self.offset or 0)+self.height-self.rowHeight then self.offset=math.min(self.maxOffset or 0,top+hit.height-self.height+self.rowHeight)end
end
function MenuDrawer:onJoypadDirUp()self:move(-1)end
function MenuDrawer:onJoypadDirDown()self:move(1)end
function MenuDrawer:onJoypadDirLeft()self:back()end
function MenuDrawer:onJoypadDirRight()self:activate(self.selected or 1)end
function MenuDrawer:onJoypadDown(button)
    if button==Joypad.BButton then self:back()elseif button==Joypad.AButton then self:activate(self.selected or 1)end
end
function MenuDrawer:render()
    local rows,total=self:measure();local row=self.rowHeight;self.maxOffset=math.max(0,total-self.height)
    self.offset=M.clamp(self.offset or 0,0,self.maxOffset)
    local opacity=VSC.Settings.dashboardDrawerOpacity()
    self:drawRect(0,0,self.width,self.height,opacity,.025,.045,.06);self:drawRectBorder(0,0,self.width,self.height,1,.2,.43,.48)
    self:drawRect(0,0,self.width,2*(self.scale or 1),1,.28,.72,.79)
    D.triangle(self,10,row/2,#(self.path or {})>0 and 'left' or 'down')
    text(self,fit(self.title,self.width-28),22,2)
    self:setStencilRect(0,row,self.width,self.height-row)
    for _,hit in ipairs(rows)do
        local i,entry=hit.index,hit.entry;local y=hit.y-self.offset
        if y+hit.height>row and y<self.height then
            local hover=self.isMouseOver and self:isMouseOver()and self:getMouseY()>=y and self:getMouseY()<y+hit.height
            self:drawRect(4,y+2,self.width-8,hit.height-4,opacity*.25,entry.subOption and .06 or .035,entry.subOption and .13 or .065,entry.subOption and .17 or .085)
            self:drawRect(4,y+hit.height-2,self.width-8,1,1,.16,.29,.34)
            if entry.subOption then self:drawRect(4,y+3,3,hit.height-6,1,.28,.65,.72)end
            if hover or self.joypadData and self.selected==i then self:drawRect(5,y+3,self.width-10,hit.height-6,opacity*.45,.12,.27,.32)end
            local color=(entry.notAvailable or entry.isDisabled)and {.55,.62,.65}or {.76,.86,.8}
            for n,label in ipairs(hit.lines)do text(self,label,entry.checkMark and 20 or 8,y+3+(n-1)*row,color)end
            if entry.checkMark then self:drawRect(7,y+5,6,6,1,.45,.85,.6)end
            if entry.subOption then D.triangle(self,self.width-11,y+row/2,'right')end
        end
    end
    self:clearStencilRect()
end
function D.step(panel)
    local player=getPlayer();D.data=VSC.DashboardData.read(player,VSC.Runtime)
    if not D.data then if panel.conditionPanel then panel.conditionPanel:setVisible(false) end;if panel.menuPanel then panel.menuPanel:setVisible(false)end;return false end
    panel.playerNum=player:getPlayerNum();D.layout(panel);D.panels[panel.playerNum]=panel
    VSC.DashboardGuard.step(panel.playerNum)
    local now=getTimestampMs();local changed=D.vehicle~=D.data.vehicle
    if changed or not D.nextSnapshot or now>=D.nextSnapshot then
        D.vehicle=D.data.vehicle;D.groups=VSC.DashboardData.systems(D.vehicle);D.nextSnapshot=now+500
    end
    if not panel.conditionPanel then
        local p=Drawer:new(0,0,220,100);p:initialise();p:addToUIManager();p.moveWithMouse=false;p.backgroundColor={r=0,g=0,b=0,a=0};p.borderColor={r=0,g=0,b=0,a=0};panel.conditionPanel=p
    end
    local p=panel.conditionPanel;local left,top,w,h=viewport(player);local row=getTextManager():getFontHeight(small)+9;local count=1
    for _,g in ipairs(D.groups or {}) do count=count+1;if D.state.expanded[g.key] then count=count+#g.parts end end
    p.scale=panel.scale;p.rowHeight=row;p:setWidth(math.min(240*panel.scale,math.max(140,panel.x-left+2)));p:setHeight(math.min(count*row+4,h-8))
    local open=D.state.condition and not D.state.collapsed
    local time=panel.lastAnimationTime or now;local dt=math.min(.05,math.max(0,(now-time)/1000));panel.lastAnimationTime=now
    panel.slide=M.clamp((panel.slide or 0)+(open and 1 or -1)*dt*5,0,1)
    p:setX(math.max(left,panel.x-p.width*panel.slide));p:setY(top+h-p.height);p:setVisible(panel.slide>0)
    if p.setEnabled then p:setEnabled(open) end
    -- Drawer must remain below the flight panel during the overlapping slide.
    if panel.slide>0 and panel.slide<1 then p:bringToTop();panel:bringToTop() end
    if not panel.menuPanel then
        local menu=MenuDrawer:new(0,0,240,100);menu:initialise();menu:addToUIManager();menu.owner=panel;menu.path={};menu.moveWithMouse=false
        menu.backgroundColor={r=0,g=0,b=0,a=0};menu.borderColor={r=0,g=0,b=0,a=0};panel.menuPanel=menu
    end
    local menu=panel.menuPanel;menu.playerNum=panel.playerNum;menu.rowHeight=row;menu.scale=panel.scale
    if changed then menu.root=nil;menu.path={};menu.offset=0 end
    local menuOpen=D.state.menu and not D.state.collapsed
    if menuOpen then
        menu:rows();menu:setWidth(math.min(280*panel.scale,math.max(140,left+w-panel.x-panel.width+2)))
        local _,total=menu:measure();menu:setHeight(math.min(total+4,h-8))
    end
    panel.menuSlide=M.clamp((panel.menuSlide or 0)+(menuOpen and 1 or -1)*dt*5,0,1)
    menu:setX(math.min(left+w-menu.width,panel.x+panel.width-menu.width*(1-panel.menuSlide)))
    menu:setY(top+h-menu.height);menu:setVisible(panel.menuSlide>0)
    if menu.setEnabled then menu:setEnabled(menuOpen)end
    if not menuOpen and menu.joypadData and setJoypadFocus then setJoypadFocus(panel.playerNum,panel)end
    if panel.menuSlide>0 and panel.menuSlide<1 then menu:bringToTop();panel:bringToTop()end
    return true
end
local padOrder={'condition','gear','radio','lights','engine','card','menu','fold'}
function D.padSelect(panel,index)
    for _,b in pairs(panel.buttons)do b.joypadFocused=false end
    panel.padIndex=index;local b=panel.buttons[padOrder[index]];if b then b.joypadFocused=true end
end
function D.padMove(panel,step)
    local start=panel.padIndex or 7
    for i=1,#padOrder do
        local index=(start-1+step*i)%#padOrder+1;local b=panel.buttons[padOrder[index]]
        if b and b:getIsVisible()and b.enable~=false then D.padSelect(panel,index);return end
    end
end
function D.focus(player)
    local n=player:getPlayerNum();local panel=D.panels[n]
    if not panel or not D.data or D.data.vehicle~=player:getVehicle()or not setJoypadFocus or not JoypadState or not JoypadState.players[n+1]then return false end
    D.state.collapsed=false;D.layout(panel);D.padSelect(panel,7);setJoypadFocus(n,panel);return true
end
function D.padDown(panel,button,data)
    if button==Joypad.BButton then setJoypadFocus(panel.playerNum,nil);return end
    local b=panel.buttons[padOrder[panel.padIndex or 7]]
    if button==Joypad.AButton and b and b:getIsVisible()and b.enable~=false then b:onJoypadDown(button,data)end
end
function D.menu(context,player)
    -- The dashboard already owns these buttons. Keep menu entries for other systems.
end
return D
