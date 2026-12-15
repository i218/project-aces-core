require "VSC/Math"
VSC.IsometricOcclusion={HEIGHT_SCALE=2.44949,displayHeight=3.5}
local O=VSC.IsometricOcclusion
local M=VSC.Math
O.direction={x=1,y=O.HEIGHT_SCALE/3,z=1}
local function axis(p,d,lo,hi,near,far)
    if math.abs(d)<1e-12 then if p<lo or p>hi then return nil end;return near,far end
    local a,b=(lo-p)/d,(hi-p)/d
    if a>b then a,b=b,a end
    near,far=math.max(near,a),math.min(far,b)
    if far<=near then return nil end
    return near,far
end
function O.ray(point,direction,box,maximum)
    assert(M.validVector(point) and M.validVector(direction),"invalid isometric ray")
    local near,far=0.002,maximum or math.huge
    near,far=axis(point.x,direction.x,box.xmin,box.xmax,near,far);if not near then return nil end
    near,far=axis(point.y,direction.y,box.ymin,box.ymax,near,far);if not near then return nil end
    near,far=axis(point.z,direction.z,box.zmin,box.zmax,near,far);if not near then return nil end
    return near,far
end
function O.inside(p,b)
    return p.x>b.xmin and p.x<b.xmax and p.y>b.ymin and p.y<b.ymax and p.z>b.zmin and p.z<b.zmax
end
local function key(x,y,z)return x..":"..y..":"..z end
function O.index(snapshot)
    local grid={}
    for _,box in ipairs(snapshot.boxes or {}) do
        for x=math.floor(box.xmin),math.floor(box.xmax) do
            for y=math.floor(box.ymin/O.HEIGHT_SCALE),math.floor(box.ymax/O.HEIGHT_SCALE) do
                for z=math.floor(box.zmin),math.floor(box.zmax) do
                    local k=key(x,y,z);local list=grid[k] or {};grid[k]=list;list[#list+1]=box
                end
            end
        end
    end
    snapshot.grid=grid
    return snapshot
end
local function indexed(point,snapshot)
    local x,y,z=math.floor(point.x),math.floor(point.y/O.HEIGHT_SCALE),math.floor(point.z)
    local initial=snapshot.grid[key(x,y,z)] or {}
    for _,box in ipairs(initial) do if O.inside(point,box) then return "intersection" end end
    local d=O.direction
    local tx,tz=(x+1-point.x)/d.x,(z+1-point.z)/d.z
    local ty=((y+1)*O.HEIGHT_SCALE-point.y)/d.y
    local limit=snapshot.distance or 16
    for _=1,128 do
        for _,box in ipairs(snapshot.grid[key(x,y,z)] or {}) do
            if O.ray(point,d,box,limit) then return "occluded" end
        end
        local t=math.min(tx,ty,tz)
        if t>limit then return snapshot.complete==true and "visible" or "unknown" end
        if tx<=t+1e-9 then x=x+1;tx=tx+1/d.x end
        if ty<=t+1e-9 then y=y+1;ty=ty+O.HEIGHT_SCALE/d.y end
        if tz<=t+1e-9 then z=z+1;tz=tz+1/d.z end
    end
    return "unknown"
end
function O.classify(point,snapshot)
    assert(M.validVector(point),"invalid real aircraft point")
    if snapshot.grid then return indexed(point,snapshot) end
    local hidden=false
    for _,box in ipairs(snapshot.boxes or {}) do
        if O.inside(point,box) then return "intersection" end
        if O.ray(point,O.direction,box,snapshot.distance) then hidden=true end
    end
    if hidden then return "occluded" end
    -- A missing tile, exhausted budget or stale snapshot never proves visibility.
    if snapshot.complete~=true then return "unknown" end
    return "visible"
end
function O.project(point)
    return (point.x-point.z)*64,(point.x+point.z)*32-point.y/O.HEIGHT_SCALE*192
end
function O.presentationHeight(height)
    assert(M.finite(height),"invalid aircraft presentation height")
    return math.min(height,O.displayHeight)
end
return O
