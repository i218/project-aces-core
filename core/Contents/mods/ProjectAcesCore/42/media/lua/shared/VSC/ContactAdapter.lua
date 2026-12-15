require "VSC/CoreEvents"
require "VSC/Registry"
require "VSC/AircraftVersioning"
require "VSC/ContactPolicy"
require "VSC/PrivateContactScript"
VSC.ContactAdapter={records={},failed=setmetatable({}, {__mode="k"}),nextScan=0}
local A,C,S,M=VSC.ContactAdapter,VSC.ContactPolicy,VSC.PrivateContactScript,VSC.Math
local function vector(v) return M.v(M.number(v:x()),M.number(v:y()),M.number(v:z())) end
function A.geometry(script)
    local boxes={}
    for i=0,script:getPhysicsShapeCount()-1 do
        local shape=script:getPhysicsShape(i)
        if shape:getTypeString()~="box" then error("contact bounds require pack-reviewed box geometry") end
        local r=vector(shape:getRotate())
        local rotation=M.multiply(M.axisAngle(M.v(1,0,0),math.rad(r.x)),M.multiply(M.axisAngle(M.v(0,1,0),math.rad(r.y)),M.axisAngle(M.v(0,0,1),math.rad(r.z))))
        boxes[#boxes+1]={center=vector(shape:getOffset()),half=M.scale(vector(shape:getExtents()),.5),rotation=rotation}
    end
    if #boxes==0 then error("no contact hull boxes") end
    return boxes
end
function A.objectHeight(object,scale,c)
    if instanceof(object,"IsoTree") then return math.max(2,M.number(object:getSize()) or 6)*scale end
    if object:isBush() then return c.minorHeight end
    local sprite=object:getSprite();if not sprite then return nil end
    local name=sprite:getName() or ""
    if name:find("^d_generic_1_") or name:find("^d_plants_1_") then return c.minorHeight end
    if name:find("^lighting_outdoor_") or name:find("^ct_more_damaged_objects_") then return c.protrusion end
    local props=object:getProperties()
    if props then
        for _,flag in ipairs({IsoFlagType.solid,IsoFlagType.solidtrans,IsoFlagType.collideN,IsoFlagType.collideW}) do
            if props:has(flag) then return scale end
        end
        if props:has("HitByCar") or props:has("CarSlowFactor") then return scale end
    end
    return nil
end
function A.inspect(cell,bounds,margin,c,scale)
    local lo=math.max(bounds.ymin>=0 and 0 or -32,math.floor((bounds.ymin-c.protrusion-margin)/scale))
    local hi=math.min(c.worldLevels-1,math.floor((bounds.ymax+margin)/scale))
    local xmin,xmax=math.floor(bounds.xmin-margin),math.floor(bounds.xmax+margin)
    local zmin,zmax=math.floor(bounds.zmin-margin),math.floor(bounds.zmax+margin)
    local work=0;local known=false;local ranges={}
    for x=xmin,xmax do for z=zmin,zmax do
        -- This lookup never requests a chunk load. Missing chunks intentionally ignore the 2-D contacts.
        local chunk=cell:getChunkForGridSquare(x,z,0)
        if chunk then
            known=true
            local range=ranges[chunk]
            if not range then
                range={lo=lo,hi=hi}
                -- Native B42 metadata covers all existing floors, including buildings.
                -- Tall objects remain covered by the protrusion-expanded lower bound.
                local bottom=chunk.getMinLevel and M.number(chunk:getMinLevel())
                local top=chunk.getMaxLevel and M.number(chunk:getMaxLevel())
                if bottom and top and bottom<=top then
                    range.lo=math.max(lo,math.floor(bottom));range.hi=math.min(hi,math.floor(top))
                end
                ranges[chunk]=range
            end
            for level=range.lo,range.hi do
                work=work+1
                if work>c.maxSquares then return {budget=true,work=work} end
                local square=cell:getGridSquare(x,z,level)
                if square then
                    local floor=level*scale
                    if square:TreatAsSolidFloor() and floor+margin>=bounds.ymin and floor-margin<=bounds.ymax then
                        return {blocked=true,work=work}
                    end
                    local objects=square:getObjects()
                    for i=0,objects:size()-1 do
                        local object=objects:get(i);local height=A.objectHeight(object,scale,c)
                        if height and floor+height+margin>=bounds.ymin and floor-margin<=bounds.ymax then return {blocked=true,work=work} end
                    end
                end
            end
        end
    end end
    return {unloaded=not known,work=work}
end
function A.sample(record,d)
    local v=record.vehicle;local temp=record.temp
    local forward=M.unit(vector(v:getForwardVector(temp)));local up=M.unit(vector(v:getUpVector(temp)))
    local right=M.unit(M.cross(up,forward));up=M.unit(M.cross(forward,right))
    local q=M.fromBasis(right,up,forward)
    local origin=vector(v:getWorldPos(0,0,0,temp));local position=M.v(origin.x,origin.z*d.physics.heightScale,origin.y)
    local velocity=vector(v:getLinearVelocity(temp))
    local function present(id)
        if VSC.RetractableGear and VSC.RetractableGear.position(v,d)<=.001 then return false end
        local wheel=v:getPartById("Tire"..id);local strut=v:getPartById("Suspension"..id)
        return wheel and wheel:getInventoryItem() and strut and strut:getInventoryItem()
    end
    return {bounds=C.bounds(position,q,record.boxes,d.gear and d.gear.wheels,present),velocity=velocity,worldTop=(record.worldLevels or d.contacts.worldLevels)*d.physics.heightScale}
end
function A.update(record,d,cell,now)
    local sample=A.sample(record,d);local c=d.contacts
    local due=not record.at or now-record.at>=c.intervalMs or now<record.at
    -- Descending or turning can enter a new envelope before the normal cache period expires.
    if record.reason=="ABOVE WORLD" and C.swept(sample,c).ymin<=sample.worldTop+c.protrusion+c.exitMargin then due=true end
    if record.clear and record.region then
        local b,r=sample.bounds,record.region
        due=due or b.xmin-c.exitMargin<r.xmin or b.xmax+c.exitMargin>r.xmax
            or b.zmin-c.exitMargin<r.zmin or b.zmax+c.exitMargin>r.zmax
            or b.ymin-c.exitMargin<r.ymin or b.ymax+c.exitMargin>r.ymax
    end
    if not due then return end
    local region
    local clear,reason=C.decide(sample,c,record.clear,function(bounds,margin)
        region={xmin=bounds.xmin-margin,xmax=bounds.xmax+margin,ymin=bounds.ymin-margin,ymax=bounds.ymax+margin,zmin=bounds.zmin-margin,zmax=bounds.zmax+margin}
        return A.inspect(cell,bounds,margin,c,d.physics.heightScale)
    end)
    record.region=region
    S.set(record,clear);record.at=now;record.sample=sample;record.reason=reason
end
function A.tick()
    local cell=getCell();if not cell then return end
    local now=getTimestampMs()
    -- Existing records are updated independently on every VM, using native replicated poses, not client clear flags.
    for v,record in pairs(A.records) do
        if v:isRemovedFromWorld() or v:getScript()~=record.owned then
            S.release(record);A.records[v]=nil
        else
            local ok,err=true,nil
            if not A.failed[v] then ok,err=pcall(A.update,record,record.definition,cell,now) end
            if not ok then S.set(record,false);record.reason="ERROR: NATIVE CONTACTS";A.failed[v]=true;print("[VSC] contact update: "..tostring(err)) end
        end
    end
    if now<A.nextScan and A.nextScan-now<=500 then return end;A.nextScan=now+500
    local iterator=cell:getVehicles():iterator()
    while iterator:hasNext() do
        local v=iterator:next();local d=VSC.Registry.get(v)
        if d and d.contacts and not A.records[v] and not A.failed[v]
            and (not d.scriptVersion or VSC.AircraftVersioning.seen[v]==d.scriptVersion.current) then
            local ok,record,err=pcall(function()
                local boxes=A.geometry(getScriptManager():getVehicle(d.script))
                local r,why=S.install(v,d)
                if r then r.boxes=boxes end
                return r,why
            end)
            if ok and record then
                record.definition=d;record.temp=Vector3f.new()
                record.worldLevels=IsoCell and IsoCell.getMaxHeight and M.number(IsoCell.getMaxHeight()) or d.contacts.worldLevels
                A.records[v]=record
            else A.failed[v]=true;print("[VSC] per-aircraft contacts unavailable: "..tostring(ok and err or record)) end
        end
    end
end
function A.reset()
    for _,r in pairs(A.records) do pcall(S.release,r) end
    A.records={};A.failed=setmetatable({}, {__mode="k"});A.nextScan=0
end
VSC.CoreEvents.add("OnTick","VSC/ContactAdapter",function() local ok,err=pcall(A.tick);if not ok and A.error~=tostring(err) then A.error=tostring(err);print("[VSC] contacts: "..A.error) end end)
Events.OnGameStart.Add(A.reset)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(A.reset) end
return A
