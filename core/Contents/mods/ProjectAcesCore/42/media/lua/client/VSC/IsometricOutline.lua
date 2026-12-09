require "VSC/IsometricPose"
require "VSC/IsometricOcclusion"
VSC.IsometricOutline={}
local C,M,O,P=VSC.IsometricOutline,VSC.Math,VSC.IsometricOcclusion,VSC.IsometricPose
-- Source-mesh silhouette edges, not a hand-drawn replacement of the aircraft.
-- The bounded ray walk tests REAL positions; the UI projects its lowered image.
function C.draw(assembly,body,terrain,contours,project,emit)
    if not terrain.complete or #terrain.boxes==0 then return 0 end
    local count=0
    for _,component in ipairs(assembly.components) do
        local edges=component.contour and contours[component.contour]
        if edges then
            local offset,_,scale,q=P.component(component,assembly,body)
            local localRay=M.rotate(M.conjugate(q),O.direction)
            localRay=M.v(localRay.x/scale.x,localRay.y/scale.y,localRay.z/scale.z)
            local function point(at)
                local s=component.modelScale
                local p=M.v(edges[at]*scale.x*s,edges[at+1]*scale.y*s,edges[at+2]*scale.z*s)
                return M.add(body.position,M.add(offset,M.rotate(q,p)))
            end
            for at=1,#edges,12 do
                local a=edges[at+6]*localRay.x+edges[at+7]*localRay.y+edges[at+8]*localRay.z
                local b=edges[at+9]*localRay.x+edges[at+10]*localRay.y+edges[at+11]*localRay.z
                if a*b<=0 then
                    local p0,p1=point(at),point(at+3)
                    local x0,y0=project(p0);local x1,y1=project(p1)
                    local steps=math.min(16,math.max(1,math.ceil(math.sqrt((x1-x0)^2+(y1-y0)^2)/6)))
                    for i=0,steps-1 do
                        local t=(i+.5)/steps
                        local state=O.classify(M.add(p0,M.scale(M.sub(p1,p0),t)),terrain)
                        if state=="occluded" or state=="intersection" then
                            emit(x0+(x1-x0)*i/steps,y0+(y1-y0)*i/steps,
                                x0+(x1-x0)*(i+1)/steps,y0+(y1-y0)*(i+1)/steps,state)
                            count=count+1
                            if count>=2048 then return count end
                        end
                    end
                end
            end
        end
    end
    return count
end
-- Picking uses the same posed parts and contour data as the visible outline.
function C.containsScreen(edges,component,assembly,body,x,y,project)
    local offset,_,scale,q=P.component(component,assembly,body)
    local localRay=M.rotate(M.conjugate(q),O.direction)
    localRay=M.v(localRay.x/scale.x,localRay.y/scale.y,localRay.z/scale.z)
    local s=component.modelScale
    local origin=M.add(body.position,offset)
    -- Isometric projection is affine. Project the model basis once so picking
    -- a detailed mesh does not perform game projection calls for every edge.
    local ox,oy=project(origin)
    local function axis(x,y,z)
        local px,py=project(M.add(origin,M.rotate(q,M.v(x,y,z))))
        return px-ox,py-oy
    end
    local xx,xy=axis(scale.x*s,0,0)
    local yx,yy=axis(0,scale.y*s,0)
    local zx,zy=axis(0,0,scale.z*s)
    local function point(at)
        local a,b,c=edges[at],edges[at+1],edges[at+2]
        return ox+a*xx+b*yx+c*zx,oy+a*xy+b*yy+c*zy
    end
    local crossings=0
    for at=1,#edges,12 do
        local a=edges[at+6]*localRay.x+edges[at+7]*localRay.y+edges[at+8]*localRay.z
        local b=edges[at+9]*localRay.x+edges[at+10]*localRay.y+edges[at+11]*localRay.z
        if a*b<=0 then
            local x0,y0=point(at)
            local x1,y1=point(at+3)
            local dx,dy=x1-x0,y1-y0
            local length=dx*dx+dy*dy
            if length>0 then
                local t=M.clamp(((x-x0)*dx+(y-y0)*dy)/length,0,1)
                if (x-x0-t*dx)^2+(y-y0-t*dy)^2<=4 then return true end
            end
            if (y0>y)~=(y1>y) and x<x0+(y-y0)*dx/dy then crossings=crossings+1 end
        end
    end
    return crossings%2==1
end

local bounds=setmetatable({}, {__mode="k"})
function C.containsDepth(edges,component,assembly,body,point)
    local volume=bounds[edges]
    if not volume then
        local low=M.v(math.huge,math.huge,math.huge)
        local high=M.v(-math.huge,-math.huge,-math.huge)
        for i=1,#edges,12 do
            for at=i,i+3,3 do
                low.x=math.min(low.x,edges[at]);high.x=math.max(high.x,edges[at])
                low.y=math.min(low.y,edges[at+1]);high.y=math.max(high.y,edges[at+1])
                low.z=math.min(low.z,edges[at+2]);high.z=math.max(high.z,edges[at+2])
            end
        end
        volume={low=low,high=high};bounds[edges]=volume
    end
    local offset,_,scale,q=P.component(component,assembly,body)
    local d=M.rotate(M.conjugate(q),M.sub(point,M.add(body.position,offset)))
    local s=component.modelScale
    local low,high=volume.low,volume.high
    local function within(value,axis,minimum,maximum)
        local unit=value/(axis*s)
        local tolerance=.06/math.abs(axis*s)
        return unit>=minimum-tolerance and unit<=maximum+tolerance
    end
    return within(d.x,scale.x,low.x,high.x) and within(d.y,scale.y,low.y,high.y)
        and within(d.z,scale.z,low.z,high.z)
end

return C
