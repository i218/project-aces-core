require 'VSC/Registry'
require 'VSC/AvionicsAdapter'
require 'VSC/WaterState'
require 'VSC/SeatAccess'
VSC.CabinEnvironment={}
local C=VSC.CabinEnvironment
function C.sealed(v,d)
 local spec=d and d.canopy;local p=spec and v:getPartById(spec.doorPart)
 if not p or not p:getInventoryItem()or p:getCondition()<=(spec.sealCondition or 60)then return false end
 local door=p:getDoor();if not door or door:isOpen()then return false end
 local window=p.getWindow and p:getWindow()
 return not window or not window:isSmashed()
end
function C.protected(player)
 if VSC.SeatAccess.external(player)then return false end
 local v=player and player:getVehicle();local d=v and VSC.Registry.get(v)
 if not d then return false end
 if C.sealed(v,d)then return true end
 local state=VSC.WaterState.get(v);if state and state.floating then return false end
 local reading=VSC.AvionicsAdapter.get(v)
 local contact=VSC.ContactAdapter and VSC.ContactAdapter.records[v]
 return reading and reading.grounded==false and (reading.aglM and reading.aglM>2 or contact and contact.clear==true)or false
end
function C.update(player)
 if not player then return end
 local protected=C.protected(player)
 if VSCSetAircraftCabinProtection then VSCSetAircraftCabinProtection(player,player:getVehicle(),protected)end
 -- No global disease/healing setters: this is only the ambient corpse rate.
 if protected then player:setCorpseSicknessRate(0)end
end
Events.OnPlayerUpdate.Add(function(player)
 local ok,err=pcall(C.update,player)
 if not ok and C.error~=tostring(err)then C.error=tostring(err);print('[VSC] cabin environment: '..C.error)end
end)
return C
