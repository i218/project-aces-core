require "VSC/Motion"
require "VSC/RetractableGear"
VSC.GearParts={services={}}
function VSC.GearParts.new(legs)
local S={legs=legs,vehicles=setmetatable({},{__mode='k'}),states=setmetatable({},{__mode="k"})}
function S.present(vehicle,id)
    local part=vehicle:getPartById(id)
    return part and part:getInventoryItem()~=nil or false
end
function S.visible(vehicle,group)
    if group.retraction and group.retraction.hideWhenStowed then
        local definition=VSC.Registry and VSC.Registry.get(vehicle)
        local position=definition and VSC.RetractableGear.position(vehicle,definition) or 1
        if not VSC.Motion.gearVisible(group.retraction,position) then return false end
    end
    for _,id in ipairs(group.visibleParts or {}) do
        if not S.present(vehicle,id) then return false end
    end
    return true
end
-- The native script has exactly three wheel rays; indices are resolved by part ID.
function S.support(vehicle,force)
    if not vehicle.setTireRemoved then return end -- VirtualVehicle has no Bullet body.
    local state=S.states[vehicle]
    if not state then state={};S.states[vehicle]=state end
    for _,leg in ipairs(S.legs) do
        local removed=not (S.present(vehicle,"Tire"..leg.id) and S.present(vehicle,"Suspension"..leg.id))
        if force or state[leg.id]~=removed then
            local part=vehicle:getPartById("Tire"..leg.id)
            if part then vehicle:setTireRemoved(part:getWheelIndex(),removed) end
            state[leg.id]=removed

        end
    end
end
function S.watch(v)S.vehicles[v]=true;S.support(v)end
VSC.GearParts.services[#VSC.GearParts.services+1]=S
return S
end
local due=0
Events.OnTick.Add(function()
 if isClient()then return end
 local now=getTimestampMs();if now<due and due-now<250 then return end;due=now+250
 for _,service in ipairs(VSC.GearParts.services)do for v in pairs(service.vehicles)do service.support(v)end end
end)
return VSC.GearParts
