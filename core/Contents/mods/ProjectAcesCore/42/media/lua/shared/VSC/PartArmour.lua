require 'VSC/Math'
VSC.PartArmour={records=setmetatable({},{__mode='k'})}
local A=VSC.PartArmour
function A.damage(v,d,id,amount)
 local config=d and d.partArmour and d.partArmour[id]
 local target=v:getPartById(id);if not target then return false end
 local shield=config and v:getPartById(config.part)
 local absorb=shield and shield:getInventoryItem()and math.min(amount,math.max(0,shield:getCondition()))or 0
 if absorb>0 then shield:setCondition(shield:getCondition()-absorb);v:transmitPartCondition(shield)end
 local rest=amount-absorb
 if rest>0 then target:setCondition(math.max(0,target:getCondition()-rest));v:transmitPartCondition(target)end
 return true
end
function A.guard(v,d)
 if isClient()or VSCRegisterAircraftPartArmour or not d.partArmour then return end
 local records=A.records[v]or {};A.records[v]=records
 for id,config in pairs(d.partArmour)do
  local target=v:getPartById(id);local shield=v:getPartById(config.part)
  local old=records[id]
  if target and shield then
   local item=target:getInventoryItem();local shell=shield:getInventoryItem();local current=target:getCondition()
   if old and old.item==item and old.shell==shell and item and shell and current<old.condition then
    local absorb=math.min(old.condition-current,math.max(0,shield:getCondition()))
    if absorb>0 then target:setCondition(current+absorb);shield:setCondition(shield:getCondition()-absorb);v:transmitPartCondition(target);v:transmitPartCondition(shield)end
   end
   records[id]={item=item,shell=shell,condition=target:getCondition()}
  else records[id]=nil end
 end
end
return A
