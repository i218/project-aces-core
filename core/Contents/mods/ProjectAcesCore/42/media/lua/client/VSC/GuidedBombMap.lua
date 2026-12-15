require 'ISUI/Maps/ISWorldMap'
require 'VSC/Weapons/Selection'

local S,G,W=VSC.Bombs,VSC.GuidedBombs,VSC.Weapons

local function pilot(map)
 return map.character or getSpecificPlayer(0)
end

local function available(p)
 local v,c=S.pilot(p);local kind=v and W.mode(v)
 local profile=kind and c.types[kind]
 if not profile or not profile.guided or not S.airborne(v)then return end
 local count=VSC.CockpitState and VSC.CockpitState.count(v,kind)
 if (count or #S.loaded(v,c,kind))>0 then return v end
end

local function set(map,x,y)
 local p=pilot(map)
 if not available(p)or not G.point(x,y)then return end
 if isClient()then sendClientCommand(p,'VSCWeapons','target',{x=x,y=y})
 else S.setTarget(p,x,y)end
end

local function clear(map)
 local p=pilot(map)
 S.clearTarget(p,false)
 if isClient()then sendClientCommand(p,'VSCWeapons','clearTarget',{})end
end

local rightUp=ISWorldMap.onRightMouseUp
function ISWorldMap:onRightMouseUp(x,y)
 local result=rightUp(self,x,y)
 local p=pilot(self);local v=available(p)
 if not v then return result end
 local wx,wy=self.mapAPI:uiToWorldX(x,y),self.mapAPI:uiToWorldY(x,y)
 if not G.point(wx,wy)then return result end
 local slot=p:getPlayerNum();local menu
 if result then
  menu=getPlayerContextMenu(slot)
  -- A consumed symbol click is not a new map context menu.
  local native=menu and menu:getOptionFromName(getText('IGUI_ZombiePopulation_TeleportHere'))
  if not native or native.target~=self or native.param1~=wx or native.param2~=wy then return result end
 else menu=ISContextMenu.get(slot,x+self:getAbsoluteX(),y+self:getAbsoluteY())end
 menu:addOption(getText('UI_VSC_GuidedSetTarget'),self,set,wx,wy)
 if S.target(p,v)then menu:addOption(getText('UI_VSC_GuidedClearTarget'),self,clear)end
 return true
end

local render=ISWorldMap.render
function ISWorldMap:render()
 render(self)
 local p=pilot(self);local v=p and p:getVehicle();local point=v and S.target(p,v)
 if not point or not S.airborne(v)then return end
 local x=self.mapAPI:worldToUIX(point.x,point.z);local y=self.mapAPI:worldToUIY(point.x,point.z)
 if x<10 or y<10 or x>self:getWidth()-10 or y>self:getHeight()-10 then return end
 self:drawRectBorder(x-6,y-6,12,12,1,.9,.22,.18)
 self:drawRect(x-1,y-1,2,2,1,.9,.22,.18)
 self:drawText(getText('UI_VSC_GuidedTarget'),x+10,y-9,.9,.22,.18,1,UIFont.Small)
end

Events.OnServerCommand.Add(function(module,command,args)
 if module~='VSCWeapons'or command~='targetState'or type(args)~='table'then return end
 for slot=0,3 do
  local p=getSpecificPlayer(slot);local v=p and p:getVehicle()
  if v and v:getId()==args.id and v:getDriver()==p then
   local point=G.point(args.x,args.y)
   if point and S.airborne(v)then S.targets[p]={vehicle=v,kind=args.kind,point=point}
   else S.clearTarget(p,false)end
   return
  end
 end
end)

for _,event in ipairs({'OnExitVehicle','OnPlayerDeath'})do
 if Events[event]then Events[event].Add(function(p)S.clearTarget(p,not isClient())end)end
end
for _,event in ipairs({'OnDisconnect','OnMainMenuEnter','OnGameStart'})do
 if Events[event]then Events[event].Add(function()S.targets=setmetatable({},{__mode='k'})end)end
end
Events.OnTick.Add(function()
 if not isClient()or not S.hasTargets()then return end
 local now=getTimestampMs()
 if now<(S.nextClientCheck or 0)then return end
 S.nextClientCheck=now+250
 for p,row in pairs(S.targets)do
  local v,c=S.pilot(p)
  local count=v and VSC.CockpitState and VSC.CockpitState.count(v,row.kind)
  if v~=row.vehicle or not S.airborne(v)or (count or #S.loaded(v,c,row.kind))==0 then S.clearTarget(p,false)end
 end
end)
