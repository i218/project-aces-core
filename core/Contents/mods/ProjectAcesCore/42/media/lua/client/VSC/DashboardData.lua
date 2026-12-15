require "VSC/Math"
require "VSC/CockpitState"
require "VSC/MovementIndicator"
require "VSC/AvionicsAdapter"
require "VSC/AircraftSystems"
require "VSC/AircraftCardReader"
VSC.DashboardData={}
local D,M=VSC.DashboardData,VSC.Math
function D.read(player,runtime)
    local v=VSC.AircraftCardReader.context(player)
    if not v then return end
    local snapshot=VSC.AvionicsAdapter.get(v);local i=snapshot or {}
    local movement=(snapshot or runtime.body) and VSC.MovementIndicator.read(runtime,snapshot) or {unit='UI_VSC_Knots'}
    local d=VSC.Registry.get(v);local warning=VSC.StallWarningAdapter and VSC.StallWarningAdapter.state
    local a=i.attitude or {}
    local status=warning and warning.active and 'Stall' or movement.reverse and 'Reverse' or not v:isEngineRunning() and 'EngineOff' or i.grounded and 'Taxi' or 'Flight'
    return {vehicle=v,definition=d,instruments=i,movement=movement,status=status,
        speed=movement.current,target=movement.target,unit=movement.unit,secondary=movement.secondaryCurrent,secondaryUnit=movement.secondaryUnit,
        altitude=i.altitudeM,agl=i.aglM,vertical=i.verticalSpeedMps,heading=i.headingRad,
        pitch=M.number(a.pitch) or 0,roll=M.number(a.roll) or 0,
        fuel=i.fuelFraction and M.clamp(i.fuelFraction,0,1)*100,
        internalFuel=(i.internalFuelFraction or i.fuelFraction) and M.clamp(i.internalFuelFraction or i.fuelFraction,0,1)*100,
        externalFuel=i.externalFuelFraction and M.clamp(i.externalFuelFraction,0,1)*100,
        rpm=i.engineRpm,throttle=(runtime.throttle or 0)*100,afterburner=(runtime.afterburner or 0)*100,
        parking=runtime.parkingBrake==true,brake=runtime.result and runtime.result.wheelBrake,
        alpha=i.alphaRad and math.deg(i.alphaRad),g=i.normalG,
        gear=d.retraction and VSC.RetractableGear.status(v,d) or nil,
        flaps=i.flaperons and i.flaperons.mode,nav=d.navigationLights and VSC.NavigationLights.selected(v,d),lights=v:getHeadlightsOn(),
        card=VSC.AircraftCardReader.read(player),player=player}
end
local function condition(value)
    if M.finite(value) and value>=0 then return value end
end

function D.systems(vehicle)
    local authority=VSC.CockpitState and VSC.CockpitState.get(vehicle)
    local profile=VSC.AircraftSystems.get(vehicle)
    local mechanics=profile and profile.mechanics
    if mechanics and mechanics.snapshot then
        local result={}
        for _,group in ipairs(mechanics.snapshot(vehicle))do
            if not group.excluded then
                local rows={};local weakest
                for _,row in ipairs(group.parts)do
                    local part=row.part;local remote=authority and part and authority.parts[part:getId()]
                    local missing=row.missing
                    if remote then missing=not remote.installed end
                    if not missing then
                        local value=condition(remote and remote.condition or row.condition)
                        rows[#rows+1]={part=part,name=row.name,condition=value}
                        if value~=nil then weakest=weakest and math.min(weakest,value) or value end
                    end
                end
                if #rows>0 then result[#result+1]={key=group.key,name=group.name,parts=rows,condition=weakest}end
            end
        end
        return result
    end
    -- Unprofiled future aircraft still expose real serviceable components.
    local parts={}
    for i=0,vehicle:getPartCount()-1 do
        local p=vehicle:getPartByIndex(i)
        local id=p:getId();local remote=authority and authority.parts[id]
        local missing=not remote and p:getTable('install') and not p:getInventoryItem() or remote and not remote.installed
        if p:getCategory()~='nodisplay' and not missing then
            parts[#parts+1]={name=getTextOrNull('IGUI_VehiclePart'..id) or id,part=p,condition=condition(remote and remote.condition or p:getCondition())}
        end
    end
    table.sort(parts,function(a,b)
        local first,second=a.part:getId(),b.part:getId()
        if first==second then return false end
        if first=='Engine' then return true end
        if second=='Engine' then return false end
        return first<second
    end)
    return {{key='Other',name=getText('UI_VSC_Dash_Condition'),parts=parts}}
end
return D
