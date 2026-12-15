VSC=VSC or {};VSC.ComponentRepairs={}
function VSC.ComponentRepairs.new(config)
 local S={}
 function S.repair(data,character,method)
  character=character or data:getCharacter();local rule=config.methods[method]
  if not character or not rule then return false end
  local level=character:getPerkLevel(config.perk)
  if level<config.minimum then return false end
  local item=data:getFirstInputItemWithFlag('IsDamaged')
  if not item or not config.items[item:getFullType()]then return false end
  level=math.min(config.maximum,level)
  local gain=rule.base+(level-config.minimum)*rule.step
  local maximum=item:getConditionMax();local before=item:getCondition()
  item:setCondition(math.min(maximum,before+math.max(1,math.floor(maximum*gain/100+.5))));item:syncItemFields()
  return item:getCondition()>before
 end
 for name in pairs(config.methods)do local method=name;S[name]=function(data,character)return S.repair(data,character,method)end end
 return S
end
return VSC.ComponentRepairs
