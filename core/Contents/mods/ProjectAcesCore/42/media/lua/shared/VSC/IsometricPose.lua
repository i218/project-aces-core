require "VSC/IsometricAssembly"
VSC.IsometricPose={}
local P,M,A=VSC.IsometricPose,VSC.Math,VSC.IsometricAssembly
local function xyz(r)
    return M.multiply(M.axisAngle(M.v(1,0,0),math.rad(r.x)),M.multiply(
        M.axisAngle(M.v(0,1,0),math.rad(r.y)),M.axisAngle(M.v(0,0,1),math.rad(r.z))))
end
local function degrees(q)
    local r,u,f=M.rotate(q,M.v(1,0,0)),M.rotate(q,M.v(0,1,0)),M.rotate(q,M.v(0,0,1))
    local y=math.asin(M.clamp(f.x,-1,1))
    local x,z
    if math.abs(math.cos(y))>1e-6 then x=math.atan2(-f.y,f.z);z=math.atan2(-u.x,r.x)
    else x=math.atan2(u.z,u.y);z=0 end
    return M.v(math.deg(x),math.deg(y),math.deg(z))
end
function P.read(vehicle,scale,temp)
    local function v(a)return M.v(M.number(a:x()),M.number(a:y()),M.number(a:z()))end
    local forward=M.unit(v(vehicle:getForwardVector(temp)))
    local up=M.unit(v(vehicle:getUpVector(temp)))
    local right=M.unit(M.cross(up,forward));up=M.unit(M.cross(forward,right))
    assert(M.length(right)>.9 and M.length(up)>.9,"invalid aircraft render basis")
    local point=v(vehicle:getWorldPos(0,0,0,temp))
    return {position=M.v(point.x,point.z*scale,point.y),orientation=M.fromBasis(right,up,forward)}
end
-- Mirrors the non-wheel B42 updateTransform path. Native wheel steering and
-- attachment parents need their own reviewed provider; do not guess them.
function P.component(component,assembly,body)
    A.refresh(component)
    local root=A.refresh(assembly.components[1])
    local q,offset,size
    if component.id=="body" then
        local rotation=M.v(root.rotation.x,-root.rotation.y,-root.rotation.z)
        q=M.multiply(body.orientation,xyz(rotation))
        offset=M.rotate(body.orientation,root.offset)
        size=assembly.scale
    else
        q=M.multiply(body.orientation,xyz(component.rotation))
        offset=M.rotate(body.orientation,M.add(root.offset,M.scale(component.offset,assembly.scale)))
        size=assembly.scale*component.scale
    end
    if not component.invertX then size=math.abs(size) end
    local scale=M.v(component.invertX and size or -size,size,size)
    return offset,degrees(q),scale,q
end
function P.point(point,component,assembly,body)
    local offset,_,scale,q=P.component(component,assembly,body)
    local s=component.modelScale
    local localPoint=M.v(point.x*scale.x*s,point.y*scale.y*s,point.z*scale.z*s)
    return M.add(body.position,M.add(offset,M.rotate(q,localPoint)))
end
return P
