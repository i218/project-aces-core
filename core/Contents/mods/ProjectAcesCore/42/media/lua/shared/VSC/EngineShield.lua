require "VSC/Math"
VSC.EngineShield={records=setmetatable({},{__mode="k"})}
local S=VSC.EngineShield
function S.full(d)
    local vars=type(SandboxVars)=="table" and SandboxVars or {}
    local individual=d and d.sandboxGroup and vars[d.sandboxGroup]
    local override=type(individual)=="table" and individual.FullEngineShield
    if override==0 then return false end
    if override==1 then return true end
    local common=vars.VehicleSystemsCore
    return type(common)=="table" and common.FullEngineShield==true or false
end
function S.part(v,d)
    local p=d and d.engineShield
    return p and v.getPartById and v:getPartById(p.part)
end
function S.factor(v,d)
    if not d or not d.engineShield then return 1 end
    local part=S.part(v,d)
    local health=part and part:getInventoryItem() and part:getCondition() or 0
    return 1-d.engineShield.maxLoss*(1-VSC.Math.clamp(health/100,0,1))
end
-- Our damage sources route before touching the engine; no repair or stale restore.
function S.damage(v,d,amount)
    local shield=S.part(v,d)
    local target=shield and shield:getInventoryItem() and shield:getCondition()>0 and shield or v:getPartById("Engine")
    if target then target:setCondition(math.max(0,target:getCondition()-amount));v:transmitPartCondition(target) end
end
-- Authority-only Lua fallback for native/third-party engine damage between ticks.
-- Native hood protection is retained; the optional Bridge intercepts damage earlier.
function S.guard(v,d,target,records)
    target=target or "Engine";records=records or S.records
    if isClient() then return end
    local engine=v:getPartById(target);local shield=S.part(v,d)
    if not engine or not shield then records[v]=nil;return end
    local previous=records[v];local current=engine:getCondition();local item=engine:getInventoryItem()
    local installed=shield:getInventoryItem()
    local beganProtected=target=="Engine" and S.full(d) and previous and previous.shield==shield
        and previous.shieldItem==installed and previous.shieldCondition>0
    if previous and previous.engine==engine and previous.item==item and current<previous.condition
        and installed and (shield:getCondition()>0 or beganProtected) then
        local damage=previous.condition-current
        local absorbed=previous.shield==shield and previous.shieldItem==shield:getInventoryItem() and math.max(0,previous.shieldCondition-shield:getCondition()) or 0
        engine:setCondition(previous.condition);v:transmitPartCondition(engine)
        if damage>absorbed then shield:setCondition(math.max(0,shield:getCondition()-damage+absorbed));v:transmitPartCondition(shield) end
        current=engine:getCondition()
    end
    records[v]={engine=engine,item=item,condition=current,shield=shield,shieldItem=shield:getInventoryItem(),shieldCondition=shield:getCondition()}
end
S.fuelRecords=setmetatable({},{__mode="k"})
function S.guardFuel(v,d)
    if d and d.fuelShield then S.guard(v,{engineShield=d.fuelShield},"GasTank",S.fuelRecords) end
end
return S
