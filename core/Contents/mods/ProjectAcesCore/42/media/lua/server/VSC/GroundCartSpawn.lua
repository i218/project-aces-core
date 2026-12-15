if isClient() then return end
require "VSC/WorldSpawns"
require "VSC/GroundCart"
-- The same map guard and semantic-zone search protect the support equipment.
VSC.WorldSpawns.register{
 id='F16/AmmoCart/v1',script=VSC.GroundCart.script,
 x=941,y=6137,z=0,direction='N',halfWidth=2,halfLength=3,
 mapGuard={directory='Muldraugh, KY'},
 fallback={multiple=true,onlyWithoutBaseWorld=true,zoneNames={'Army','ArmyDesert','Military','MilitaryBase','AirForce','AirBase'}},
}
