require "VSC/Math"
-- Swept, radius-inflated planar boxes. Only movement into an edge is clipped;
-- an actor already inside can leave without forced relocation.
VSC.WalkingCollision={}
local C=VSC.WalkingCollision
local function hit(sx,sz,dx,dz,b,r)
    local xmin,xmax,zmin,zmax=b.xmin-r,b.xmax+r,b.zmin-r,b.zmax+r
    if sx>xmin and sx<xmax and sz>zmin and sz<zmax then return end
    local enter,leave,nx,nz=-math.huge,math.huge,0,0
    for _,a in ipairs({{sx,dx,xmin,xmax,1,0},{sz,dz,zmin,zmax,0,1}}) do
        if math.abs(a[2])<1e-10 then
            if a[1]<a[3] or a[1]>a[4] then return end
        else
            local near,far=(a[3]-a[1])/a[2],(a[4]-a[1])/a[2]
            local sign=-1
            if near>far then near,far=far,near;sign=1 end
            if near>enter then enter=near;nx=sign*a[5];nz=sign*a[6] end
            leave=math.min(leave,far)
        end
    end
    if enter>leave or enter<0 or enter>1 or dx*nx+dz*nz>=0 then return end
    return enter,nx,nz
end
function C.clip(sx,sz,ex,ez,boxes,radius,slide)
    local x,z,dx,dz=sx,sz,ex-sx,ez-sz
    local changed=false
    for step=1,4 do
        local time,nx,nz=2,0,0
        for _,b in ipairs(boxes) do
            local t,a,c=hit(x,z,dx,dz,b,radius)
            if t and t<time then time,nx,nz=t,a,c end
        end
        if time>1 then return x+dx,z+dz,changed end
        if slide==false then
            local t=math.max(0,time-0.0001/math.max(0.0001,math.sqrt(dx*dx+dz*dz)))
            return x+dx*t,z+dz*t,true
        end
        changed=true;x=x+dx*time+nx*0.0001;z=z+dz*time+nz*0.0001
        dx=dx*(1-time);dz=dz*(1-time)
        local inward=math.min(0,dx*nx+dz*nz)
        dx=dx-inward*nx;dz=dz-inward*nz
    end
    return x,z,changed
end
return C
