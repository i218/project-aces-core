require "VSC/Math"
VSC.RetractableGear={}
local G,M=VSC.RetractableGear,VSC.Math
function G.data(v,d)
    local part=d.retraction and v.getPartById and v:getPartById(d.retraction.statePart)
    return part and part.getModData and part:getModData().VSCRetractableGear,part
end
function G.position(v,d)
    if not d.retraction then return 1 end
    local s=G.data(v,d)
    return type(s)=="table" and M.finite(s.position) and M.clamp(s.position,0,1) or 1
end
function G.down(v,d)
    if not d.retraction then return true end
    local s=G.data(v,d)
    return not s or s.down~=false
end
function G.locked(v,d) return not d.retraction or (G.down(v,d) and G.position(v,d)>=.999) end
function G.advance(position,down,dt,seconds)
    return M.clamp(position+(down and 1 or -1)*math.max(0,math.min(dt,.1))/seconds,0,1)
end
function G.status(v,d)
    local p=G.position(v,d)
    return p>=.999 and "DOWN" or p<=.001 and "UP" or "TRANSIT"
end
-- Loaded-floor clearance under the deployed probes, independent of current gear state.
function G.canRetract(v,d)
    if not d.retraction then return false end
    local cell=getCell();if not cell then return false end
    local temp=Vector3f.new();local origin=v:getWorldPos(0,0,0,temp)
    local x,y,z=M.number(origin:x()),M.number(origin:y()),M.number(origin:z())
    local up=v:getUpVector(temp);local ux,uy,uz=M.number(up:x()),M.number(up:y()),M.number(up:z())
    local forward=v:getForwardVector(temp);local fx,fy,fz=M.number(forward:x()),M.number(forward:y()),M.number(forward:z())
    local right=M.unit(M.cross(M.v(ux,uy,uz),M.v(fx,fy,fz)))
    local floor=math.floor(z);local known=false
    for level=floor,math.max(-32,floor-3),-1 do
        local square=cell:getGridSquare(math.floor(x),math.floor(y),level)
        if square and square:TreatAsSolidFloor() then
            known=true
            local lowest=z*d.physics.heightScale
            for _,p in ipairs(d.ground.probes) do lowest=math.min(lowest,z*d.physics.heightScale+right.y*p.x+uy*p.y+fy*p.z) end
            if lowest-level*d.physics.heightScale<d.retraction.minimumClearance then return false end
            break
        end
    end
    return known or z*d.physics.heightScale>10
end
function G.request(v,d,down)
    local old,part=G.data(v,d)
    if not part or type(down)~="boolean" then return false end
    if not down and not G.canRetract(v,d) then return false end
    if G.down(v,d)==down then return true end
    local s={position=G.position(v,d),down=down}
    part:getModData().VSCRetractableGear=s;v:transmitPartModData(part)
    return true
end
return G
