require "Vehicles/ISUI/ISVehicleSeatUI"
require "VSC/AircraftSystems"
VSC.SeatDiagram={}
local stockRender=ISVehicleSeatUI.render
function VSC.SeatDiagram.new(config)
local service={}
function service.render(self)
    local vehicle=self.vehicle
    if not vehicle or vehicle:getScriptName()~=config.script then return stockRender(self) end
    ISPanelJoypad.render(self)
    self.mouseOverSeat=nil;self.mouseOverExit=nil
    local texture=getTexture(config.texture)
    if texture then self:drawTextureScaledUniform(texture,(self.width-texture:getWidthOrig())/2,
        (self.height-texture:getHeightOrig())/2,1,1,1,1,1) end
    for seat=0,vehicle:getMaxPassengers()-1 do
        local passenger=vehicle:getScript():getPassenger(seat)
        local inside=passenger and passenger:getPositionById("inside")
        if inside then
        local scale=self.height*0.7/config.length
        local function centre(position)
            local offset=position:getOffset()
            return self.width/2-offset:get(0)*scale,self.height/2-offset:get(2)*scale
        end
        local function hover(x,y,w,h)
            return self:getMouseX()>=x and self:getMouseX()<x+w and self:getMouseY()>=y and self:getMouseY()<y+h
        end
        local x,y=centre(inside);x=x-41/2;y=y-59/2
        local mouse=hover(x,y,41,59) or (self.joyfocus and self.joypadSeat==seat+1)
        if mouse then self.mouseOverSeat=seat end
        local installed=self:isSeatInstalled(seat)
        local occupied=vehicle:isSeatOccupied(seat)
        local icon=not installed and "icon_vehicle_uninstalled.png" or
            (occupied and (vehicle:getCharacter(seat) and "icon_vehicle_person.png" or "icon_vehicle_stuff.png") or "icon_vehicle_empty.png")
        texture=getTexture("media/ui/vehicles/seatui/"..icon)
        if texture then self:drawTextureScaledUniform(texture,x,y,1,1,1,1,1) end
        if mouse then self:drawRectBorder(x-2,y-2,45,63,1,installed and 0 or 1,installed and 1 or 0,0) end
        local playerSeat=vehicle:getSeat(self.character)
        if installed and self.joyfocus and Joypad and Joypad.Texture then
            local button=Joypad.Texture.AButton
            self:drawTextureScaledUniform(button,x+20.5-button:getWidth()/2,y+29.5-button:getHeight()/2,1,1,1,1,1)
        end
        if playerSeat==seat then
        vehicle:updateHasExtendOffsetForExit(self.character)
        local blocked=vehicle:isExitBlocked(self.character,seat)
        vehicle:updateHasExtendOffsetForExitEnd(self.character)
        local outside=passenger:getPositionById("outside")
        if not blocked and outside then
        texture=getTexture("media/ui/vehicles/vehicle_exit.png")
        if texture then
        local w,h=texture:getWidthOrig(),texture:getHeightOrig()
        x,y=centre(outside);x=x-w/2;y=y-h/2
        local overExit=hover(x,y,w,h)
        if overExit then self.mouseOverExit=seat end
        self:drawTextureScaledUniform(texture,x,y,1,overExit and 1 or 0.3,1,1,1)
        if self.joyfocus and Joypad and Joypad.Texture then
            local button=Joypad.Texture.XButton
            self:drawTextureScaledUniform(button,x+w/2-button:getWidthOrig()/2,y+h/2-button:getHeightOrig()/2,1,1,1,1,1)
        end
        end -- exit texture
        end -- exit point
        end -- current passenger
        end -- inside point
    end -- seats
end

VSC.AircraftSystems.bind(config.script,'seatDiagram',service);return service
end
function ISVehicleSeatUI:render()
 local systems=VSC.AircraftSystems.get(self.vehicle);local service=systems and systems.seatDiagram
 if service then return service.render(self)end
 return stockRender(self)
end
return VSC.SeatDiagram
