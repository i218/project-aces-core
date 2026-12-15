require 'TimedActions/ISBaseTimedAction'
require 'VSC/GroundCart'
VSCAmmoCartAction=ISBaseTimedAction:derive('VSCAmmoCartAction')
function VSCAmmoCartAction:isValid()return VSC.GroundCart.handling(self.character,self.vehicle,self.partId,self.world,self.expected,self.unload)end
function VSCAmmoCartAction:waitToStart()self.character:faceThisObject(self.vehicle);return self.character:shouldBeTurning()end
function VSCAmmoCartAction:start()self:setActionAnim('VehicleWorkOnMid');self:setOverrideHandModels(nil,nil)end
function VSCAmmoCartAction:update()self.character:faceThisObject(self.vehicle)end
function VSCAmmoCartAction:complete()return VSC.GroundCart.handle(self.character,self.vehicle,self.partId,self.world,self.expected,self.unload)end
function VSCAmmoCartAction:perform()ISBaseTimedAction.perform(self)end
function VSCAmmoCartAction:getDuration()return self.character:isTimedActionInstant() and 1 or 200 end
function VSCAmmoCartAction:new(character,vehicle,id,world,expected,unload)
 local o=ISBaseTimedAction.new(self,character)
 o.vehicle=vehicle;o.partId=id;o.world=world;o.expected=expected;o.unload=unload==true
 o.maxTime=o:getDuration();o.stopOnWalk=true;o.stopOnRun=true
 return o
end
