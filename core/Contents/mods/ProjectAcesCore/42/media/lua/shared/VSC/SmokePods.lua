require 'VSC/Weapons/Missiles'
VSC.SmokePods={owners=setmetatable({},{__mode='k'})}
local S=VSC.SmokePods
function S.config(v)local d=VSC.Registry.get(v);return d and d.smokePods end
function S.loaded(v,c)return VSC.Missiles.loaded(v,c)end
function S.state(v,c)local p=v and c and v:getPartById(c.statePart);return p and p:getModData().VSCDisplaySmoke,p end
function S.selected(v,c)local state=S.state(v,c);return type(state)=='table'and state.on==true or false end
function S.remaining(entry,c)
 local value=entry.item:getModData().VSCSmokeSeconds
 return VSC.Math.finite(value)and math.max(0,math.min(c.seconds,value))or c.seconds
end
function S.set(player,on)
 if isClient()then return false end
 local v=player and player:getVehicle();local c=v and S.config(v)
 if not c or type(on)~='boolean'or player:isDead()or v:getDriver()~=player or v:isRemovedFromWorld()then return false end
 local _,part=S.state(v,c);if not part then return false end
 if on then
  if v:getBatteryCharge()<=0 then return false end
  local available=false
  for _,entry in ipairs(S.loaded(v,c))do if S.remaining(entry,c)>0 then available=true end end
  if not available then return false end
 end
 part:getModData().VSCDisplaySmoke={on=on};v:transmitPartModData(part)
 S.owners[v]=on and player or nil
 return true
end
function S.stop(v,c)
 local _,part=S.state(v,c)
 if part then part:getModData().VSCDisplaySmoke={on=false};v:transmitPartModData(part)end
 S.owners[v]=nil
end
function S.burn(v,c,seconds)
 if isClient()then return end
 if not S.selected(v,c)then return end
 local pilot=v:getDriver()
 if not pilot or pilot:isDead()or S.owners[v]~=pilot or v:getBatteryCharge()<=0 or v:isRemovedFromWorld()then S.stop(v,c);return end
 if not VSC.Math.finite(seconds)or seconds<=0 or seconds>.5 then return end
 local live=false
 for _,entry in ipairs(S.loaded(v,c))do
  local remaining=S.remaining(entry,c)
  if remaining>0 then
   -- Burn only while flowing; the switch may be armed while parked.
   if math.abs(v:getCurrentSpeedKmHour())>=c.minimumKmh then
    remaining=math.max(0,remaining-seconds)
    entry.item:getModData().VSCSmokeSeconds=remaining
    if math.floor(remaining)~=math.floor(remaining+seconds)or remaining==0 then v:transmitPartItem(entry.part)end
   end
   live=live or remaining>0
  end
 end
 if not live then S.stop(v,c)end
end
function S.toggle(player)
 local v=player and player:getVehicle();local c=v and S.config(v);if not c then return end
 local on=not S.selected(v,c)
 if isClient()then sendClientCommand(player,'VSC','displaySmoke',{vehicleId=v:getId(),on=on})else S.set(player,on)end
end
return S
