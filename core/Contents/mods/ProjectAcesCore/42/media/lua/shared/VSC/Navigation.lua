require "VSC/Math"
VSC.Navigation = {}
local N, M = VSC.Navigation, VSC.Math

function N.calculate(reading, reference)
    if not reading or (reading.lightingMode ~= 1 and reading.lightingMode ~= 2) or not reading.position then
        return {ready = false}
    end
    local position = reading.position
    reference = reference or M.v(position.x, position.y, position.z)
    local east, north = reference.x - position.x, position.z - reference.z
    local distance = math.sqrt(east * east + north * north)
    return {
        ready = true,
        reference = reference,
        east = position.x,
        north = position.z,
        heading = reading.headingValid and reading.headingRad or nil,
        track = reading.trackRad,
        speed = reading.groundSpeedMps,
        altitude = reading.altitudeM,
        referenceDistance = distance,
        referenceBearing = distance > 1 and (math.atan2(east, north) + 2 * math.pi) % (2 * math.pi) or nil,
    }
end
return N
