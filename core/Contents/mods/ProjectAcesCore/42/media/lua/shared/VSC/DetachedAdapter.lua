require "VSC/ModelVisibility"
require "VSC/DetachedBodies"
require "VSC/Surface"
require "VSC/CargoStores"
-- Real vehicle ownership/inventory/seats, independent of the flight controller and Java.
VSC.DetachedAdapter={records=setmetatable({},{__mode='k'}),jobs={},fall=setmetatable({},{__mode='k'}),scale=2.44949}
local A,B,M=VSC.DetachedAdapter,VSC.DetachedBodies,VSC.Math
local function vec(v)return M.v(M.number(v:x()),M.number(v:y()),M.number(v:z()))end
local function authority()return not isClient()end
local function driver(v)return v and v:getDriver()end
function A.occupied(v)
    for seat=0,v:getMaxPassengers()-1 do if v:getCharacter(seat) then return true end end
    return false
end
function A.noEngine()return false end
function A.steer(person,turn,drive)
    if not authority() or not person then return false end
    local v=person:getVehicle();local p=B.profile(v);local record=v and A.records[v];local s=v and A.data(v)
    if not p or not p.passenger or not record or driver(v)~=person or not B.valid(s) or s.phase~='chute'
        or not M.finite(turn) or not M.finite(drive) then return false end
    record.control={turn=M.clamp(turn,-1,1),drive=M.clamp(drive,-1,1),at=getTimestampMs()}
    return true
end
function A.data(v)
    local part=v and v:getPartById('VSCBody');return part and part:getModData().VSCDetached,part
end
function A.surface(old,position,p)
    local cell=getCell();local steps=math.min(48,math.max(1,math.ceil(M.length(M.sub(position,old))/.75)))
    local best
    for i=1,steps do
        local point=M.add(old,M.scale(M.sub(position,old),i/steps));local x,z=math.floor(point.x),math.floor(point.z)
        local chunk=cell:getChunkForGridSquare(x,z,0);if not chunk then return nil,false end
        local minLevel=chunk:getMinLevel();local maxLevel=chunk:getMaxLevel()
        local bottom=math.max(minLevel,math.floor(math.min(old.y,point.y)/A.scale)-1)
        local top=math.min(maxLevel,math.floor(math.max(old.y,point.y)/A.scale))
        for floor=top,bottom,-1 do
            local square=cell:getGridSquare(x,z,floor)
            if square then
                local water=square:isWaterSquare() and not square:hasFloorOverWater()
                if VSC.Surface.supports(square) or water then
                    local height=floor*A.scale
                    if not best or height>best.height then best={height=height,water=water} end
                end
                local props=square:getProperties()
                if props and (not p.settleOnSurface or x~=math.floor(old.x)or z~=math.floor(old.z))
                    and (props:has(IsoFlagType.solid) or props:has(IsoFlagType.collideN) or props:has(IsoFlagType.collideW))
                    and point.y>floor*A.scale and point.y<(floor+1)*A.scale then return {height=math.max(0,old.y-p.clearance),wall=true},true end
            end
        end
    end
    return best,true
end
function A.pose(v)
    local f=M.unit(vec(v:getForwardVector(Vector3f.new())));local up=M.unit(vec(v:getUpVector(Vector3f.new())))
    local q=M.fromBasis(M.unit(M.cross(up,f)),up,f);local position=vec(v:getWorldPos(0,0,0,Vector3f.new()))
    return M.v(position.x,position.z*A.scale,position.y),q,up,vec(v:getLinearVelocity(Vector3f.new()))
end
function A.point(v,localPoint)
    local origin,q,up,velocity=A.pose(v);local offset=M.rotate(q,localPoint)
    local runtime=VSC.Runtime
    if runtime and runtime.vehicleId==v:getId() and runtime.body and runtime.body.rates then
        velocity=M.add(velocity,M.cross(M.rotate(q,runtime.body.rates),offset))
    end
    return M.add(origin,offset),q,up,velocity
end
function A.apply(v,s)
    local q=s.orientation;local right=M.rotate(q,M.v(1,0,0));local up=M.rotate(q,M.v(0,1,0));local forward=M.rotate(q,M.v(0,0,1))
    local yaw=math.asin(M.clamp(forward.x,-1,1));local pitch,roll
    if math.abs(math.cos(yaw))>1e-6 then pitch=math.atan2(-forward.y,forward.z);roll=math.atan2(-up.x,right.x)
    else pitch=math.atan2(up.z,up.y);roll=0 end
    local x,y=v:getX(),v:getY();v:setAngles(math.deg(pitch),math.deg(yaw),math.deg(roll))
    local transform=v:getWorldTransform(Transform.new());local origin=transform:getOrigin()
    origin:set(origin:x()+s.position.x-x,s.position.y,origin:z()+s.position.z-y)
    v:setWorldTransform(transform);v:setX(s.position.x);v:setY(s.position.z);v:setZ(0)
    v:setCollidable(false);v:setPhysicsActive(false,false)
    A.syncOccupants(v,s)
end
-- Scripted carriers do not receive normal native driving updates. Keep the
-- occupant's loading focus with the real carrier instead of its departure cell.
-- Physical altitude remains in the carrier transform/render profile, as for aircraft.
function A.syncOccupants(v,s)
    for seat=0,v:getMaxPassengers()-1 do
        local person=v:getCharacter(seat)
        if person and person:getVehicle()==v then
            person:setX(s.position.x);person:setY(s.position.z);person:setZ(v:getZ())
            person:setNextX(s.position.x);person:setNextY(s.position.z)
        end
    end
end
function A.visual(v,s)
    local profile=B.profile(v)
    if profile and type(profile.visual)=='function' then
        local ok,err=pcall(profile.visual,v,s)
        if not ok then
            A.visualErrors=A.visualErrors or {}
            if not A.visualErrors[profile.script] then A.visualErrors[profile.script]=true;print('[VSC] detached visual: '..tostring(err)) end
        end
    end
    if VSC.CargoStores then VSC.CargoStores.detachedInit(v) end
    local record=A.records[v];local cargo=v:getPartById('Cargo');local visible=cargo and cargo:getInventoryItem()~=nil
    if cargo and (not record or record.cargoVisible~=visible) then VSC.ModelVisibility.all(cargo,visible);if record then record.cargoVisible=visible end end
    local chute=v:getPartById('VSCParachute');local open=s and s.phase=='chute' or false
    if chute and (not record or record.chuteVisible~=open) then VSC.ModelVisibility.all(chute,open);if record then record.chuteVisible=open end end
end
function A.init(v)
    if not B.profile(v) then return end
    A.records[v]=A.records[v] or {at=getTimestampMs(),packet=0}
    A.records[v].cargoVisible=nil;A.records[v].chuteVisible=nil;A.records[v].settled=nil
    v:setPhysicsActive(false,false);v:setCollidable(false);A.visual(v,A.data(v))
end
function A.uninstallTest(v,part,person)
    if VSC.CargoStores and not VSC.CargoStores.detachedEmpty(v) then return false end
    local s=A.data(v)
    return s and (s.phase=='landed' or s.phase=='floating') and not A.occupied(v)
        and Vehicles.UninstallTest.Default(v,part,person) and (not part:isContainer() or part:getContainerContentAmount()<=0) or false
end
function A.publish(v,s)
    local old,part=A.data(v);s.seq=math.max(s.seq or 0,old and old.seq or 0)+1;part:getModData().VSCDetached=s;v:transmitPartModData(part)
end
local function token()
    local d=ModData.getOrCreate('VSCDetachedSerial');d.value=(d.value or 0)+1
    return tostring(getTimestampMs())..':'..tostring(d.value)
end
function A.prepare(source,part,p,point,person,seat,options)
    if not authority() or not source or not part or not part:getInventoryItem() then return nil,'source item missing' end
    local pending=part:getModData().VSCSeparation
    if pending then return nil,'release already pending' end
    local position,q,up,velocity=A.point(source,point)
    local square=getCell():getGridSquare(math.floor(position.x),math.floor(position.z),0)
    -- Carrier construction needs a loaded native anchor, not a landing surface
    -- under the airborne release point. Its actual pose is applied below.
    if not square and source.getSquare then square=source:getSquare() end
    if not square and person and person.getCurrentSquare then square=person:getCurrentSquare()end
    if not square then return nil,'release area not loaded' end
    local v=addVehicleDebug(p.script,IsoDirections.N,0,square);if not v then return nil,'carrier creation failed' end
    local id=token();local s=B.start(p,id,position,velocity,q,up);s.phase='attached'
    s.transfer={source=source:getId(),part=part:getId(),seat=seat or -1,item=part:getInventoryItem():getID(),point=point,
        person=person and person:getUsername() or nil,impulse=options and options.impulse or 0,personal=options and options.personal or false}
    local job={token=id,vehicle=v,source=source,part=part,item=part:getInventoryItem(),profile=p,point=point,person=person,seat=seat,options=options or {},at=getTimestampMs()}
    A.jobs[id]=job;part:getModData().VSCSeparation={token=id,vehicle=v:getId()};source:transmitPartModData(part)
    local chair=v:getPartById('SeatFrontLeft')
    if chair then chair:setInventoryItem(instanceItem(p.seatItem));v:transmitPartItem(chair) end
    A.init(v);A.publish(v,s);A.apply(v,s);return job
end
function A.cancel(job)
    if A.occupied(job.vehicle) then return false end
    if job.part then job.part:getModData().VSCSeparation=nil;job.source:transmitPartModData(job.part) end
    A.records[job.vehicle]=nil;job.vehicle:permanentlyRemove();A.jobs[job.token]=nil;return true
end
local function occupantKg(person)
    return person and 80+(person.getInventory and person:getInventory():getCapacityWeight() or 0) or 0
end
function A.commit(job)
    local v,source,part=job.vehicle,job.source,job.part
    if not part or part:getInventoryItem()~=job.item then return false,'source changed' end
    if job.person and driver(v)~=job.person then return false,'passenger has not transferred' end
    local position,q,up,velocity=A.point(source,job.point)
    if job.options.personal then local attached=A.data(v);position=attached.position;q=attached.orientation;up=M.v(0,1,0);velocity=attached.velocity end
    velocity=M.add(velocity,M.scale(up,job.options.impulse or 0))
    local p=job.profile
    if p.settleOnSurface then
        local floor=A.surface(M.add(position,M.v(0,p.clearance,0)),M.add(position,M.v(0,-.5,0)),p)
        if floor and not floor.wall then position.y=math.max(position.y,floor.height+p.clearance)end
    end
    local s=B.start(p,job.token,position,velocity,q,up)
    if p.manual then s.phase='chute' end
    local fuel=p.fuel and part:getContainerContentAmount() or 0;local condition=part:getCondition()
    -- All references are validated before the one-way inventory move.
    local cargo=v:getPartById('Cargo');if not cargo or cargo:getInventoryItem() then return false,'carrier cargo unavailable' end
    local cargoMass=0
    if VSC.CargoStores then
        local ok,weight=VSC.CargoStores.detach(source,part,v)
        if not ok then return false,'cargo hold unavailable' end
        cargoMass=weight
    end
    if part:isContainer() then part:setContainerContentAmount(0,false,true) end
    part:setInventoryItem(nil);part:getModData().VSCSeparation=nil
    cargo:setInventoryItem(job.item);cargo:setCondition(condition)
    if p.fuel then cargo:setContainerContentAmount(fuel,false,true) end
    source:transmitPartItem(part);source:transmitPartModData(part)
    v:transmitPartItem(cargo);v:transmitPartCondition(cargo);v:transmitPartModData(cargo)
    s.mass=job.item:getWeight()+fuel*(p.density or .8)+occupantKg(job.person)+cargoMass
    v:setInitialMass(math.max(1,s.mass-job.item:getWeight()-cargoMass));v:updateTotalMass()
    A.publish(v,s);A.apply(v,s);A.visual(v,s);A.jobs[job.token]=nil
    if job.options.personal and isServer() then sendServerCommand(job.person,'VSCDetached','consume',{token=job.token,vehicle=v:getId(),item=job.item:getID()}) end
    if p.onReleased then p.onReleased(source,part,v) end
    return true,v
end
function A.transferLocal(person,source,seat,target)
    if person:getVehicle()~=source or source:getCharacter(seat)~=person or target:isSeatOccupied(0) then return false end
    if not source:exit(person) then return false end
    triggerEvent('OnExitVehicle',person)
    if not target:enter(0,person) then source:enter(seat,person);return false end
    target:setCharacterPosition(person,0,'inside');target:transmitCharacterPosition(0,'inside')
    person:clearVariable('bEnteringVehicle');person:clearVariable('bExitingVehicle');triggerEvent('OnEnterVehicle',person)
    return true
end
function A.begin(job)
    if not job or A.jobs[job.token]~=job then return false end
    job.started=true
    local s=A.data(job.vehicle);if s and s.transfer then s.transfer.started=true;A.publish(job.vehicle,s) end
    if not job.person then return A.commit(job) end
    if isServer() then
        sendServerCommand(job.person,'VSCDetached','transfer',{token=job.token,source=job.source:getId(),seat=job.seat,target=job.vehicle:getId(),personal=job.options.personal or false,item=job.item:getID()})
        return true,job.vehicle
    end
    if not (job.options.personal and A.enterPersonal(job.person,job.vehicle,job.item:getID()) or not job.options.personal and A.transferLocal(job.person,job.source,job.seat,job.vehicle)) then A.cancel(job);return false,'seat transfer failed' end
    return A.commit(job)
end
function A.exitLocal(person)
    local v=person:getVehicle();local p=B.profile(v);if not p then return false end
    local s=A.data(v);if not B.valid(s) then return false end
    local point=M.add(s.position,M.rotate(s.orientation,M.v(1,0,0)))
    if s.phase=='landed' then
        local level=math.floor((s.position.y-p.clearance)/A.scale+.05)
        local cell=getCell();local exit
        local offsets={}
        for radius=1,6 do
            for _,axis in ipairs({{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}}) do offsets[#offsets+1]={axis[1]*radius,axis[2]*radius} end
        end
        for _,offset in ipairs(offsets) do
            local x,z=s.position.x+offset[1],s.position.z+offset[2]
            local square=cell and cell:getGridSquare(math.floor(x),math.floor(z),level)
            if square and VSC.Surface.supports(square) and square:isFree(false) then exit=M.v(x,level*A.scale,z);break end
        end
        if not exit then return false end
        point=exit
    end
    if not v:exit(person) then return false end
    person:setX(point.x);person:setY(point.z);person:setZ(point.y/A.scale);person:setNextX(point.x);person:setNextY(point.z)
    person:clearVariable('bEnteringVehicle');person:clearVariable('bExitingVehicle');person:clearVariable('ExitAnimationFinished')
    person:PlayAnim('Idle')
    A.fall[person]=s.phase~='landed' and {position=point,velocity=s.velocity,at=getTimestampMs()} or nil
    triggerEvent('OnExitVehicle',person);return true
end
-- Recover the actual released item, preserving identity, condition and mod data.
-- A loaded solid landing square and an empty seat are required; never delete a
-- body merely because the player or the ground has not replicated yet.
function A.recoverItem(v,s,p)
    if not authority() or not p.recoverAsItem or s.phase~='landed' or A.occupied(v) then return false end
    local cargo=v:getPartById('Cargo');local item=cargo and cargo:getInventoryItem()
    if not item then return false end
    local cell=getCell();local square=cell and cell:getGridSquare(math.floor(s.position.x),math.floor(s.position.z),math.floor((s.position.y-p.clearance)/A.scale+.05))
    if not square or not VSC.Surface.supports(square) then return false end
    local recovered,transaction=item,nil
    if VSC.CargoStores then
        recovered,transaction=VSC.CargoStores.packReleased(v,item)
        if not recovered then return false end
    end
    local oldFuel=item:getItemCapacity()
    if p.fuel then recovered:setItemCapacity(cargo:getContainerContentAmount()) end
    local ok,world=pcall(function()return square:AddWorldInventoryItem(recovered,s.position.x-math.floor(s.position.x),s.position.z-math.floor(s.position.z),0)end)
    -- A native call may fail after publishing. Check its actual ownership before
    -- undoing anything; never duplicate a world item after an uncertain result.
    if not ok then world=nil end
    if not world and recovered.getWorldItem then world=recovered:getWorldItem() end
    if not world then
        recovered:setItemCapacity(oldFuel)
        if transaction then transaction.rollback() end
        return false
    end
    if transaction then transaction.commit() end
    cargo:setInventoryItem(nil);v:transmitPartItem(cargo)
    A.records[v]=nil;v:permanentlyRemove()
    return true
end
function A.observe(person)
    if person:getVehicle() or not A.personalProfile(person) then A.fall[person]=nil;return end
    local now=getTimestampMs();local position=M.v(person:getX(),person:getZ()*A.scale,person:getY());local old=A.fall[person]
    if old then
        local dt=(now-old.at)/1000
        if dt>.02 and dt<.25 then A.fall[person]={position=position,velocity=M.limit(M.scale(M.sub(position,old.position),1/dt),1000),at=now} end
    else A.fall[person]={position=position,velocity=M.v(),at=now} end
end
-- A worn parachute stays with its owner until the native seat transfer succeeds.
-- This source adapter never enters the flight registry and never consumes an item early.
function A.personalSource(person,itemID)
    local item=person:getClothingItem_Back()
    if not item or item:getID()~=itemID then return nil end
    local part={}
    function part:getId()return 'Personal' end
    function part:getInventoryItem()return person:getClothingItem_Back()==item and item or nil end
    function part:getModData()return person:getModData() end
    function part:getCondition()return item:getCondition() end
    function part:isContainer()return false end
    function part:setInventoryItem(value)
        assert(value==nil,'personal source is removal-only')
        person:removeWornItem(item);person:setClothingItem_Back(nil);person:getInventory():Remove(item)
        if isServer() then syncClothingFields(person);syncVisuals(person) end
    end
    local source={}
    function source:getId()return -1 end
    function source:transmitPartItem()end
    function source:transmitPartModData()end
    function source:getWorldPos(_,__,___,out)return out:set(person:getX(),person:getY(),person:getZ()) end
    function source:getForwardVector(out)return out:set(0,0,1) end
    function source:getUpVector(out)return out:set(0,1,0) end
    function source:getLinearVelocity(out)
        local history=A.fall[person];local velocity=history and getTimestampMs()-history.at<500 and history.velocity or M.v()
        return out:set(velocity.x,velocity.y,velocity.z)
    end
    return source,part
end
function A.personalProfile(person)
    local item=person and person:getClothingItem_Back()
    if not item or item:getCondition()<=0 then return nil end
    local p=B.personalItems[item:getFullType()];if p and p.manual then return p,item end
end
function A.canDeployPersonal(person)
    local p,item=A.personalProfile(person)
    if not p or person:getVehicle() or person:isDead() then return false end
    local position=M.v(person:getX(),person:getZ()*A.scale,person:getY())
    local hit,loaded=A.surface(position,position,p)
    return loaded~=false and (not hit or position.y-hit.height>p.clearance+1),p,item
end
function A.deployPersonal(person)
    if not authority() then return false end
    local ok,p,item=A.canDeployPersonal(person);if not ok then return false end
    local source,part=A.personalSource(person,item:getID())
    local job=A.prepare(source,part,p,M.v(),person,-1,{personal=true})
    return job and A.begin(job) or false
end
function A.enterPersonal(person,target,itemID)
    local item=person:getClothingItem_Back()
    if person:getVehicle() or not item or item:getID()~=itemID or target:isSeatOccupied(0) then return false end
    if not target:enter(0,person) then return false end
    target:setCharacterPosition(person,0,'inside');target:transmitCharacterPosition(0,'inside')
    triggerEvent('OnEnterVehicle',person);return true
end
function A.requestPersonal(person)
    if not person then return false end
    if isClient() then sendClientCommand(person,'VSCDetached','deploy',{});return true end
    return A.deployPersonal(person)
end
function A.registerRender()
    if not VSCRegisterAircraftRender then return end
    for _,p in pairs(B.profiles) do local e=p.eye or {x=0,y=.65,z=0};VSCRegisterAircraftRender(p.script,e.x,e.y,e.z,p.radius or 3) end
    A.renderReady=true
end
function A.impact(v,s,p)
    local cargo=v:getPartById('Cargo');if not cargo or not cargo:getInventoryItem() then return end
    local damage=M.clamp(((s.impactSpeed or 0)-6)*6,0,100)
    cargo:setCondition(math.max(0,cargo:getCondition()-damage));v:transmitPartCondition(cargo)
    if p.fuel and cargo:getCondition()<=0 then cargo:setContainerContentAmount(0,false,true);v:transmitPartModData(cargo) end
    local person=driver(v)
    if person and damage>0 then
        if isServer() then sendServerCommand(person,'VSCDetached','impact',{vehicle=v:getId(),token=s.token,damage=damage,seq=s.impactSeq})
        else person:getBodyDamage():ReduceGeneralHealth(damage) end
    end
end
local function recover(v,s)
    local transfer=s.transfer;if not transfer then return end
    local source=getVehicleById(transfer.source);local part=source and source:getPartById(transfer.part)
    if transfer.personal then
        local person=driver(v)
        if person and person:getUsername()==transfer.person then source,part=A.personalSource(person,transfer.item) end
    end
    local item=part and part:getInventoryItem();local claim=part and part:getModData().VSCSeparation
    if item and item:getID()==transfer.item and claim and claim.token==s.token then
        local p=B.profile(v);local person=driver(v) or transfer.seat>=0 and source:getCharacter(transfer.seat) or nil
        if person and person:getUsername()~=transfer.person then return end
        local point=transfer.point or M.v()
        A.jobs[s.token]={token=s.token,vehicle=v,source=source,part=part,item=item,profile=p,point=point,person=person,seat=transfer.seat,
            options={impulse=transfer.impulse or 0,personal=transfer.personal or false},at=getTimestampMs(),started=transfer.started}
    end
end
function A.tick()
    if isGamePaused and isGamePaused() then A.at=getTimestampMs();return end
    local now=getTimestampMs();local dt=A.at and (now-A.at)/1000 or .01;A.at=now
    if dt<=0 or dt>.25 then return end
    if not A.renderReady and VSCRegisterAircraftRender then A.registerRender() end
    for id,job in pairs(A.jobs) do
        if job.started and (not job.person or driver(job.vehicle)==job.person) then A.commit(job)
        elseif now-job.at>15000 then A.cancel(job) end
    end
    for v,record in pairs(A.records) do
        local s,part=A.data(v);local p=B.profile(v)
        if p and not B.valid(s) and authority() and now-record.at>15000 and not A.occupied(v) then
            local cargo=v:getPartById('Cargo')
            if cargo and not cargo:getInventoryItem() then A.records[v]=nil;v:permanentlyRemove() end
        elseif p and B.valid(s) then
            if VSC.FlightRecorder and VSC.FlightRecorder.mode>0 and now>=(record.diagnosticAt or 0) then
                record.diagnosticAt=now+5000
                local actual=v:getWorldPos(0,0,0,Vector3f.new())
                print(string.format('[VSC] detached id=%s phase=%s simulated=%.2fm native=%.2fm vertical=%.2fm/s waiting=%s',
                    tostring(v:getId()),s.phase,s.position.y,actual:z()*A.scale,s.velocity.y,tostring(s.waiting==true)))
            end
            if authority() then
                if s.phase=='attached' then
                    if not A.jobs[s.token] then recover(v,s) end
                    local job=A.jobs[s.token]
                    if job and (not job.options.personal or not driver(v)) then local position,q=A.point(job.source,job.point);s.position=position;s.orientation=q end
                else
                    local before=s.impactSeq or 0
                    local control=record.control
                    if control and now-control.at>350 then record.control=nil;control=nil end
                    if s.phase~='landed' and s.phase~='floating' then s=B.step(s,p,dt,A.surface,control) end
                    if (s.impactSeq or 0)>before then A.impact(v,s,p) end
                end
                part:getModData().VSCDetached=s
                local settled=s.phase=='landed' or s.phase=='floating'
                if settled and not record.settled or not settled and now-record.at>=200 then A.publish(v,s);record.at=now end
                if not settled or not record.settled then A.apply(v,s) end
                record.settled=settled;A.visual(v,s)
                if settled then A.recoverItem(v,s,p) end
            else
                if record.packet~=s.seq then record.predicted=B.copy(s);record.packet=s.seq;record.received=now end
                if record.predicted then
                    if now-(record.received or now)<350 then record.predicted=B.step(record.predicted,p,dt,A.surface) end
                    local settled=record.predicted.phase=='landed' or record.predicted.phase=='floating'
                    if not settled or not record.settled or record.settledSeq~=s.seq then A.apply(v,record.predicted) end
                    record.settled=settled;record.settledSeq=s.seq;A.visual(v,record.predicted)
                end
            end
        end
    end
end
Events.OnTick.Add(A.tick)
Events.OnPlayerUpdate.Add(A.observe)
Events.OnGameStart.Add(A.registerRender)
return A
