require "VSC/Math"
require "VSC/CockpitState"
require "VSC/Registry"
require "VSC/RateObserver"
require "VSC/Weapons/Geometry"
require "VSC/Weapons/World"
VSC.Cannon={sessions={},shots={},poses=setmetatable({},{__mode="k"}),maxShots=1024,maxSessions=16}
local C,M,B=VSC.Cannon,VSC.Math,VSC.Ballistics
function C.config(v)
 local d=v and VSC.Registry.get(v);local c=d and d.weapons and d.weapons.cannon
 return c and c.part and c.item and c.ammoPart and c.belt and c.roundsPerSecond and c or nil
end
function C.magazine(v,c)
 local p=v:getPartById(c.ammoPart);local bag=p and p:getItemContainer();if not bag then return end
 local items=bag:getItems()
 -- One belt at a time, no recursive access to packed reserves.
 for i=0,items:size()-1 do local item=items:get(i)
  if item:getFullType()==c.belt and item:getCurrentAmmoCount()>0 then return item end
 end
end
-- Cockpit inventory total; the feed mechanism still consumes one belt at a time.
function C.ammunition(v,c)
 local count=(VSC.CockpitState and VSC.CockpitState.count(v,'gun'));if count~=nil then return count end
 local p=c and v:getPartById(c.ammoPart);local bag=p and p:getItemContainer();if not bag then return 0 end
 local items=bag:getItems();local total=0
 for i=0,items:size()-1 do local item=items:get(i)
  if item:getFullType()==c.belt then total=total+math.max(0,M.number(item:getCurrentAmmoCount()) or 0)end
 end
 return total
end
function C.operational(player)
 local v=player and player:getVehicle();local c=C.config(v)
 if not c or player:isDead()or v:getDriver()~=player or v:isRemovedFromWorld() or v:getBatteryCharge()<=0 then return false end
 local p=v:getPartById(c.part);local item=p and p:getInventoryItem()
 return item and item:getFullType()==c.item and p:getCondition()>0 or false
end
function C.ready(player)
 local v=player and player:getVehicle();local c=C.config(v)
 return C.operational(player) and C.magazine(v,c)~=nil or false
end
function C.body(v)
 local function vec(n)return M.v(n:x(),n:y(),n:z())end
 local forward=M.unit(vec(v:getForwardVector(Vector3f.new())));local up=M.unit(vec(v:getUpVector(Vector3f.new())))
 local origin=vec(v:getWorldPos(0,0,0,Vector3f.new()))
 local position=M.v(origin.x,origin.z*B.scale,origin.y);local velocity=vec(v:getLinearVelocity(Vector3f.new()))
 local q=M.fromBasis(M.unit(M.cross(up,forward)),up,forward);local now=getTimestampMs();local old=C.poses[v]
 local rates,observation
 if old and old.at==now then rates=old.rates;observation=old.observation
 else rates,observation=VSC.RateObserver.step(old and old.observation,q,old and (now-old.at)/1000 or 0,C)end
 C.poses[v]={at=now,rates=rates,observation=observation}
 return {position=position,orientation=q,velocity=velocity,rates=rates}
end
function C.shot(v,c)
 local body=C.body(v)
 local shot=VSC.WeaponGeometry.shot(body,c);shot.age=0;shot.life=c.lifeSeconds or 3;shot.vehicle=v
 return shot,body
end
function C.predict(v,c)
 local shot,body=C.shot(v,c);local start=M.v(shot.position.x,shot.position.y,shot.position.z)
 local far=B.point(shot.position,shot.velocity,math.min(.8,shot.life))
 for i=1,math.ceil(shot.life/.05)do
  local hit,expired=B.advance(shot,.05,VSC.CannonWorld.trace)
  if hit then return not hit.blocked and hit.position or nil,body,hit,far end
  if expired then break end
 end
 return nil,body,nil,far
end
function C.trigger(player,on)
 if isClient() or type(on)~='boolean' then return false end
 local v=player and player:getVehicle()
 if not on then if v and C.sessions[v] and C.sessions[v].player==player then C.sessions[v]=nil end;return true end
 if not C.ready(player) or (isGamePaused and isGamePaused())then return false end
 local now=getTimestampMs();local record=C.sessions[v]
 if not record then
  local count=0;for _ in pairs(C.sessions)do count=count+1 end;if count>=C.maxSessions then return false end
  record={player=player,at=now,credit=1,untilTime=now+250};C.sessions[v]=record
 end
 if record.player~=player then return false end
 record.untilTime=now+250;return true
end
function C.request(player,on)
 if isClient()then sendClientCommand(player,'VSCCannon','trigger',{on=on});return true end
 return C.trigger(player,on)
end
function C.reset()C.sessions={};C.shots={};C.poses=setmetatable({},{__mode="k"});C.at=nil end
function C.tick()
 if isClient()then return end
 local now=getTimestampMs();local elapsed=C.at and (now-C.at)/1000 or 0;C.at=now
 if (isGamePaused and isGamePaused()) or elapsed<0 or elapsed>.25 then C.reset();C.at=now;return end
 for v,s in pairs(C.sessions)do
  if s.untilTime<now or not C.ready(s.player) or s.player:getVehicle()~=v then C.sessions[v]=nil
  else
   local c=C.config(v);local dt=math.max(0,math.min(.1,(now-s.at)/1000));s.at=now
   s.credit=math.min(10,s.credit+dt*c.roundsPerSecond)
   local count=math.floor(s.credit);local item=C.magazine(v,c);count=math.min(count,item and item:getCurrentAmmoCount() or 0,C.maxShots-#C.shots)
   if count>0 then
    for i=1,count do
     local shot=C.shot(v,c);shot.owner=s.player;shot.age=0;C.shots[#C.shots+1]=shot
     s.sequence=(s.sequence or 0)+1
     if s.sequence%5==1 then
      if isServer()then sendServerCommand('VSCCannon','tracer',{position=shot.position,velocity=shot.velocity})
      elseif VSC.CannonTrails then VSC.CannonTrails.add(shot.position,shot.velocity,shot.life)end
     end
    end
    s.credit=s.credit-count;item:setCurrentAmmoCount(item:getCurrentAmmoCount()-count);item:syncItemFields()
    if now>=(s.effectAt or 0) then
     s.effectAt=now+100
     if v.getEmitter then v:getEmitter():playSound(c.sound or 'M16Shoot')end
     if addSound then addSound(s.player,v:getX(),v:getY(),v:getZ(),150,100)end
     if isServer() then sendServerCommand('VSCCannon','burst',{id=v:getId()})end
    end
   end
  end
 end
 for i=#C.shots,1,-1 do
  local shot=C.shots[i];local hit,expired=B.advance(shot,elapsed,VSC.CannonWorld.trace)
  if hit and hit.object and VSC.CannonDamage then VSC.CannonDamage.hit(shot,hit)end
  if hit or expired then table.remove(C.shots,i)end
 end
end
return C
