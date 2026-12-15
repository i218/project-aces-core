require "VSC/Math"
VSC.ContactPolicy={}
local C,M=VSC.ContactPolicy,VSC.Math
-- Pure decision layer: physics and native body state are never written here.
function C.swept(sample,c)
    local lead=c.lookAheadSeconds
    local dx=M.clamp(sample.velocity.x*lead,-c.maxLookAhead,c.maxLookAhead)
    local dy=M.clamp(sample.velocity.y*lead,-c.maxLookAhead,c.maxLookAhead)
    local dz=M.clamp(sample.velocity.z*lead,-c.maxLookAhead,c.maxLookAhead)
    local b=sample.bounds
    return {xmin=b.xmin+math.min(0,dx),xmax=b.xmax+math.max(0,dx),
        ymin=b.ymin+math.min(0,dy),ymax=b.ymax+math.max(0,dy),
        zmin=b.zmin+math.min(0,dz),zmax=b.zmax+math.max(0,dz)}
end
function C.overlap(a,b,margin)
    return a.xmax+margin>=b.xmin and a.xmin-margin<=b.xmax
        and a.ymax+margin>=b.ymin and a.ymin-margin<=b.ymax
        and a.zmax+margin>=b.zmin and a.zmin-margin<=b.zmax
end
function C.decide(sample,c,previous,inspect)
    local margin=previous and c.exitMargin or c.enterMargin
    local bounds=C.swept(sample,c)
    if bounds.ymin>sample.worldTop+c.protrusion+margin then return true,"ABOVE WORLD" end
    local result=inspect(bounds,margin)
    if result.unloaded then return true,"UNLOADED: IGNORE GROUND CONTACTS" end
    if result.budget then return false,"SCAN BUDGET: NATIVE CONTACTS" end
    if result.blocked then return false,"OBSTACLE: NATIVE CONTACTS" end
    return true,"CLEAR"
end
-- Exact world AABB of the configured rotated boxes; the physical collision shapes remain native.
function C.bounds(position,q,boxes,gear,present)
    local b={xmin=math.huge,ymin=math.huge,zmin=math.huge,xmax=-math.huge,ymax=-math.huge,zmax=-math.huge}
    local function add(p,e)
        for _,axis in ipairs({"x","y","z"}) do
            b[axis.."min"]=math.min(b[axis.."min"],p[axis]-e[axis])
            b[axis.."max"]=math.max(b[axis.."max"],p[axis]+e[axis])
        end
    end
    for _,box in ipairs(boxes) do
        local rotation=M.multiply(q,box.rotation or M.q())
        local x,y,z=M.rotate(rotation,M.v(1,0,0)),M.rotate(rotation,M.v(0,1,0)),M.rotate(rotation,M.v(0,0,1))
        local h=box.half
        local e=M.v(math.abs(x.x)*h.x+math.abs(y.x)*h.y+math.abs(z.x)*h.z,
            math.abs(x.y)*h.x+math.abs(y.y)*h.y+math.abs(z.y)*h.z,
            math.abs(x.z)*h.x+math.abs(y.z)*h.y+math.abs(z.z)*h.z)
        add(M.add(position,M.rotate(q,box.center)),e)
    end
    for _,wheel in ipairs(gear or {}) do
        if not present or present(wheel.id) then add(M.add(position,M.rotate(q,wheel.point)),M.v(.15,.15,.15)) end
    end
    return b
end
return C
