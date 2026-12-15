require "VSC/Math"
local M=VSC.Math
VSC.WeaponGeometry={}
function VSC.WeaponGeometry.shot(body,weapon)
    local direction=M.unit(M.rotate(body.orientation,weapon.direction))
    local arm=M.rotate(body.orientation,weapon.position)
    local worldRates=M.rotate(body.orientation,body.rates)
    return {position=M.add(body.position,arm),direction=direction,
        velocity=M.add(body.velocity,M.add(M.cross(worldRates,arm),M.scale(direction,weapon.muzzleVelocity)))}
end
-- Shared muzzle geometry for live cannon rounds and the impact predictor.
