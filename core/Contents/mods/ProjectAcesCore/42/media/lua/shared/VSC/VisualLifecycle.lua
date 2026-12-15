require "VSC/ModelVisibility"
require "VSC/InstrumentPower"
VSC.VisualLifecycle={}
function VSC.VisualLifecycle.new(config)
 local S={}
 function S.restore(vehicle)
  for i=0,vehicle:getPartCount()-1 do
   local part=vehicle:getPartByIndex(i)
   if part:getLuaFunction('init')==config.motionInit then config.motion.init(vehicle,part)end
  end
  for _,restore in ipairs(config.restore or {})do restore(vehicle)end
  local mode=VSC.InstrumentPower.mode(vehicle)
  for _,entry in ipairs(config.lights or {})do local part=vehicle:getPartById(entry.id);if part then VSC.ModelVisibility.all(part,mode==entry.mode)end end
 end
 return S
end
return VSC.VisualLifecycle
