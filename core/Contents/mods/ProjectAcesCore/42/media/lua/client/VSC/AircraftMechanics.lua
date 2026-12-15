require "Vehicles/ISUI/ISVehicleMechanics"
require "VSC/AircraftSystems"
VSC.AircraftMechanics={}
local Originals={}
local methods={"initParts","recalculGeneralCondition","updateLayout","doDrawItem","onListMouseDown","onListRightMouseUp","selectPart","isMouseOverPart","renderCarOverlay","onJoypadDown","render","onJoypadDirUp","onJoypadDirDown","onJoypadDirLeft","onJoypadDirRight"}
for _,method in ipairs(methods)do Originals[method]=ISVehicleMechanics[method]end
function VSC.AircraftMechanics.new(config)
local G={names=config.names,systems=config.systems,hidden=config.hidden,zones=config.zones,excludeCondition=config.excludeCondition or {},diagrams=config.diagrams or {}}

local zoneNumber={}
for i,z in ipairs(G.zones) do zoneNumber[z.id]=i end
-- Diagram nodes may represent one component or a group at a mounting station.
-- Geometry and membership are aircraft data; selection/filtering stays generic.
for _,diagram in pairs(G.diagrams) do
 diagram.byPart={}
 for _,node in ipairs(diagram.zones)do
  node.parts={};for _,id in ipairs(node.ids or {node.id})do
   assert(not diagram.byPart[id],'overlapping mechanics station membership')
   node.parts[id]=true;diagram.byPart[id]=node
  end
 end
end
function G.diagram(p,key)
 key=key or p.vscAircraftSystem;local source=G.diagrams[key]
 if not source or not source.auto then return source end
 local rows=p.vehiclePart and p.vehiclePart[key] and p.vehiclePart[key].parts
 if not rows then return source end
 p.vscAutoDiagrams=p.vscAutoDiagrams or {};local cached=p.vscAutoDiagrams[key]
 if cached and cached.rows==rows then return cached end
 cached={rows=rows,zones={},byPart={},overlays=source.overlays,titleKey=source.titleKey,nodeLabelKey=source.nodeLabelKey}
 for i,row in ipairs(rows)do
  local id=row.part:getId();local node={id=id,label=tostring(i),parts={[id]=true},
   x=(source.startX or 50)+((i-1)%(source.columns or 3))*(source.stepX or 90),
   y=(source.startY or 90)+math.floor((i-1)/(source.columns or 3))*(source.stepY or 45)}
  cached.zones[#cached.zones+1]=node;cached.byPart[id]=node
 end
 p.vscAutoDiagrams[key]=cached;return cached
end
function G.activeZones(p)local diagram=G.diagram(p);return diagram and diagram.zones or G.zones end
local function nodeContains(node,id)return node.parts and node.parts[id] or node.id==id end
local function nodeLabel(node,index)return node.label or tostring(index)end
local function nodePart(vehicle,node)
 if node.id then return vehicle:getPartById(node.id)end
 for _,id in ipairs(node.ids)do local p=vehicle:getPartById(id);if p then return p end end
end
local function ours(p) return p.vehicle and p.vehicle:getScriptName()==config.script end
local function label(key) return getText(config.labelPrefix..key) end
local function partName(p)
    local id=p:getId()
    return G.names[id] and getText(config.partPrefix..G.names[id])
        or getTextOrNull("IGUI_VehiclePart"..id) or id
end
local function missing(p)
    return p:getTable("install")~=nil and not p:getInventoryItem()
end
local function condition(p)
    if missing(p) or p:getCondition()<0 then return nil end
    return p:getCondition()
end
local function selected(p)
    local row=p.bodyworklist.items[p.bodyworklist.selected]
    return row and row.item.part
end
G.selectedPart=selected
local function systemCondition(rows)
    local c
    for _,row in ipairs(rows) do
        local value=condition(row.part)
        if value~=nil then c=c and math.min(c,value) or value end
    end
    return c
end
-- Read-only presentation contract shared with the flight dashboard. Same order,
-- hidden dependencies, empty-slot condition and weakest-part system indicator.
function G.snapshot(vehicle)
    local present,known,groups={},{},{}
    for i=0,vehicle:getPartCount()-1 do
        local part=vehicle:getPartByIndex(i)
        if part:getCategory()~='nodisplay' and not G.hidden[part:getId()] then present[part:getId()]=part end
    end
    for _,sys in ipairs(G.systems) do
        local rows={}
        for _,id in ipairs(sys.ids) do known[id]=true;if present[id] then rows[#rows+1]={name=partName(present[id]),part=present[id]} end end
        if sys.key=='Other' then
            for id,part in pairs(present) do if not known[id] then rows[#rows+1]={name=partName(part),part=part} end end
            table.sort(rows,function(a,b)return a.part:getId()<b.part:getId()end)
        end
        if #rows>0 then
            local excluded=G.excludeCondition[sys.key]==true
            for _,row in ipairs(rows) do
                row.missing=missing(row.part)
                row.condition=not excluded and not row.missing and condition(row.part) or nil
            end
            groups[#groups+1]={key=sys.key,name=label(sys.key),parts=rows,excluded=excluded,condition=not excluded and systemCondition(rows) or nil}
        end
    end
    return groups
end
function G.fill(p,key,wanted,node)
    local diagram=G.diagram(p,key)
    if node and (not diagram or diagram.byPart[node.ids and node.ids[1] or node.id]~=node)then node=nil end
    p.bodyworklist:clear();p.vscAircraftSystem=key;p.vscAircraftZone=node
    for _,row in ipairs(p.vehiclePart[key].parts) do
        if not node or nodeContains(node,row.part:getId()) then p.bodyworklist:addItem(row.name,row) end
    end
    p.bodyworklist.selected=p.bodyworklist:size()>0 and 1 or -1
    for i,entry in ipairs(p.bodyworklist.items) do
        if entry.item.part:getId()==wanted then p.bodyworklist.selected=i end
    end
    p.rightListSelection=p.bodyworklist.selected
end
local originalInit=Originals.initParts
function G.initParts(self,...)
    if not ours(self) then return originalInit(self,...) end
    local prev=selected(self);local wanted=prev and prev:getId();local previousZone=self.vscAircraftZone
    self.listbox:clear();self.bodyworklist:clear();self.vehiclePart={}
    local present,checks={},{}
    for i=0,self.vehicle:getPartCount()-1 do
        local p=self.vehicle:getPartByIndex(i)
        if p:getCategory()~="nodisplay" and not G.hidden[p:getId()] then present[p:getId()]=p
        else checks[#checks+1]={part=p} end
    end
    local known={}
    for _,sys in ipairs(G.systems) do
        local rows={}
        for _,id in ipairs(sys.ids) do
            known[id]=true
            if present[id] then rows[#rows+1]={name=partName(present[id]),part=present[id]} end
        end
        if sys.key=="Other" then
            for id,p in pairs(present) do if not known[id] then rows[#rows+1]={name=partName(p),part=p} end end
            table.sort(rows,function(a,b) return a.part:getId()<b.part:getId() end)
        end
        if #rows>0 then
            self.vehiclePart[sys.key]={name=label(sys.key),parts=rows}
            self.listbox:addItem(label(sys.key),{system=sys.key,name=label(sys.key)})
        end
    end
    -- Keep hidden dependencies in the stock checkEngineFull walk, outside the UI lists.
    self.vehiclePart.__checks={parts=checks}
    local index=1
    for i,row in ipairs(self.listbox.items) do if row.item.system==self.vscAircraftSystem then index=i end end
    self.listbox.selected=index;self.leftListSelection=index
    local row=self.listbox.items[index]
    if row then G.fill(self,row.item.system,wanted,previousZone) end
    if self.leftListHasFocus==nil then self.leftListHasFocus=true end
    self:recalculGeneralCondition();self:updateLayout()
end
local origCondition=Originals.recalculGeneralCondition
function G.recalculGeneralCondition(self,...)
    if not ours(self) then return origCondition(self,...) end
    local sum,n=0,0
    for key,sys in pairs(self.vehiclePart) do if key~="__checks" and not G.excludeCondition[key] then
        for _,row in ipairs(sys.parts) do
            local value=condition(row.part)
            if value~=nil then sum=sum+value;n=n+1 end
        end
    end end
    self.generalCondition=n>0 and math.floor(sum/n*10+.5)/10 or nil
    self.generalCondRGB=self.generalCondition and self:getConditionRGB(self.generalCondition) or {r=.60,g=.65,b=.69}
end
-- Single layout for drawing/hit testing, measured with current translated font metrics.
function G.layout(p)
    local tm=getTextManager();local h=tm:getFontHeight(UIFont.Small)
    local medium=tm:getFontHeight(UIFont.Medium)
    local stats=tm:MeasureStringX(UIFont.Small,"100%")+82
    local sysW,partW=210,270
    for _,sys in ipairs(G.systems) do sysW=math.max(sysW,tm:MeasureStringX(UIFont.Small,label(sys.key))+stats+12) end
    for _,sys in pairs(p.vehiclePart or {}) do for _,row in ipairs(sys.parts) do
        if row.name then partW=math.max(partW,tm:MeasureStringX(UIFont.Small,row.name)+stats+40) end
    end end
    local x=310;local top=p:titleBarHeight()+10;local header=medium+h*8+24
    return {h=h,medium=medium,x=x,top=top,header=header,sysW=sysW,partW=partW,
        width=x+sysW+partW+38,listY=top+header+h+20,rowH=h+12,
        diagramY=top+28,footerH=h*2+14}
end
local origLayout=Originals.updateLayout
function G.updateLayout(self,...)
    if not ours(self) then return origLayout(self,...) end
    local L=G.layout(self);self.vscAircraftLayout=L;self:setWidth(L.width)
    self.backgroundColor={r=.035,g=.05,b=.065,a=1}
    if self.getX and self.setX then
        local right=math.max(0,getCore():getScreenWidth()-L.width)
        if self:getX()>right then self:setX(right) end
    end
    self.minimumHeight=math.max(L.listY+L.rowH*5+L.footerH,L.diagramY+490+L.footerH)
    if self:getHeight()<self.minimumHeight then self:setHeight(self.minimumHeight) end
    self.xCarTexOffset=L.x;self.rectY=L.top;self.rectHgt=L.header
    self.progressHgt=L.h;self.progressPadBottom=4;self.progressY=L.top+L.header-L.h-6
    local bottom=self:getHeight()-L.footerH-(self.resizable and self:resizeWidgetHeight() or 0)
    for i,list in ipairs({self.listbox,self.bodyworklist}) do
        -- Explicit layout owns both axes; stock bottom anchors otherwise resize
        -- a child a second time while the parent is being resized.
        list:setAnchorBottom(false);list:setAnchorRight(false)
        list:setX(i==1 and L.x or L.x+L.sysW+16)
        list:setY(L.listY);list:setWidth(i==1 and L.sysW or L.partW);list:setHeight(bottom-L.listY)
        list.itemheight=L.rowH;list.vscroll:setX(list:getWidth()-16)
        list.vscroll:setY(0);list.vscroll:setHeight(list:getHeight())
        list.backgroundColor={r=.035,g=.05,b=.065,a=1}
    end
    self.collapseButton:setX(self:getWidth()-3-self.collapseButton:getWidth())
    self.pinButton:setX(self:getWidth()-3-self.pinButton:getWidth())
end
local origDraw=Originals.doDrawItem
function G.doDrawItem(self,y,item,alt)
    local p=self.parent
    if not ours(p) then return origDraw(self,y,item,alt) end
    local L=p.vscAircraftLayout
    local active=self==p.listbox and p.leftListHasFocus or self==p.bodyworklist and not p.leftListHasFocus
    if item.itemindex==self.selected then self:drawRect(0,y,self:getWidth(),L.rowH,active and .35 or .15,.20,.48,.66) end
    if G.excludeCondition[item.item.system] then
        self:drawText(item.item.name,6,y+5,.87,.91,.95,1,UIFont.Small)
        return y+L.rowH
    end
    local c
    if item.item.system then c=systemCondition(p.vehiclePart[item.item.system].parts) else c=condition(item.item.part) end
    local diagram=G.diagram(p);local node=diagram and item.item.part and diagram.byPart[item.item.part:getId()]
    local number=node and node.label or item.item.part and zoneNumber[item.item.part:getId()]
    self:drawText((number and tostring(number)..". " or "")..item.item.name,6,y+5,.87,.91,.95,1,UIFont.Small)
    local x=self:getWidth()-getTextManager():MeasureStringX(UIFont.Small,"100%")-98
    if c==nil then
        local text=item.item.part and missing(item.item.part) and getText('UI_VSC_ComponentMissing') or '—'
        self:drawText(text,x,y+5,.60,.65,.69,1,UIFont.Small)
        return y+L.rowH
    end
    local rgb=p:getConditionRGB(c)
    self:drawRect(x,y+9,42,6,.7,.12,.15,.18)
    self:drawRect(x,y+9,42*c/100,6,1,rgb.r,rgb.g,rgb.b)
    self:drawText(tostring(math.floor(c+.5)).."%",x+48,y+5,rgb.r,rgb.g,rgb.b,1,UIFont.Small)
    return y+L.rowH
end
local function chooseSystem(p,index)
    local row=p.listbox.items[index];if not row then return end
    p.listbox.selected=index;p.leftListSelection=index
    if row.item.system~=p.vscAircraftSystem or p.vscAircraftZone then G.fill(p,row.item.system) end
end
local origClick=Originals.onListMouseDown
function G.onListMouseDown(self,x,y)
    if not ours(self.parent) then return origClick(self,x,y) end
    if UIManager.getSpeedControls():getCurrentGameSpeed()==0 and not getDebug() then return end
    local i=self:rowAt(x,y);if i<1 or i>#self.items then return end
    self.selected=i
    if self==self.parent.listbox then chooseSystem(self.parent,i);self.parent.leftListHasFocus=true
    else self.parent.leftListHasFocus=false;self.parent.rightListSelection=i end
end
local origRight=Originals.onListRightMouseUp
function G.onListRightMouseUp(self,x,y)
    if not ours(self.parent) then return origRight(self,x,y) end
    self:onMouseDown(x,y)
    local row=self.items[self.selected]
    if row and row.item.part then self.parent:doPartContextMenu(row.item.part,self:getX()+x,self:getY()+y) end
end
local origSelect=Originals.selectPart
function G.selectPart(self,part)
    if not ours(self) then return origSelect(self,part) end
    if not part then return end
    for i,row in ipairs(self.listbox.items) do
        for _,r in ipairs(self.vehiclePart[row.item.system].parts) do if r.part==part then
            chooseSystem(self,i)
            local diagram=G.diagram(self,row.item.system);local node=diagram and diagram.byPart[part:getId()]
            G.fill(self,row.item.system,part:getId(),node)
            self.bodyworklist:ensureVisible(self.bodyworklist.selected);self.leftListHasFocus=false;return
        end end
    end
end
local origHover=Originals.isMouseOverPart
function G.isMouseOverPart(self,x,y,part)
    if not ours(self) then return origHover(self,x,y,part) end
    if not part or not self:isMouseOver() then return false end
    for _,z in ipairs(G.activeZones(self)) do if nodeContains(z,part:getId()) then
        local half=math.max(12,self.vscAircraftLayout.h/2+2)
        return x>=z.x-half and x<z.x+half and y>=self.vscAircraftLayout.diagramY+z.y-half and y<self.vscAircraftLayout.diagramY+z.y+half
    end end
    return false
end
local origOverlay=Originals.renderCarOverlay
function G.renderCarOverlay(self)
    if not ours(self) then return origOverlay(self) end
    local L=self.vscAircraftLayout;local tex=getTexture(config.texturePrefix.."base.png")
    if tex then self:drawTextureScaledUniform(tex,0,L.diagramY,1,.85,.67,.73,.80) end
    local diagram=G.diagram(self)
    for id,suffix in pairs(diagram and diagram.overlays or config.overlays) do
        local p=self.vehicle:getPartById(id)
        if p and condition(p)~=nil then
            local layer=getTexture(config.texturePrefix..suffix..".png")
            local c=self:getConditionRGB(condition(p))
            if layer then self:drawTextureScaledUniform(layer,0,L.diagramY,1,.65,c.r,c.g,c.b) end
        end
    end
    local sel=selected(self)
    for i,z in ipairs(G.activeZones(self)) do
        local p=nodePart(self.vehicle,z)
        if p then
            local value=condition(p);local c=value==nil and {r=.60,g=.65,b=.69} or self:getConditionRGB(value);local y=L.diagramY+z.y
            local half=math.max(12,L.h/2+2)
            self:drawRect(z.x-half,y-half,half*2,half*2,.95,.06,.09,.12)
            self:drawRectBorder(z.x-half,y-half,half*2,half*2,1,c.r,c.g,c.b)
            self:drawTextCentre(nodeLabel(z,i),z.x,y-L.h/2,c.r,c.g,c.b,1,UIFont.Small)
            if sel and nodeContains(z,sel:getId()) then self:drawRectBorder(z.x-half-2,y-half-2,half*2+4,half*2+4,1,.4,.8,1) end
        end
    end
    self:drawTextCentre(diagram and diagram.titleKey and getText(diagram.titleKey) or label("Diagram"),145,L.top,.72,.81,.88,1,UIFont.Small)
    local p=self:getMouseOverPart(self:getMouseX(),self:getMouseY()) or sel
    if p then
        self:setStencilRect(8,L.diagramY+444,286,L.h*2+8)
        local line="";local y=L.diagramY+448
        local node=diagram and diagram.byPart[p:getId()]
        local title=node and node.ids and #node.ids>1 and getText(diagram.nodeLabelKey or 'UI_VSC_MechanicsStation',node.label) or partName(p)
        for word in title:gmatch("%S+") do
            local nextLine=line=="" and word or line.." "..word
            if line~="" and getTextManager():MeasureStringX(UIFont.Small,nextLine)>276 then
                self:drawTextCentre(line,145,y,.85,.92,1,1,UIFont.Small);line=word;y=y+L.h+2
            else line=nextLine end
        end
        self:drawTextCentre(line,145,y,.85,.92,1,1,UIFont.Small)
        self:clearStencilRect()
    end
end
-- Systems are selectable but must never reach stock doPartContextMenu(nil).
-- Retain both list selections and scroll the focused row into view.
for _,direction in ipairs({"Up","Down","Left","Right"}) do
    local method="onJoypadDir"..direction;local original=Originals[method]
    G[method]=function(self,...)
        if not ours(self) then return original(self,...) end
        if direction=="Left" then self.leftListHasFocus=true;return end
        if direction=="Right" then self.leftListHasFocus=false;return end
        local list=self.leftListHasFocus and self.listbox or self.bodyworklist
        local i=math.max(1,math.min(list:size(),list.selected+(direction=="Up" and -1 or 1)))
        if self.leftListHasFocus then chooseSystem(self,i) else list.selected=i;self.rightListSelection=i end
        if list:size()>0 then list:ensureVisible(i) end
    end
end
local origJoy=Originals.onJoypadDown
function G.onJoypadDown(self,button,...)
    if not ours(self) then return origJoy(self,button,...) end
    if button==Joypad.AButton and self.leftListHasFocus then
        chooseSystem(self,self.listbox.selected);self.leftListHasFocus=false;return
    end
    if button==Joypad.BButton and not self.leftListHasFocus then self.leftListHasFocus=true;return end
    return origJoy(self,button,...)
end
local origRender=Originals.render
function G.render(self)
    if not ours(self) then return origRender(self) end
    ISCollapsableWindow.render(self);if self.isCollapsed then return end
    self:checkEngineFull();self:recalculGeneralCondition();self:renderCarOverlay()
    local L=self.vscAircraftLayout
    self:drawRectBorder(L.x,L.top,self:getWidth()-L.x-10,L.header,.7,.3,.4,.46)
    self:drawTextCentre(getText(config.nameKey),(L.x+self:getWidth()-10)/2,L.top+5,.88,.94,1,1,UIFont.Medium)
    local split=self.xCarTexOffset+(self:getWidth()-10-self.xCarTexOffset)/2
    self:setStencilRect(L.x+4,L.top+L.medium+5,split-L.x-12,L.header-L.medium-L.h-14)
    local y=L.top+L.medium+12
    local function row(text) self:drawText(text,L.x+8,y,.83,.88,.91,1,UIFont.Small);y=y+L.h+3 end
    row(getText("IGUI_OverallCondition")..": "..(self.generalCondition and tostring(self.generalCondition).."%" or "—"))
    row(getText("IGUI_char_Weight")..": "..tostring(self.vehicle:getMass()))
    local tank=self.vehicle:getPartById("GasTank")
    if tank then row(label("FuelAmount")..": "..string.format("%.1f / %.1f",tank:getContainerContentAmount(),tank:getContainerCapacity())) end
    if config.engineLabel then row(config.engineLabel(self.vehicle) or "") end
    self:clearStencilRect()
    self:drawText(label("Systems"),L.x,L.listY-L.h-6,.6,.77,.88,1,UIFont.Small)
    local heading=label("Components")
    if self.vscAircraftZone then heading=heading.." — "..getText((G.diagram(self)or {}).nodeLabelKey or 'UI_VSC_MechanicsStation',self.vscAircraftZone.label) end
    self:drawText(heading,L.x+L.sysW+16,L.listY-L.h-6,.6,.77,.88,1,UIFont.Small)
    local part=selected(self)
    if part then
        self:setStencilRect(split,L.top+L.medium+5,self:getWidth()-10-split,L.header-L.medium-L.h-14)
        -- Stock caches font heights at require time. Keep its real data/detail logic,
        -- but place each text row with current metrics so later UI font changes reflow.
        local line=0
        local detail=setmetatable({drawText=function(_,text,x,y,...)
            self:drawText(text,split+8,L.top+L.medium+12+line*(L.h+3),...);line=line+1
        end},{__index=self})
        if missing(part) then
            detail:drawText(partName(part),0,0,.83,.88,.91,1,UIFont.Small)
            detail:drawText(getText('UI_VSC_ComponentMissing'),0,0,.60,.65,.69,1,UIFont.Small)
        else self.renderPartDetail(detail,part) end
        self:clearStencilRect()
    end
    local q=ISTimedActionQueue.getTimedActionQueue(self.chr);local action=q and q.queue and q.queue[1]
    if action and action.jobType and action.jobType~="" then
        self:drawProgressBar(L.x+6,self.progressY,self:getWidth()-L.x-22,L.h,action:getJobDelta(),{r=.2,g=.8,b=.5,a=1})
        self:drawTextCentre(action.jobType,(L.x+self:getWidth())/2,self.progressY,1,1,1,1,UIFont.Small)
    elseif self.flashTimer and self.flashTimer>0 then
        self.flashTimer=self.flashTimer-1
        self:drawText(self.flashFailure and getText("IGUI_Failure") or getText("IGUI_Success"),L.x+8,self.progressY,.9,.8,.6,1,UIFont.Small)
    end
    if self.drawJoypadFocus then
        local list=self.leftListHasFocus and self.listbox or self.bodyworklist
        self:drawRectBorder(list:getX(),list:getY(),list:getWidth(),list:getHeight(),.9,.35,.75,1)
    end
    local hint=G.diagram(self) and getText('UI_VSC_MechanicsStationHint') or label(self.drawJoypadFocus and "Gamepad" or "Mouse")
    self:drawText(hint,12,self:getHeight()-L.footerH+8,.65,.76,.83,1,UIFont.Small)
end

VSC.AircraftSystems.bind(config.script,'mechanics',G);return G
end
VSC.AircraftMechanics.dispatch={}
for _,method in ipairs(methods)do
 local dispatch=function(self,...)
  local panel=self.vehicle and self or self.parent
  local systems=panel and VSC.AircraftSystems.get(panel.vehicle);local service=systems and systems.mechanics
  if service and service[method]then return service[method](self,...)end
  return Originals[method](self,...)
 end
 ISVehicleMechanics[method]=dispatch
 VSC.AircraftMechanics.dispatch[method]=dispatch
end
return VSC.AircraftMechanics
