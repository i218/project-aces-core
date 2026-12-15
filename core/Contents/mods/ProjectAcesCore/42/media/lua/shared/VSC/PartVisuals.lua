require "VSC/ModelVisibility"
require "VSC/AircraftSystems"
VSC.PartVisuals={services={}}
function VSC.PartVisuals.new(config)
 local S={vehicles=setmetatable({},{__mode='k'}),states=setmetatable({},{__mode='k'})}
 function S.update(v,force)
  local source=v:getPartById(config.source);local target=v:getPartById(config.target);local visible=source and source:getInventoryItem()~=nil or false
  if target and (force or S.states[v]~=visible)then VSC.ModelVisibility.all(target,visible);S.states[v]=visible end
 end
 function S.init(v)
  if v:getScriptName()~=config.script then return end
  S.vehicles[v]=true;S.update(v,true)
 end
 function S.seatChanged(v,part)
  if not isClient() and config.removedKey then part:getModData()[config.removedKey]=part:getInventoryItem()==nil;v:transmitPartModData(part)end
  S.init(v)
 end
 function S.seatUninstall(v,part,person)return not v:isSeatOccupied(config.seat or 0) and Vehicles.UninstallTest.Default(v,part,person)end
 VSC.PartVisuals.services[#VSC.PartVisuals.services+1]=S;return S
end
local due=0
Events.OnTick.Add(function()
 local now=getTimestampMs();if now<due and due-now<250 then return end;due=now+250
 for _,service in ipairs(VSC.PartVisuals.services)do for v in pairs(service.vehicles)do service.update(v)end end
end)
return VSC.PartVisuals
