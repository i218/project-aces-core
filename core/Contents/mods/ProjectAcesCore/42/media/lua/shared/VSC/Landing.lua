require "VSC/Math"
require "VSC/RateObserver"
require "VSC/RetractableGear"
VSC.Landing={}
local L,M=VSC.Landing,VSC.Math
local function vector(v) return M.v(v:x(),v:y(),v:z()) end
function L.sample(v,d,previous,dt)
    local temp=Vector3f.new();local origin=vector(v:getWorldPos(0,0,0,temp))
    local forward=M.unit(vector(v:getForwardVector(temp)));local up=M.unit(vector(v:getUpVector(temp)))
    local right=M.unit(M.cross(up,forward));up=M.unit(M.cross(forward,right))
    local q=M.fromBasis(right,up,forward)
    local rates,observation=VSC.RateObserver.step(previous and previous.rateObservation,q,dt,v)
    local velocity=vector(v:getLinearVelocity(temp));local omega=M.rotate(q,rates)
    local position=M.v(origin.x,origin.z*d.physics.heightScale,origin.y)
    local sample={mass=v:getMass(),wheels={},orientation=q,rateObservation=observation,position=position}
    sample.frozen=v.isPhysicsActive and not v:isPhysicsActive() or false
    sample.discontinuous=sample.frozen or previous and previous.frozen or previous and previous.position and M.length(M.sub(position,previous.position))>10+M.length(velocity)*math.max(0,dt)*2 or false
    local cell=getCell();local locked=VSC.RetractableGear.locked(v,d)
    for _,wheel in ipairs(d.gear.wheels) do
        local offset=M.rotate(q,wheel.point)
        local world=M.add(M.v(origin.x,origin.z*d.physics.heightScale,origin.y),offset)
        local relief=VSCAircraftReliefOffset and VSCAircraftReliefOffset(v,world.x,world.z) or 0
        relief=M.number(relief) or 0
        local level=math.floor((world.y-relief)/d.physics.heightScale+.5)
        local square
        -- Bounded loaded-floor search gives fast approaches time to arm; no chunk requests.
        for candidate=level,level-4,-1 do
            local found=cell and cell:getGridSquare(math.floor(world.x),math.floor(world.z),candidate)
            if found and found:TreatAsSolidFloor() then square=found;level=candidate;break end
        end
        local part=v:getPartById("Suspension"..wheel.id);local tire=v:getPartById("Tire"..wheel.id)
        local valid=locked and up.y>=d.gear.minimumUp and square and square:TreatAsSolidFloor() and part and part:getInventoryItem() and tire and tire:getInventoryItem()
        sample.wheels[wheel.id]={known=valid and true or false,clearance=world.y-level*d.physics.heightScale-relief,
            sink=math.max(0,-M.add(velocity,M.cross(omega,offset)).y)}
    end
    return sample
end
function L.step(record,sample,d,dt)
    local r=record or {wheels={}};local events={};local p=d.gear.landing
    if not p or sample.discontinuous or not M.finite(sample.mass) or sample.mass<=0 or not M.finite(dt) or dt<=0 or dt>.25 then return {wheels={}},events end
    for _,wheel in ipairs(d.gear.wheels) do
        local s=sample.wheels[wheel.id];local old=r.wheels[wheel.id]
        if not s or not s.known then r.wheels[wheel.id]=nil
        else
            local touching=s.clearance<=(d.ground.touchTolerance or .02) and s.clearance>=-d.gear.maxCompression
            local state=old or {air=0,armed=false,sink=0}
            if not touching then
                if s.clearance>=p.rearmClearance then state.air=state.air+dt else state.air=0 end
                if state.air>=p.rearmSeconds then state.armed=true end
                -- Retain only the most recent near-surface sample, never a remote dive peak.
                state.sink=s.clearance<=p.captureHeight and s.sink or 0
            else
                if old and state.armed then
                    local sink=math.max(s.sink,state.sink)
                    local excess=sample.mass/p.referenceMassKg*sink*sink-p.softSink*p.softSink
                    local loss=math.min(100,math.max(0,excess*p.damageGain))*M.clamp(p.damageScale or 1,0,1)
                    if loss>=1 then events[#events+1]={id=wheel.id,loss=math.ceil(loss),sink=sink} end
                end
                state.air=0;state.armed=false;state.sink=0
            end
            r.wheels[wheel.id]=state
        end
    end
    return r,events
end
function L.apply(v,events)
    if isClient() then return end
    for _,hit in ipairs(events) do
        local part=v:getPartById("Suspension"..hit.id)
        if part and part:getInventoryItem() and part:getCondition()>0 then
            part:setCondition(math.max(0,part:getCondition()-hit.loss))
            v:updatePartStats()
            v:transmitPartCondition(part)
        end
    end
end
return L
