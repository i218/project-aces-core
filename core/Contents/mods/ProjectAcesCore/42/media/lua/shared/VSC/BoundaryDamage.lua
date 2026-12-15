require "VSC/Math"
VSC.BoundaryDamage={}
local B,M=VSC.BoundaryDamage,VSC.Math
local function pose(body)
    local q=body.orientation
    return {position=M.v(body.position.x,body.position.y,body.position.z),orientation=M.q(q.w,q.x,q.y,q.z)}
end
local function near(a,b,limit)
    local x,y=a.orientation,b.orientation
    return M.length(M.sub(a.position,b.position))<=limit and math.abs(x.w*y.w+x.x*y.x+x.y*y.y+x.z*y.z)>=.99999
end
local function snapshot(v)
    local out={}
    for i=0,v:getPartCount()-1 do
        local p=v:getPartByIndex(i)
        out[#out+1]={part=p,item=p:getInventoryItem(),condition=p:getCondition()}
    end
    return out
end
local function repair(v,parts)
    local count=0
    for _,s in ipairs(parts) do
        -- Never recreate a removed/replaced item, undo a repair, or touch fuel/state.
        if v:getPartById(s.part:getId())==s.part and s.part:getInventoryItem()==s.item
            and s.part:getCondition()<s.condition then
            s.part:setCondition(s.condition);count=count+1
        end
    end
    return count
end
-- Conservative SP fallback. MP part condition belongs to the server: never
-- send client-supplied repair values or overwrite replicated authority here.
function B.step(state,v,driver,body,active,now,clear,missing)
    local s=state or {};local count=0
    if isClient() or isServer() or not clear or not body or body.grounded~=false
        or not M.validVector(body.position) or not M.validVector(body.velocity) or not M.finite(now) then return {},0 end
    if s.vehicle~=v or s.driver~=driver then s={vehicle=v,driver=driver} end
    if not active then
        if not s.waiting then
            local last=s.last;s.last=nil;s.waiting=true
            if missing and last and now>=last.at and now-last.at<=250 and last.speed>10
                and M.length(body.velocity)<=5 and near(last.pose,body,last.speed*(now-last.at)/1000+.25) then
                s.held={pose=pose(body),parts=last.parts,at=now}
                count=repair(v,last.parts)
            end
        elseif s.held then
            if not near(s.held.pose,body,.05) then s.held=nil
            else s.held.parts=snapshot(v);s.held.at=now end
        end
        return s,count
    end
    if s.waiting then
        local held=s.held;s.held=nil;s.waiting=false
        -- One resume sample, no immunity timer and no healing during a long hold.
        if held and now>=held.at and now-held.at<=250 and near(held.pose,body,.05) then count=repair(v,held.parts) end
    end
    s.last={pose=pose(body),parts=snapshot(v),at=now,speed=M.length(body.velocity)}
    return s,count
end
function B.missing(v,body)
    local cell=getCell and getCell();if not cell then return false end
    local world=getWorld and getWorld();local meta=world and world:getMetaGrid()
    if not meta then return false end
    local x,z=math.floor(body.position.x/8),math.floor(body.position.z/8)
    for dz=-1,1 do for dx=-1,1 do
        if meta:isValidChunk(x+dx,z+dz) and not cell:getChunkForGridSquare((x+dx)*8,(z+dz)*8,0) then return true end
    end end
    return false
end
return B
