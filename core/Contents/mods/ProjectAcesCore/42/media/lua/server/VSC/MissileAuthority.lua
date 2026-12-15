require 'VSC/PartArmour'
require 'VSC/Weapons/MissileBodies'
require 'VSC/EngineShield'
local S,M=VSC.Missiles,VSC.Math
function S.playerDamageAllowed(owner,person)
 if not owner or owner:isDead()or person==owner then return false end
 local options=isServer()and getServerOptions()
 if not options or not options:getBoolean('PVP')then return false end
 if options:getBoolean('SafetySystem')and (person:getSafety():isEnabled()or owner:getSafety():isEnabled())then return false end
 local a,b=Faction.getPlayerFaction(owner),Faction.getPlayerFaction(person)
 return not a or a~=b
end
function S.damageAllowed(owner,v)
 if not owner or owner:isDead()then return false end
 local square=getCell():getGridSquare(math.floor(v:getX()),math.floor(v:getY()),0)
 local safe=square and SafeHouse.isSafeHouse(square,nil,false)
 if safe then return false end
 for i=0,v:getMaxPassengers()-1 do
  local person=v:getCharacter(i)
  if person and instanceof(person,'IsoPlayer')and not (person.isNpc and person:isNpc())and not S.playerDamageAllowed(owner,person)then return false end
 end
 return true
end
function S.explode(shot,target)
 if not S.damageAllowed(shot.owner,target)then return end
 local d=VSC.Registry.get(target);local profile=d and d.damage;local parts=profile and profile.missileParts or
  {Engine=1,GasTank=.6,Battery=.7,TireFrontLeft=.8,TireRearLeft=.8,TireRearRight=.8}
 for id,factor in pairs(parts)do
  local part=target:getPartById(id);local damage=math.floor(shot.config.damage*factor)
  if part and part:getInventoryItem()and damage>0 then
   if d and d.partArmour and d.partArmour[id]then VSC.PartArmour.damage(target,d,id,damage)
   elseif id=='Engine'then VSC.EngineShield.damage(target,d,damage)
   else
    local skin=id=='GasTank'and d and d.fuelShield and target:getPartById(d.fuelShield.part)
    local hit=skin and skin:getInventoryItem()and skin:getCondition()>0 and skin or part
    hit:setCondition(math.max(0,hit:getCondition()-damage));target:transmitPartCondition(hit)
   end
  end
 end
 target:updateTotalMass()
 if VSC.BombDamage then S.worldImpact(shot,{},target)end
 if target.getEmitter then target:getEmitter():playSound('VSCMissileImpact')end
 if isServer()then sendServerCommand('VSCMissiles','impact',{position=shot.position})
 elseif VSC.MissileEffects then VSC.MissileEffects.impact(shot.position)end
end
function S.worldImpact(shot,hit,direct)
 if not VSC.BombDamage then return end
 VSC.BombDamage.explode(shot,hit,{radius=shot.config.blastRadius or 4,damage=shot.config.damage,
  ignites=shot.config.ignites~=false},direct,direct~=nil)
end
Events.OnClientCommand.Add(function(module,command,player,args)
 if module~='VSCMissiles'or type(args)~='table'or not player then return end
 if command=='next'then S.select(player)elseif command=='launch'then S.launch(player)end
end)
Events.OnTick.Add(S.tick)
Events.OnGameStart.Add(function()S.controllers=setmetatable({},{__mode='k'});S.shots={};S.at=nil end)
