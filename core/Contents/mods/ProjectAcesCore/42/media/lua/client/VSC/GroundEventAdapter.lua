require "VSC/CoreEvents"
require "VSC/ContactAdapter"
require "VSC/ContactPolicy"
VSC.GroundEventAdapter={boxes=setmetatable({},{__mode="k"})}
local A,M=VSC.GroundEventAdapter,VSC.Math
local function vector(v) return M.v(v:x(),v:y(),v:z()) end
function A.clear(player,vehicle,d)
    local square=player:getCurrentSquare();if not square then return false end
    local temp=Vector3f.new();local p=vector(vehicle:getWorldPos(0,0,0,temp))
    local top=(square:getZ()+1)*d.physics.heightScale+.5
    if p.z*d.physics.heightScale<=top then return false end
    local script=vehicle:getScript();local boxes=A.boxes[script]
    if not boxes then boxes=VSC.ContactAdapter.geometry(script);A.boxes[script]=boxes end
    local up=vector(vehicle:getUpVector(temp));local forward=vector(vehicle:getForwardVector(temp))
    local right=M.unit(M.cross(up,forward));local q=M.fromBasis(right,up,forward)
    local gear=not VSC.RetractableGear or VSC.RetractableGear.locked(vehicle,d)
    local bounds=VSC.ContactPolicy.bounds(M.v(p.x,p.z*d.physics.heightScale,p.y),q,boxes,
        gear and d.gear and d.gear.wheels or nil)
    return bounds.ymin>top
end
function A.update(player)
    if not player or not player:isLocalPlayer() then return end
    local v=player:getVehicle();local d=v and VSC.Registry.get(v)
    if not d or not player.setTimeSinceLastStab then return end
    -- Vanilla checks this cooldown before playing ZombieSurprisedPlayer. It
    -- does not account for the seated aircraft's actual vertical separation.
    if A.clear(player,v,d) then player:setTimeSinceLastStab(0) end
end
VSC.CoreEvents.add("OnPlayerUpdate","VSC/GroundEvents",function(player)
    local ok,err=pcall(A.update,player)
    if not ok and A.error~=tostring(err) then A.error=tostring(err);print("[VSC] ground events: "..A.error) end
end)
