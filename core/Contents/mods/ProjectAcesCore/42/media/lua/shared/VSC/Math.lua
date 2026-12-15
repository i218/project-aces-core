VSC = VSC or {}
local M = {}
VSC.Math = M
function M.finite(x) return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge end
function M.number(x)
    if type(x) ~= "number" then x = tonumber(tostring(x)) end
    if M.finite(x) then return x end
end
function M.clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end
function M.v(x,y,z) return {x=x or 0,y=y or 0,z=z or 0} end
function M.add(a,b) return M.v(a.x+b.x,a.y+b.y,a.z+b.z) end
function M.sub(a,b) return M.v(a.x-b.x,a.y-b.y,a.z-b.z) end
function M.scale(a,s) return M.v(a.x*s,a.y*s,a.z*s) end
function M.dot(a,b) return a.x*b.x+a.y*b.y+a.z*b.z end
function M.cross(a,b) return M.v(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x) end
function M.length(a) return math.sqrt(M.dot(a,a)) end
-- Ground speed excludes suspension bounce; airborne speed retains all three axes.
function M.speed(body)
    local v=body.velocity
    return body.grounded and math.sqrt(v.x*v.x+v.z*v.z) or M.length(v)
end
function M.unit(a)
    local n=M.length(a)
    if n<1e-9 then return M.v() end
    return M.scale(a,1/n)
end
function M.validVector(a) return type(a)=="table" and M.finite(a.x) and M.finite(a.y) and M.finite(a.z) end
function M.limit(a,maxLength)
    local n=M.length(a)
    if n>maxLength then return M.scale(a,maxLength/n) end
    return a
end
function M.q(w,x,y,z) return {w=w or 1,x=x or 0,y=y or 0,z=z or 0} end
function M.normalize(q)
    local n=math.sqrt(q.w*q.w+q.x*q.x+q.y*q.y+q.z*q.z)
    assert(n>1e-12,"degenerate orientation")
    return M.q(q.w/n,q.x/n,q.y/n,q.z/n)
end
function M.conjugate(q) return M.q(q.w,-q.x,-q.y,-q.z) end
function M.multiply(a,b)
    return M.q(a.w*b.w-a.x*b.x-a.y*b.y-a.z*b.z,
        a.w*b.x+a.x*b.w+a.y*b.z-a.z*b.y,
        a.w*b.y-a.x*b.z+a.y*b.w+a.z*b.x,
        a.w*b.z+a.x*b.y-a.y*b.x+a.z*b.w)
end
function M.rotate(q,v)
    local t=M.scale(M.cross(M.v(q.x,q.y,q.z),v),2)
    return M.add(v,M.add(M.scale(t,q.w),M.cross(M.v(q.x,q.y,q.z),t)))
end
function M.axisAngle(axis,angle)
    local a=M.unit(axis);local s=math.sin(angle/2)
    return M.q(math.cos(angle/2),a.x*s,a.y*s,a.z*s)
end
function M.rotationVector(q)
    q=M.normalize(q)
    if q.w<0 then q=M.q(-q.w,-q.x,-q.y,-q.z) end
    local s=math.sqrt(q.x*q.x+q.y*q.y+q.z*q.z)
    if s<1e-9 then return M.v() end
    return M.scale(M.v(q.x,q.y,q.z),2*math.acos(M.clamp(q.w,-1,1))/s)
end
function M.fromBasis(r,u,f)
    -- Columns: local +X right, +Y up, +Z forward; world uses Bullet axes.
    local a,b,c,d,e,g,h,i,j=r.x,u.x,f.x,r.y,u.y,f.y,r.z,u.z,f.z
    local t=a+e+j;local w,x,y,z
    if t>0 then
        local s=math.sqrt(t+1)*2;w=s/4;x=(i-g)/s;y=(c-h)/s;z=(d-b)/s
    elseif a>e and a>j then
        local s=math.sqrt(1+a-e-j)*2;w=(i-g)/s;x=s/4;y=(b+d)/s;z=(c+h)/s
    elseif e>j then
        local s=math.sqrt(1+e-a-j)*2;w=(c-h)/s;x=(b+d)/s;y=s/4;z=(g+i)/s
    else
        local s=math.sqrt(1+j-a-e)*2;w=(d-b)/s;x=(c+h)/s;y=(g+i)/s;z=s/4
    end
    return M.normalize(M.q(w,x,y,z))
end
function M.localRates(previous,current,dt)
    if not previous or dt<=0 then return M.v() end
    local world=M.scale(M.rotationVector(M.multiply(current,M.conjugate(previous))),1/dt)
    return M.rotate(M.conjugate(current),world)
end
function M.integrate(q,localRates,dt)
    local speed=M.length(localRates)
    if speed<1e-9 then return q end
    return M.normalize(M.multiply(q,M.axisAngle(localRates,speed*dt)))
end
return M
