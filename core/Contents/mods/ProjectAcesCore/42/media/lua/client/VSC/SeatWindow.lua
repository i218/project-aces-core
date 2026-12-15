require "Vehicles/ISUI/ISVehicleSeatUI"
require "VSC/AircraftSystems"
local function config(v)local p=VSC.AircraftSystems.get(v);return p and p.seatWindow end
local update=ISVehicleSeatUI.update
function ISVehicleSeatUI:update()
 local cfg=config(self.vehicle);if not cfg then return update(self)end
 ISPanelJoypad.update(self);self:centerOnScreen()
 if self.character:DistTo(self.vehicle:getX(),self.vehicle:getY())>cfg.radius then self:closeSelf()end
end
local set=ISVehicleSeatUI.setVehicle
function ISVehicleSeatUI:setVehicle(vehicle)
 set(self,vehicle);local cfg=config(vehicle);if cfg and cfg.diagnose then cfg.diagnose(self,0,'seat menu')end
end
local use=ISVehicleSeatUI.useSeat
function ISVehicleSeatUI:useSeat(seat)
 local cfg=config(self.vehicle);if cfg and cfg.diagnose then cfg.diagnose(self,seat,'entry requested')end
 return use(self,seat)
end
