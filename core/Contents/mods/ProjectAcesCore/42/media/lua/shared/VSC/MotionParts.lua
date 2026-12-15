require "VSC/AircraftStorage"
require "VSC/CockpitInstruments"
VSC.MotionParts={}
function VSC.MotionParts.new(config)
local S={}
function S.init(vehicle,part)
    local visible=not part:getId():match("^VSCEffect") and not part:getId():match("Wear%d+$") and part:getId()~="VSCFloatCushion"
    for _,group in ipairs(config.motion) do
        if group.part==part:getId() then visible=config.gear.visible(vehicle,group);break end
    end
    for _,g in ipairs(config.water) do
        if g.part==part:getId() then
            if g.waterFloat then local s=VSC.WaterState and VSC.WaterState.get(vehicle);visible=s and s.floating or false
            elseif g.wear then
                local canopy=vehicle:getPartById(g.wear.part)
                visible=canopy and canopy:getInventoryItem()~=nil and math.floor(math.min(1,math.max(0,(100-canopy:getCondition())/40))*9+.5)==g.wear.level or false
            end
            break
        end
    end
    for _,group in ipairs(config.motion)do
        if group.part==part:getId() and group.gauge then visible=VSC.CockpitInstruments.visible(VSC.CockpitInstruments.values(nil),group.gauge);break end
    end
    VSC.AircraftStorage.initPart(vehicle,part,visible)
end
return S
end
return VSC.MotionParts
