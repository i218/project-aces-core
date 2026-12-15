require 'TimedActions/ISBaseTimedAction'
require 'TimedActions/ISPathFindAction'
require 'ISUI/ISContextMenu'
require 'Vehicles/ISUI/ISVehicleMechanics'
require 'VSC/AircraftSystems'
VSC.StoreRelease={}
local R=VSC.StoreRelease
local Action=ISBaseTimedAction:derive('VSCDetachStoreAction')
local function service(vehicle)local systems=VSC.AircraftSystems.get(vehicle);return systems and systems.separations end
function Action:isValid()
 local s=service(self.vehicle)
 return s and self.part:getInventoryItem()==self.item and s.allowed(self.vehicle,self.character,self.part,true)
end
function Action:waitToStart()self.character:faceThisObject(self.vehicle);return self.character:shouldBeTurning()end
function Action:start()self:setActionAnim('VehicleWorkOnMid');self:setOverrideHandModels(nil,nil)end
function Action:update()self.character:faceThisObject(self.vehicle)end
function Action:perform()
 if self:isValid()then service(self.vehicle).requestRelease(self.character,self.part:getId(),self.vehicle,self.item:getID())end
 ISBaseTimedAction.perform(self)
end
function R.choose(player,entry)
 local part=entry.part;local vehicle=part:getVehicle();local s=service(vehicle)
 if not s or not s.allowed(vehicle,player,part,false)or isGamePaused()then return false end
 if s.privileged(player)or player:getVehicle()==vehicle then return s.requestRelease(player,entry.scope,vehicle,entry.item:getID())end
 ISTimedActionQueue.add(ISPathFindAction:pathToVehicleArea(player,vehicle,part:getArea()))
 local action=Action:new(player);action.vehicle=vehicle;action.part=part;action.item=entry.item
 action.maxTime=120;action.stopOnWalk=true;action.stopOnRun=true;action.jobType=getText('UI_VSC_DetachStore')
 ISTimedActionQueue.add(action);return true
end
function R.menu(context,player)
 local vehicle=player and player:getVehicle();local s=service(vehicle)
 if not s then return end
 local entries=s.available(vehicle);if #entries==0 then return end
 local row=context:addOption(getText('UI_VSC_ReleaseStores'),nil,nil)
 local sub=VSC.MenuModel.submenu(context);context:addSubMenu(row,sub)
 for _,entry in ipairs(entries)do
  sub:addOption(getText('UI_VSC_ReleaseStoreLabel',getTextOrNull('IGUI_VehiclePart'..entry.scope)or entry.scope,getItemName(entry.item:getFullType())),player,R.choose,entry)
 end
end
local native=ISVehicleMechanics.doPartContextMenu
function ISVehicleMechanics:doPartContextMenu(part,x,y)
 local s=service(self.vehicle);local player=self.chr
 if not s or not part or not player or isGamePaused()then return native(self,part,x,y)end
 local selected
 for _,entry in ipairs(s.available(self.vehicle))do if entry.part==part then selected=entry;break end end
 if not selected or not s.allowed(self.vehicle,player,part,false)then return native(self,part,x,y)end
 if player:getVehicle()==self.vehicle then
  self.context=ISContextMenu.get(self.playerNum,x+self:getAbsoluteX(),y+self:getAbsoluteY())
 else native(self,part,x,y)end
 if self.context then self.context:addOption(getText('UI_VSC_ReleaseStores'),player,R.choose,selected)end
end
return R
