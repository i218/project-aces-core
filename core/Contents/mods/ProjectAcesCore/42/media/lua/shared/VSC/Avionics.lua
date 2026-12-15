require "VSC/Math"
require "VSC/FlightMarkers"
-- Read-only, SI/radians instrument calculations. No rendering, authority or control inputs.
VSC.Avionics={}
local A,M=VSC.Avionics,VSC.Math
local function wrap(a) return math.atan2(math.sin(a),math.cos(a)) end
function A.attitude(orientation,previousRoll)
    local up=M.rotate(M.conjugate(M.normalize(orientation)),M.v(0,1,0))
    local horizontal=math.sqrt(up.x*up.x+up.y*up.y)
    return {roll=horizontal>1e-6 and math.atan2(up.x,up.y) or (previousRoll or 0),pitch=math.atan2(up.z,horizontal)}
end
local function bearing(v) return (math.atan2(v.x,-v.z)+2*math.pi)%(2*math.pi) end
function A.calculate(body,definition,previous,dt,environment)
    local q=M.normalize(body.orientation);local v=body.velocity
    local forward=M.rotate(q,M.v(0,0,1));local up=M.rotate(q,M.v(0,1,0))
    local horizontal=math.sqrt(v.x*v.x+v.z*v.z)
    local wind=environment and environment.windVelocity or M.v()
    local air=M.sub(v,wind);local localAir=M.rotate(M.conjugate(q),air);local speed=M.length(air)
    -- Directional airflow/path readings are undefined during suspension settling.
    local pathValid=M.length(v)>1
    local airflowValid=speed>1
    local headingValid=forward.x^2+forward.z^2>1e-8
    local attitude=A.attitude(q,previous and previous.attitude.roll)
    local f=definition.flight;local gravity=definition.physics.gravity
    local result={attitude=attitude,headingValid=headingValid,
        headingRad=headingValid and bearing(forward) or (previous and previous.headingRad),
        trackRad=horizontal>.1 and bearing(v) or nil,
        signedGroundSpeedMps=(v.x*forward.x+v.z*forward.z<0 and -1 or 1)*horizontal,groundSpeedMps=horizontal,speedMps=M.length(v),verticalSpeedMps=v.y,altitudeM=body.position.y,
        modelAirspeedMps=speed*(f.airSpeedScale or 1),airModel=environment and environment.windVelocity and "wind-relative" or "simulation-still-air",
        flightPathRad=pathValid and math.atan2(v.y,horizontal) or nil,
        flightPathBody=VSC.FlightMarkers.localPath(q,v),
        alphaRad=airflowValid and math.atan2(-localAir.y,localAir.z) or nil,
        sideslipRad=airflowValid and math.atan2(localAir.x,math.sqrt(localAir.y^2+localAir.z^2)) or nil,
        position=M.v(body.position.x,body.position.y,body.position.z),grounded=body.grounded==true,fullContact=body.fullContact==true,massKg=body.mass,
        rates=body.rates and M.v(body.rates.x,body.rates.y,body.rates.z) or nil,
        _velocity=M.v(v.x,v.y,v.z)}
    if f.density then result.modelEquivalentAirspeedMps=result.modelAirspeedMps*math.sqrt(f.density/1.225) end
    if environment and M.finite(environment.speedOfSoundMps) and environment.speedOfSoundMps>0 then result.mach=result.modelAirspeedMps/environment.speedOfSoundMps end
    if result.trackRad and result.headingRad and headingValid then result.driftRad=wrap(result.trackRad-result.headingRad) end
    if previous and dt and dt>0 and dt<=.25 then
        if headingValid and previous.headingValid and previous.headingRad then result.turnRateRadS=wrap(result.headingRad-previous.headingRad)/dt end
        local force=M.add(M.scale(M.sub(v,previous._velocity),1/dt),M.v(0,gravity,0))
        result.normalG=M.dot(force,up)/gravity
        result.lateralG=M.dot(force,M.rotate(q,M.v(1,0,0)))/gravity
        result.longitudinalG=M.dot(force,forward)/gravity
    end
    return result
end
return A
