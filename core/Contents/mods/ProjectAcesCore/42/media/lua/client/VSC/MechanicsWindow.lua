require 'VSC/AircraftMechanics'
require 'Vehicles/ISUI/ISVehicleMenu'
require 'Vehicles/TimedActions/ISOpenMechanicsUIAction'
if VSC.MechanicsWindow then return end
VSC.MechanicsWindow={windows={},context={},opening={},wrappers=setmetatable({},{__mode='k'})}
local C=VSC.MechanicsWindow
local function service(v)local p=VSC.AircraftSystems.get(v);return p and p.mechanics end
local function pack(...)return {n=select('#',...),...}end
function C.scoped(n,vehicle,fn,...)
 local old=C.context[n];C.context[n]={vehicle=vehicle}
 local result=pack(pcall(fn,...));C.context[n]=old
 if not result[1]then error(result[2])end
 return unpack(result,2,result.n)
end
local function hide(ui)if ui and ui:getIsVisible()then ui:setVisible(false)end end
-- A failing render callback otherwise reopens Errors on every frame, making
-- the debugger impossible to dismiss while the world keeps running.
function C.guard(ui,method,fn,...)
 if ui.vscMechanicsFailed then return end
 local result=pack(pcall(fn,ui,...))
 if result[1]then return unpack(result,2,result.n)end
 ui.vscMechanicsFailed=true
 pcall(function()ui:setVisible(false)end)
 pcall(function()ui:removeFromUIManager()end)
 C.windows[ui.playerNum]=nil
 print('[VSC] closed aircraft mechanics after '..method..' error: '..tostring(result[2]))
 -- Installed Kahlua pcall also returns its captured Lua stack on failure.
 if type(result[3])=='string' then print(result[3])end
end
function C.class()
 if C.Window then return C.Window end
 local W=ISVehicleMechanics:derive('VSCAircraftMechanicsWindow')
 -- Pin lifecycle methods as well as our render/selection handlers. Later class
 -- replacement must not restyle an already-owned aircraft window.
 for name,fn in pairs(ISVehicleMechanics)do if type(fn)=='function' and name~='derive'then W[name]=fn end end
 W.Type='VSCAircraftMechanicsWindow'
 for name,fn in pairs(VSC.AircraftMechanics.dispatch)do W[name]=fn end
 for _,name in ipairs({'prerender','render','update'})do
  local method,fn=name,W[name]
  if fn then W[method]=function(ui,...)return C.guard(ui,method,fn,...)end end
 end
 C.Window=W;return W
end
local function prepare(n,player,vehicle)
 local ui=C.windows[n]
 if ui and ui.chr~=player then ui:removeFromUIManager();C.windows[n]=nil;ui=nil end
 if not ui then
  ui=C.class():new(0,0,player,nil);ui.vscOwnedMechanics=true
  ui:initialise();ui:instantiate();ui:setVisible(false)
  for _,list in ipairs({ui.listbox,ui.bodyworklist})do
   list.doDrawItem=function(child,y,item,alt)
    return C.guard(ui,'doDrawItem',function()return VSC.AircraftMechanics.dispatch.doDrawItem(child,y,item,alt)end) or y
   end
   list.onRightMouseUp=VSC.AircraftMechanics.dispatch.onListRightMouseUp
   list.onMouseDown=VSC.AircraftMechanics.dispatch.onListMouseDown
  end
  C.windows[n]=ui
 end
 hide(C.originalFactory(n))
 if ui.vehicle~=vehicle then hide(ui)end
 return ui
end
function C.forVehicle(n,vehicle)
 if C.opening[n] then return C.windows[n] end
 if not service(vehicle)then hide(C.windows[n]);return C.originalFactory(n)end
 local player=getSpecificPlayer(n);if not player then return C.originalFactory(n)end
 -- Viewpoint QOL queries getPlayerMechanicsUI synchronously from setVisible.
 -- A visibility query during setup must not construct another window.
 C.opening[n]=true
 local ok,ui=pcall(prepare,n,player,vehicle)
 C.opening[n]=nil
 if not ok then error(ui)end
 return ui
end
function C.install()
 if type(getPlayerMechanicsUI)=='function' and not C.wrappers[getPlayerMechanicsUI]then
  local original=getPlayerMechanicsUI;C.originalFactory=C.originalFactory or original
  local wrapper=function(n)
   if C.opening[n] then return C.windows[n] end
   local context=C.context[n]
   if context then
    if service(context.vehicle)then return C.forVehicle(n,context.vehicle)end
    hide(C.windows[n]);return original(n)
   end
   local ui=C.windows[n]
   if ui and ui:getIsVisible()then return ui end
   return original(n)
  end
  C.wrappers[wrapper]=true;getPlayerMechanicsUI=wrapper
 end
 local menu=ISVehicleMenu.onMechanic
 if menu and not C.wrappers[menu]then
  local wrapper=function(player,vehicle,...)return C.scoped(player:getPlayerNum(),vehicle,menu,player,vehicle,...)end
  C.wrappers[wrapper]=true;ISVehicleMenu.onMechanic=wrapper
 end
 local perform=ISOpenMechanicsUIAction.perform
 if perform and not C.wrappers[perform]then
  local wrapper=function(action,...)return C.scoped(action.character:getPlayerNum(),action.vehicle,perform,action,...)end
  C.wrappers[wrapper]=true;ISOpenMechanicsUIAction.perform=wrapper
 end
 local sidebar=NeatMechanics and NeatMechanics.Sidebar
 local toggle=sidebar and sidebar.toggle
 if toggle and not C.wrappers[toggle]then
  local wrapper=function(n,...)
   local ui=C.windows[n]
   if ui and ui:getIsVisible()then ui:close();return true end
   return toggle(n,...)
  end
  C.wrappers[wrapper]=true;sidebar.toggle=wrapper
 end
end
function C.clear()
 for _,ui in pairs(C.windows)do pcall(function()ui:close();ui:removeFromUIManager()end)end
 C.windows={};C.context={};C.opening={}
end
C.install()
Events.OnGameStart.Add(function()C.clear();C.install()end)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()C.clear();C.install()end)end
return C
