require "VSC/ModelVisibility"
require "VSC/Countermeasures"
require "VSC/Settings"
require "VSC/AircraftScan"
require "VSC/CountermeasureFire"
local C=VSC.Countermeasures
function C.menu(context,player)
 local v=player and player:getVehicle();local service=C.service(v)
 if not service or v:getDriver()~=player then return end
 local title=getText('UI_VSC_ReleaseFlares')..' ('..tostring(service.count(v))..')'
 if VSC.CountermeasureFire.enabled() and service.count(v)>0 then
  title=title..' - '..getText('UI_VSC_FlareSafety_'..VSC.CountermeasureFire.status(v,service.config))
 end
 local item=context:addOption(title,player,C.request)
 item.notAvailable=not service.ready(player)
end
local held=false
local visuals=setmetatable({},{__mode="k"});local due=0
Events.OnTick.Add(function()
 local down=VSC.Settings and VSC.Settings.down('flares') or false
 if down and not held and not VSC.Settings.inputBlocked() then C.request(getPlayer()) end
 held=down
 local now=getTimestampMs();if now<due and due-now<250 then return end;due=now+250
 for _,v in ipairs(VSC.AircraftScan.list())do
  local service=C.service(v)
  for _,spec in ipairs(service and service.config.dispensers or {})do
   local p=v:getPartById(spec.part);local item=p and p:getInventoryItem()
   if p and visuals[p]~=item then VSC.ModelVisibility.all(p,item~=nil);visuals[p]=item end
  end
 end
end)
return C
