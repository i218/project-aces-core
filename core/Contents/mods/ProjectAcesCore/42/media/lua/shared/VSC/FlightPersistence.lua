require "VSC/AircraftIndex"
require "VSC/Math"
require "VSC/Registry"
require "VSC/RetractableGear"
VSC.FlightPersistence={pending=setmetatable({}, {__mode="k"}),lastCapture=setmetatable({}, {__mode="k"}),seen=setmetatable({}, {__mode="k"}),throttle=setmetatable({}, {__mode="k"}),resumed=setmetatable({}, {__mode="k"})}
local S,M=VSC.FlightPersistence,VSC.Math
local function vec(v)
    local x,y,z=M.number(v:x()),M.number(v:y()),M.number(v:z())
    if x and y and z then return M.v(x,y,z) end
end
local function basis(s)
    return M.validVector(s.forward) and M.validVector(s.up)
        and math.abs(M.length(s.forward)-1)<.01 and math.abs(M.length(s.up)-1)<.01
        and math.abs(M.dot(s.forward,s.up))<.01
end
function S.valid(s,d)
    return type(s)=="table" and s.schema==1 and s.script==d.script
        and M.finite(s.x) and M.finite(s.y) and math.abs(s.x)<10000000 and math.abs(s.y)<10000000
        and M.finite(s.height) and s.height>=-1000 and s.height<=1000000
        and M.validVector(s.velocity) and M.length(s.velocity)<=5000
end
function S.copy(s)
    local result={schema=1,script=s.script,x=s.x,y=s.y,height=s.height,velocity=M.v(s.velocity.x,s.velocity.y,s.velocity.z)}
    if basis(s) then
        result.forward=M.v(s.forward.x,s.forward.y,s.forward.z)
        result.up=M.v(s.up.x,s.up.y,s.up.z)
    end
    if type(s.gear)=="table" and type(s.gear.down)=="boolean" and M.finite(s.gear.position) and s.gear.position>=0 and s.gear.position<=1 then
        result.gear={down=s.gear.down,position=s.gear.position}
    end
    if type(s.pilot)=="string" and #s.pilot<=128 and M.finite(s.throttle) and s.throttle>=0 and s.throttle<=1 then
        result.pilot=s.pilot;result.throttle=s.throttle
    end
    result.held=s.held==true or nil
    return result
end
local function username(player)
    return player and player.getUsername and player:getUsername()
end
function S.snapshot(v,d)
    if S.pending[v] then return false end
    local runtime=VSC.Runtime
    local own=runtime and runtime.vehicleObject==v and runtime.pilotObject==v:getDriver() and not runtime.bench
    local waiting=VSCAircraftWaitingForChunks and VSCAircraftWaitingForChunks(v)
        or own and runtime.streamingMomentum and runtime.streamingMomentum.waiting
    local transform=v:getWorldTransform(Transform.new())
    local s={schema=1,script=d.script,x=M.number(v:getX()),y=M.number(v:getY()),height=M.number(transform:getOrigin():y()),velocity=vec(v:getLinearVelocity(Vector3f.new()))}
    if waiting then
        local packed=VSCAircraftCheckpointVelocity and VSCAircraftCheckpointVelocity(v)
        local x,y,z
        if type(packed)=="string" then x,y,z=packed:match("^([^|]+)|([^|]+)|([^|]+)$") end
        x,y,z=tonumber(x),tonumber(y),tonumber(z)
        local luaHold=own and runtime.streamingMomentum and runtime.streamingMomentum.held
        s.velocity=x and y and z and M.v(x,y,z) or luaHold and luaHold.velocity
        if not M.validVector(s.velocity) or M.length(s.velocity)<=.5 then return false end
        s.held=true
    end
    if own and (waiting or runtime.body and runtime.body.grounded==false) then
        s.pilot=username(runtime.pilotObject);s.throttle=runtime.throttle
    end
    if v.getForwardVector and v.getUpVector then
        s.forward=vec(v:getForwardVector(Vector3f.new()));s.up=vec(v:getUpVector(Vector3f.new()))
    end
    if not S.valid(s,d) then return nil end
    if not waiting and not isServer() and not v:isPhysicsActive() then
        -- A sleeping wreck still has a useful resting pose. Do not confuse it
        -- with an inactive airborne body or the native .995-floor load clamp.
        local cap=(math.floor(v:getZ())+.995)*d.physics.heightScale
        if not basis(s) or M.length(s.velocity)>.15 or s.height>=cap-.05 then return false end
    end
    local gear=VSC.RetractableGear.data(v,d)
    if type(gear)=="table" then s.gear={down=gear.down,position=gear.position} end
    return S.copy(s)
end
local function afloat(v)
    local s=VSC.WaterState and VSC.WaterState.get(v)
    return s and s.floating
end
function S.capture(v,d)
    if afloat(v) then return false end
    local s=S.snapshot(v,d);if not s then return false end
    if isServer() and s.height>(math.floor(v:getZ())+1)*d.physics.heightScale and M.length(s.velocity)<=.5 then return false end
    v:getModData().VSCFlightState=s
    return true
end
-- Called only after the normal server pilot/lease authorization. No extra packet stream.
function S.accept(v,d,s,at,player)
    if afloat(v) then return false end
    if not S.valid(s,d) then return false end
    local reach=math.max(64,M.length(s.velocity)*2)
    if math.abs(v:getX()-s.x)>reach or math.abs(v:getY()-s.y)>reach then return false end
    local data=v:getModData();local previous=data.VSCFlightState
    if S.valid(previous,d) and previous.held and M.length(s.velocity)<=.5 then return false end
    local saved=S.copy(s)
    if saved.pilot~=username(player) then saved.pilot=nil;saved.throttle=nil end
    data.VSCFlightState=saved;S.lastCapture[v]=at+1000
    return true
end
function S.reconnect(v,d,player)
    local s=d and v:getModData().VSCFlightState
    if S.valid(s,d) and s.held and s.pilot~=nil and s.pilot==username(player) then return S.copy(s) end
end
function S.offer(v,d,player,s)
    if not d or S.pending[v] or S.resumed[v] or afloat(v) or not S.valid(s,d) or not s.held or s.pilot==nil or s.pilot~=username(player) then return end
    S.pending[v]={state=S.copy(s),at=getTimestampMs()}
end
function S.takeThrottle(v,player)
    local saved=S.throttle[v];if not saved then return end
    S.throttle[v]=nil
    if v:getDriver()==player and saved.pilot==username(player) then return saved.throttle end
end
local function report(err)
    local message=tostring(err)
    if S.lastError~=message then S.lastError=message;print("[VSC] flight persistence: "..message) end
end
function S.loaded(v)
    if afloat(v) then v:getModData().VSCFlightState=nil;S.pending[v]=nil;return end
    if S.seen[v] then return end
    local d=VSC.Registry.get(v);if not d then return end
    S.seen[v]=true
    local s=v:getModData().VSCFlightState
    if S.valid(s,d) then
        S.pending[v]={state=S.copy(s),at=getTimestampMs()}
        local ok,err=pcall(S.resume,v,d);if not ok then report(err) end
    end
end
function S.restorePose(v,d,s)
    if VSC.Physics and VSC.Physics.invalidate then VSC.Physics.invalidate(v)end
    if not S.valid(s,d) then return "invalid" end
    -- The save's horizontal row and our recent checkpoint must describe the same area.
    -- Never teleport X/Y or revive a checkpoint after moving the vehicle elsewhere.
    local reach=math.max(2,M.length(s.velocity)*2)
    if math.abs(v:getX()-s.x)>reach or math.abs(v:getY()-s.y)>reach then return "stale" end
    local transform=v:getWorldTransform(Transform.new());local origin=transform:getOrigin()
    local height=M.number(origin:y());if not height then return "invalid" end
    local scale=d.physics.heightScale;local floor=math.floor(v:getZ())
    local cap=(floor+.995)*scale
    -- Exact B42 load clamp signature. Do not overwrite a newer replicated/live pose.
    local clamped=s.height>cap+.05 and math.abs(height-cap)<.05
    local resting=basis(s) and M.length(s.velocity)<=.15 and s.height<(floor+1)*scale
        and math.abs(height-s.height)<=2 and M.length(vec(v:getLinearVelocity(Vector3f.new())) or M.v(5000,0,0))<=.5
    if resting and not isServer() then
        -- Reload is not a ground-alignment command. Preserve the actual resting
        -- attitude and chassis height, including a belly landing or rolled body.
        local f,u=s.forward,s.up;local right=M.unit(M.cross(u,f))
        local y=math.asin(M.clamp(f.x,-1,1));local x,z
        if math.abs(math.cos(y))>1e-6 then x=math.atan2(-f.y,f.z);z=math.atan2(-u.x,right.x)
        else x=math.atan2(u.z,u.y);z=0 end
        v:setAngles(math.deg(x),math.deg(y),math.deg(z))
        transform=v:getWorldTransform(Transform.new());origin=transform:getOrigin()
        origin:set(origin:x(),s.height,origin:z());v:setWorldTransform(transform)
    elseif clamped then origin:set(origin:x(),s.height,origin:z());v:setWorldTransform(transform)
    elseif math.abs(height-s.height)>reach then return "stale" end
    local gear,part=VSC.RetractableGear.data(v,d)
    -- Native part state is newer/more precise than our periodic fallback. Never replace it.
    if not gear and part and s.gear then
        part:getModData().VSCRetractableGear={down=s.gear.down,position=s.gear.position}
        if not isClient() then v:transmitPartModData(part) end
    end
    return (clamped or resting) and "restored" or "current"
end
function S.resume(v,d)
    if afloat(v) then S.pending[v]=nil;return end
    local record=S.pending[v];if not record then return end
    if isClient() then
        local p=getPlayer()
        if getTimestampMs()-record.at>30000 then S.pending[v]=nil;return end
        if not p or v:getDriver()~=p or not v:isLocalPhysicSim() then return end
    end
    if not isServer() and (not VSC.Physics or not v:isPhysicsActive()
        or VSCAircraftWaitingForChunks and VSCAircraftWaitingForChunks(v)) then return end
    -- Consume before native effects. An exception may happen after an impulse was queued.
    S.pending[v]=nil
    local status=S.restorePose(v,d,record.state)
    if status=="stale" or status=="invalid" then return status end
    if not isServer() then
        local current=vec(v:getLinearVelocity(Vector3f.new()))
        if M.validVector(current) and M.length(current)<=.5 then
            VSC.Mass.sync(v)
            local wanted=record.state.velocity
            if not VSCResumeAircraftMomentum then wanted=M.limit(wanted,400) end
            local delta=M.sub(wanted,current)
            if M.length(delta)>.01 then
                local outcome=VSC.Physics.restoreMomentum(v,{mass=v:getMass(),velocity=current},delta,d)
                if outcome=="blocked" then S.pending[v]=record;return "waiting" end
            end
        end
        local s=record.state
        if s.held then S.resumed[v]=true end
        if s.pilot~=nil and s.throttle~=nil then S.throttle[v]={pilot=s.pilot,throttle=s.throttle} end
        local r=VSC.Runtime
        if r and (not r.vehicleId or r.vehicleId==v:getId()) then r.previous=nil;r.body=nil;r.result=nil;r.streamingMomentum=nil end
    end
    -- Dedicated has no native Bullet body. Keep the checkpoint until the first
    -- moving pilot replica arrives rather than replacing saved velocity with zero.
    if isServer() then S.lastCapture[v]=getTimestampMs()+5000 end
    return status
end
function S.step(v,d,at)
    if VSC.AircraftTeleport and VSC.AircraftTeleport.busy(v) then return end
    local pending=S.pending[v]~=nil
    if pending then S.resume(v,d) end
    if not pending and not isClient() and at>=(S.lastCapture[v] or 0) then
        if S.capture(v,d) then S.lastCapture[v]=at+500 end
    end
end
function S.scan()
    if isGamePaused and isGamePaused() then return end
    local cell=getCell();if not cell then return end
    local at=getTimestampMs();local visible={}
    for _,v in ipairs(VSC.AircraftScan.list(true)) do
        local d=VSC.Registry.get(v)
        if d then
            visible[v]=true
            -- Chunk reloads do not necessarily run the new-vehicle spawn event.
            -- Restore before periodic capture can overwrite the saved resting pose.
            local ok,err=pcall(function() S.loaded(v);S.step(v,d,at) end);if not ok then report(err) end
        end
    end
    for v in pairs(S.seen)do if not visible[v] then S.seen[v]=nil;S.lastCapture[v]=nil;S.pending[v]=nil;S.throttle[v]=nil;S.resumed[v]=nil end end
end
function S.start()
    -- Spawn-end callbacks may already have restored bodies before OnGameStart.
    -- Keep their consumed markers; starting the world must not queue momentum twice.
    local cell=getCell();if not cell then return end
    for _,v in ipairs(VSC.AircraftScan.list(true))do S.loaded(v)end
end
Events.OnSpawnVehicleEnd.Add(S.loaded)
Events.OnGameStart.Add(S.start)
Events.OnServerStarted.Add(S.start)
Events.OnTick.Add(S.scan)
if Events.OnSave then Events.OnSave.Add(function()
    if isClient() or isServer() then return end
    local r=VSC.Runtime;local v=r and r.vehicleObject
    local d=v and VSC.Registry.get(v)
    if d and not r.bench and v:getDriver()==r.pilotObject then
        local ok,err=pcall(S.capture,v,d);if not ok then report(err) end
    end
end) end
return S
