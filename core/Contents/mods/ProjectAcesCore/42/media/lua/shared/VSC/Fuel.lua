require "VSC/Math"
-- Optional pack-owned external reservoirs; internal native units retain their existing scale.
VSC.Fuel={}
local F,M=VSC.Fuel,VSC.Math
function F.external(vehicle,definition)
    local result={};local p=definition and definition.fuel
    if not p or not vehicle.getPartById then return result end
    for _,id in ipairs(p.externalParts) do
        local part=vehicle:getPartById(id);local item=part and part:getInventoryItem()
        local tank=item and p.tanks[item:getFullType()]
        if tank then
            local capacity=math.max(0,M.number(part:getContainerCapacity()) or 0)
            local amount=M.clamp(M.number(part:getContainerContentAmount()) or 0,0,capacity)
            result[#result+1]={part=part,id=id,amount=amount,capacity=capacity,kg=amount*p.densityKgL}
        end
    end
    return result
end
function F.read(vehicle,definition)
    local mass=definition and definition.mass;local internal=mass and mass.nativeFuelPart and vehicle.getPartById and vehicle:getPartById(mass.nativeFuelPart)
    local installed=internal and internal:getInventoryItem()~=nil or false
    local capacity=installed and (M.number(internal:getContainerCapacity()) or 0) or 0
    local amount=installed and (M.number(internal:getContainerContentAmount()) or 0) or 0
    local fraction=capacity>0 and M.clamp(amount/capacity,0,1) or 0
    local kg=fraction*(mass and mass.fullInternalFuelKg or 0);local externalKg,externalCapacityKg=0,0
    for _,tank in ipairs(F.external(vehicle,definition)) do externalKg=externalKg+tank.kg;externalCapacityKg=externalCapacityKg+tank.capacity*definition.fuel.densityKgL end
    return {installed=installed,internalKg=kg,externalKg=externalKg,totalKg=kg+externalKg,
        internalFraction=fraction,internalUnits=amount,internalCapacity=capacity,
        externalCapacityKg=externalCapacityKg,externalFraction=externalCapacityKg>0 and externalKg/externalCapacityKg or nil,
        capacityKg=(installed and mass.fullInternalFuelKg or 0)+externalCapacityKg}
end
return F
