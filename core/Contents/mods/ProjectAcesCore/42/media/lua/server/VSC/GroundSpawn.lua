if isClient() then return end
require 'VSC/Registry'
require 'VSC/Math'
require 'VSC/Surface'
VSC.GroundSpawn={}
local G,M=VSC.GroundSpawn,VSC.Math
-- Rotate the actual three tyre bottoms onto a plane, rather than placing the
-- chassis origin on the floor and waiting for a running engine to wake Bullet.
function G.fit(probes)
    if not probes or #probes~=3 then return end
    for _,p in ipairs(probes)do if not M.validVector(p) then return end end
    local a,b,c=probes[1],probes[2],probes[3]
    local n=M.unit(M.cross(M.sub(b,a),M.sub(c,a)))
    if n.y<0 then n=M.scale(n,-1)end
    if n.y<.8 then return end
    local axis=M.cross(n,M.v(0,1,0));local q=M.q()
    if M.length(axis)>.000001 then q=M.axisAngle(axis,math.acos(M.clamp(n.y,-1,1)))end
    return -M.dot(n,a),M.rotate(q,M.v(0,0,1)),M.rotate(q,M.v(0,1,0))
end
function G.place(v)
    local d=VSC.Registry.get(v);local e=d and v:getPartById('Engine')
    local data=e and e:getModData()
    if not data or data.VSCFreshGroundPlacement~=true then return false end
    -- Consume exactly once. A rejected initial placement is never retried on a
    -- later save load, death, seat change or aircraft already moving in flight.
    data.VSCFreshGroundPlacement=nil;v:transmitPartModData(e)
    if not d.ground or v:getDriver() or math.abs(v:getCurrentSpeedKmHour())>.1 then return false end
    if v.getMaxPassengers then
        for seat=0,v:getMaxPassengers()-1 do if v:getCharacter(seat) then return false end end
    end
    if v:getModData().VSCFlightState then return false end
    if VSC.RetractableGear and not VSC.RetractableGear.locked(v,d) then return false end
    for _,id in ipairs(d.ground.requiredParts or {})do
        local p=v:getPartById(id)
        if not p or not p:getInventoryItem() or p.getCondition and p:getCondition()<=0 then return false end
    end
    local h,f,u=G.fit(d.ground.probes);if not h then return false end
    local floor=math.floor(v:getZ());local cell=getCell();local sq=cell and cell:getGridSquare(math.floor(v:getX()),math.floor(v:getY()),floor)
    if not VSC.Surface.supports(sq) then return false end
    local raw=v:getForwardVector(Vector3f.new());local forward=M.unit(M.v(raw:x(),0,raw:z()))
    local right=M.cross(M.v(0,1,0),forward)
    local function world(p)return M.add(M.scale(right,p.x),M.add(M.v(0,p.y,0),M.scale(forward,p.z)))end
    f,u=world(f),world(u);right=M.unit(M.cross(u,f))
    for _,p in ipairs(d.ground.probes)do
        local offset=M.add(M.scale(right,p.x),M.add(M.scale(u,p.y),M.scale(f,p.z)))
        local support=cell:getGridSquare(math.floor(v:getX()+offset.x),math.floor(v:getY()+offset.z),floor)
        if not VSC.Surface.supports(support) then return false end
    end
    local y=math.asin(M.clamp(f.x,-1,1));local x,z
    if math.abs(math.cos(y))>.000001 then x=math.atan2(-f.y,f.z);z=math.atan2(-u.x,right.x)
    else x=math.atan2(u.z,u.y);z=0 end
    v:setAngles(math.deg(x),math.deg(y),math.deg(z))
    local pose=v:getWorldTransform(Transform.new());local origin=pose:getOrigin()
    local height=floor*d.physics.heightScale+h
    origin:set(origin:x(),height,origin:z());v:setWorldTransform(pose)
    v:setZ(height/d.physics.heightScale)
    return true
end
Events.OnSpawnVehicleEnd.Add(G.place)
