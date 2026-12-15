require "VSC/WaterState"
require "Vehicles/TimedActions/ISStartVehicleEngine"
require "Vehicles/TimedActions/ISRepairEngine"
local S=VSC.WaterState
S.hooks=S.hooks or {}
local function wrap(class,key,make)
    if S.hooks[class] and S.hooks[class][key]==class[key] then return end
    local original=class[key];class[key]=make(original)
    S.hooks[class]=S.hooks[class] or {};S.hooks[class][key]=class[key]
end
wrap(ISStartVehicleEngine,"isValid",function(original) return function(self,...)
    return not S.blocked(self.character:getVehicle()) and original(self,...)
end end)
wrap(ISStartVehicleEngine,"complete",function(original) return function(self,...)
    if S.blocked(self.character:getVehicle()) then return false end
    return original(self,...)
end end)
wrap(ISRepairEngine,"complete",function(original) return function(self,...)
    local v,p=self.vehicle,self.part;local before=p and p:getCondition()
    local result=original(self,...)
    -- Only this successful real repair action clears flooding, never passive
    -- condition restoration, the boundary guard, item migration or a failed action.
    if result and v and p and p:getId()=="Engine" and before then S.repaired(v,before,p:getCondition()) end
    return result
end end)
