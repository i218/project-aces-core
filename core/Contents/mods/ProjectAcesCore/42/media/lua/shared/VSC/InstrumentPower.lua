require "VSC/ModelVisibility"
VSC=VSC or {};VSC.InstrumentPower={}
function VSC.InstrumentPower.mode(vehicle)
 if VSC.AvionicsAdapter then return VSC.AvionicsAdapter.powerMode(vehicle)end
 if not vehicle:isKeysInIgnition() or vehicle:getBatteryCharge()<=0 then return 0 end
 return vehicle:getHeadlightsOn() and 2 or 1
end
function VSC.InstrumentPower.init(vehicle,part)VSC.ModelVisibility.all(part,false)end
return VSC.InstrumentPower
