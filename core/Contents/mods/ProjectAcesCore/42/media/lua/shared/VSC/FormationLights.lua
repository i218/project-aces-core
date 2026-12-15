require "VSC/NavigationLights"
VSC.FormationLights={records=setmetatable({},{__mode="k"})}
local F=VSC.FormationLights
function F.selected(v,d)
 local p=d and d.formationLights and v and v:getPartById(d.formationLights.statePart)
 local state=p and p:getModData().VSCFormationLights
 return type(state)=="table" and state.on==true or false
end
function F.enabled(v,d) return F.selected(v,d) and v:getBatteryCharge()>0 end
function F.restore(v,d)
 for _,spec in ipairs(d.formationLights and d.formationLights.lights or {}) do
  local part=v:getPartById(spec.part)
  if part then VSC.NavigationLights.visual(part,F.enabled(v,d),spec) end
 end
end
-- Share the existing lights scan; native visibility changes only on power/state/model revisions.
function F.step(v,d)
 local active=F.enabled(v,d);local row=F.records[v]
 if not row then row={};F.records[v]=row end
 for i,spec in ipairs(d.formationLights.lights) do
  local part=v:getPartById(spec.part);local old=row[i]
  if VSCSetAircraftPointLight and spec.point then
   local p=spec.point;local c=spec.colour or {r=.18,g=.3,b=.2}
   VSCSetAircraftPointLight(v,i-1,p.x,p.y,p.z,c.r,c.g,c.b,part and active and (spec.radius or 2) or 0)
  end
  if part and (not old or old.part~=part or old.active~=active or old.revision~=VSC.ModelVisibility.revision(part)) then
   VSC.NavigationLights.visual(part,active,spec)
   row[i]={part=part,active=active,revision=VSC.ModelVisibility.revision(part)}
  elseif not part then row[i]=nil end
 end
end
function F.init(v,part)
 local d=VSC.Registry and VSC.Registry.get(v)
 if d then F.restore(v,d) end
end
function F.set(v,d,on)
 if type(on)~="boolean" or not d or not d.formationLights then return false end
 local p=v:getPartById(d.formationLights.statePart);if not p then return false end
 if F.selected(v,d)~=on then p:getModData().VSCFormationLights={on=on};v:transmitPartModData(p) end
 F.restore(v,d);return true
end
function F.toggle(player)
 local v=player and player:getVehicle();local d=VSC.Registry.get(v)
 if not d or not d.formationLights or v:getDriver()~=player then return end
 local on=not F.selected(v,d)
 if isClient() then sendClientCommand(player,"VSC","formationLights",{vehicleId=v:getId(),on=on}) else F.set(v,d,on) end
 if VSC.FlightRecorder and getTimestampMs then
  VSC.FlightRecorder.note(v,0,getTimestampMs(),on and "ACTION: FORMATION ON" or "ACTION: FORMATION OFF")
 end
end
function F.consume(v,d,minutes)
 if isClient() or not F.enabled(v,d) or v:isEngineRunning() or not VSC.Math.finite(minutes) or minutes<=0 then return end
 VehicleUtils.chargeBattery(v,-(d.formationLights.batteryDrainPerMinute or .000005)*math.min(minutes,5))
end
return F
