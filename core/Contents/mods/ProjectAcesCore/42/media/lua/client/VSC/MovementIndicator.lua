require "VSC/TextSymbols"
require "VSC/Math"
VSC.MovementIndicator={}
local M=VSC.Math
-- World velocity, not indicated airspeed. Ground speed excludes suspension bounce.
function VSC.MovementIndicator.read(runtime,instruments)
    local body=runtime.body
    local ground=(instruments and instruments.grounded or not instruments and body and body.grounded==true) and not runtime.bench
    local core=getCore and getCore()
    local format=core and core.getOptionMeasurementFormat and core:getOptionMeasurementFormat()
    local imperial=format=="Imperial"
    local roadFactor=imperial and 3.6/1.609344 or 3.6
    local roadUnit=imperial and "UI_VSC_Mph" or "UI_VSC_Kmh"
    local value={unit=ground and roadUnit or "UI_VSC_Knots",reverse=false}
    local factor=ground and roadFactor or 3.6/1.852
    if body or instruments then
        local speed=instruments and instruments.speedMps or M.length(body.velocity)
        if ground and instruments then speed=instruments.signedGroundSpeedMps
        elseif ground then
            speed=math.sqrt(body.velocity.x^2+body.velocity.z^2)
            local forward=M.rotate(body.orientation,M.v(0,0,1))
            if body.velocity.x*forward.x+body.velocity.z*forward.z<0 then speed=-speed end
        end
        value.current=speed*factor
        if not ground then value.secondaryCurrent=speed*roadFactor;value.secondaryUnit=roadUnit end
        if runtime.armed and not runtime.manualPause then
            if ground and runtime.result then value.target=runtime.result.targetSpeed
            elseif not runtime.bench and runtime.autopilot then value.target=runtime.autopilot.speed end
            if value.target~=nil then
                if not ground then value.secondaryTarget=value.target*roadFactor end
                value.target=value.target*factor
            end
        end
    end
    value.reverse=ground and value.target~=nil and value.target<0 or false
    return value
end
function VSC.MovementIndicator.format(speed)
    if speed==nil then return VSC.TextSymbols.missing end
    -- Avoid a distracting -0.0 at rest without hiding measurable taxi creep.
    if math.abs(speed)<0.05 then speed=0 end
    return string.format("%.1f",speed)
end
