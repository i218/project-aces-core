require "VSC/ModelVisibility"
require "VSC/Motion"
require "VSC/AvionicsAdapter"
require "VSC/CockpitView"
require "VSC/CockpitControls"
require "VSC/CockpitInstruments"
require "VSC/AircraftEffects"
require "VSC/Registry"
require "VSC/RetractableGear"
local M,A=VSC.Math,VSC.Motion
VSC.MotionAdapter={records={},remote={},failed={}}
local S=VSC.MotionAdapter
function S.partVisible(vehicle,d,canopyPresent,gearPosition,effects,powerMode)
    if d.waterFloat then local s=VSC.WaterState and VSC.WaterState.get(vehicle);if not s or not s.floating then return false end end
    if d.wear then
        local p=vehicle:getPartById(d.wear.part)
        if not p or not p:getInventoryItem() then return false end
        local level=math.floor(VSC.Math.clamp((100-p:getCondition())/40,0,1)*9+.5)
        if level~=d.wear.level then return false end
    end
    if d.effect and not VSC.AircraftEffects.visible(effects,d.effect) then return false end
    if not A.gearVisible(d.retraction,gearPosition) then return false end
    if d.instrumentLight~=nil or d.gauge and d.gauge.powered then
        local mode=powerMode or VSC.AvionicsAdapter.powerMode(vehicle)
        if d.instrumentLight~=nil and mode~=d.instrumentLight or d.gauge and d.gauge.powered and mode==0 then return false end
    end
    local visible=d.channel~="canopy" or canopyPresent~=false
    if d.wheelPart then
        local wheel=vehicle:getPartById(d.wheelPart)
        visible=wheel and wheel:getInventoryItem()~=nil or false
    end
    for _,id in ipairs(d.visibleParts or {}) do
        local required=vehicle:getPartById(id)
        if not required or not required:getInventoryItem() then return false end
    end
    return visible
end
local function scriptText(groups)
    local lines={"vehicle VSCMotionPrivate {"};local parts,order={},{}
    for _,g in ipairs(groups) do
        if not parts[g.part] then parts[g.part]={};order[#order+1]=g.part end
        parts[g.part][#parts[g.part]+1]="model "..(g.modelId or "pose").." { file = "..g.model..", scale = 1.0, offset = 0 0 0, rotate = 0 0 0, }"
    end
    for _,part in ipairs(order) do lines[#lines+1]="part "..part.." { category = nodisplay, "..table.concat(parts[part]," ").." }" end
    lines[#lines+1]="}";return table.concat(lines,"\n")
end
function S.install(vehicle,definition)
    local owned=VehicleScript.new()
    owned:setModule(vehicle:getScript():getModule())
    owned:InitLoadPP("VSCMotionPrivate");owned:Load("VSCMotionPrivate",scriptText(definition.motion))
    local record={vehicle=vehicle,owned=owned,groups={},suspensionProfiles={},definition=definition,canopyDefinition=definition.canopy}
    record.canopyPart=definition.canopy and vehicle:getPartById(definition.canopy.doorPart)
    -- Resolve everything before touching the live model. Never replace an item-bearing part.
    for _,g in ipairs(definition.motion) do
        if g.compression then record.suspensionProfiles[g.compression.probe]=g.compression end
        local part=vehicle:getPartById(g.part)
        if part or not g.optional then
            part=assert(part,"missing motion carrier "..g.part)
            local mine=assert(owned:getPartById(g.part),"motion definition unavailable")
            local model=assert(mine:getModelById(g.modelId or "pose"),"motion model unavailable")
            record.groups[#record.groups+1]={definition=g,part=part,script=mine,original=part:getScriptPart(),model=model,angle=0,spin=0,visible=true,wheelPart=g.wheelPart and vehicle:getPartById(g.wheelPart)}
        elseif g.attitude or g.cockpit or g.gauge then record.attitudeMissing=true
        end
    end
    local ok,err=pcall(function()
        for _,g in ipairs(record.groups) do
            VSC.ModelVisibility.all(g.part,false)
            g.part:setScriptPart(g.script)
        end
        -- Once at installation. Per-frame transforms never rebuild ModelManager.
        local _,canopyPresent=S.canopyState(record)
        record.gearPosition=VSC.RetractableGear.position(vehicle,definition)
        for _,g in ipairs(record.groups) do
            g.visible=S.partVisible(vehicle,g.definition,canopyPresent,record.gearPosition)
            if g.definition.gauge then g.gaugeState=VSC.CockpitInstruments.values(nil);g.visible=g.visible and VSC.CockpitInstruments.visible(g.gaugeState,g.definition.gauge) end
            VSC.ModelVisibility.all(g.part,g.visible)
        end
    end)
    if not ok then
        for _,g in ipairs(record.groups) do
            pcall(function() VSC.ModelVisibility.all(g.part,false);g.part:setScriptPart(g.original);VSC.ModelVisibility.all(g.part,true) end)
        end
        error(err)
    end
    if record.attitudeMissing then print("[VSC] cockpit attitude carriers missing on id="..tostring(vehicle:getId()).."; new instruments require a fresh aircraft") end
    S.records[vehicle:getId()]=record
    return record
end
function S.targets(vehicle,at)
    local r=VSC.Runtime
    if r and r.armed and r.vehicleId==vehicle:getId() and vehicle:getDriver()==getPlayer()
        and r.visual and r.visualAt and (isGamePaused() or at-r.visualAt<500) then return r.visual end
    local remote=S.remote[vehicle:getId()]
    if vehicle:getDriver() and remote and (isGamePaused() or at-remote.at<1800) then return remote.targets end
    return A.neutral()
end
-- Native door state is persisted/replicated by PZ, independently of pilot motion leases.
function S.canopyState(record)
    local part=record.canopyPart
    if not part then
        if record.canopyDefinition and not record.canopyMissing then
            record.canopyMissing=true;print("[VSC] native canopy missing; use a fresh aircraft spawn")
        end
        return 0,true -- retain closed static fallback for older vehicles without the part
    end
    if not part:getInventoryItem() then return 0,false end
    local door=part:getDoor()
    return door and door:isOpen() and 1 or 0,true
end
function S.canopyPosition(vehicle)
    local record=S.records[vehicle:getId()]
    return record and record.canopyPosition
end
local function modelPose(record,g,controlValues,attitude,gear,compression)
    local d=g.definition
    if d.gauge then
        return VSC.CockpitInstruments.pose(record.gauges or VSC.CockpitInstruments.values(nil),d.gauge,record.definition.modelInvertX)
    elseif d.cockpit then
        return VSC.CockpitControls.pose(controlValues,d.cockpit,record.definition.modelInvertX)
    elseif d.effect then
        local offset,rotate=A.pose(d.axis,d.pivot,math.sin(record.effects.phase)*d.limit,record.definition.modelInvertX)
        if d.effect.travel then
            offset=M.add(offset,M.scale(d.effect.travel,1-(record.effects[d.effect.kind] or 0)))
        end
        return offset,rotate
    elseif d.attitude then
        return A.attitudePose(attitude,d.attitude,record.definition.modelInvertX)
    elseif d.engineSpin then
        return A.pose(d.axis,d.pivot,g.spin,record.definition.modelInvertX)
    elseif d.wheelPart then
        return A.wheelPose(d.axis,d.pivot,g.angle,d.wheelPivot,g.spin,d.wheelAxis,
            record.definition.modelInvertX,d.retraction,gear,d.compression,compression)
    end
    return A.pose(d.axis,d.pivot,g.angle,record.definition.modelInvertX,d.retraction,gear,d.compression,compression)
end
function S.update(record,targets,canopy,dt,canopyPresent,wheelSpeed,orientation,instruments,contact)
    local p=VSC.RetractableGear and VSC.RetractableGear.position(record.vehicle,record.definition) or 1
    record.gearPosition=A.approach(record.gearPosition or p,p,1,dt)
    local gearSleeping=record.definition.retraction and p==0 and record.gearPosition==0
        and not VSC.RetractableGear.down(record.vehicle,record.definition)
    local opening=0
    if record.definition.nozzle then opening=A.nozzle(targets,record.definition.nozzle,record.vehicle.isEngineRunning and record.vehicle:isEngineRunning()) end
    local rotor=record.definition.engineRotation
    if rotor then
        local running=record.vehicle.isEngineRunning and record.vehicle:isEngineRunning()
        local rpm=record.vehicle.getEngineSpeed and M.number(record.vehicle:getEngineSpeed()) or 0
        local target=running and M.clamp(math.max(rotor.idleRpm or 0,rpm or 0)/rotor.fullRpm,0,1) or 0
        local old=record.engineRotation or 0
        record.engineRotation=A.approach(old,target,target>old and rotor.spinUp or rotor.spinDown,dt)
        record.engineAngle=((record.engineAngle or 0)+(old+record.engineRotation)*.5*rotor.degreesPerSecond*dt)%360
    end
    local cockpit=VSC.CockpitView.active(record.vehicle)
    local powerMode=VSC.AvionicsAdapter.powerMode(record.vehicle)
    local reading=instruments or VSC.AvionicsAdapter.get(record.vehicle)
    local attitude=reading and reading.attitude or VSC.Avionics.attitude(orientation or M.q(),record.attitudeRoll)
    record.attitudeRoll=attitude.roll
    if cockpit then record.gauges=VSC.CockpitInstruments.values(reading,record.gauges) end
    local controlValues=VSC.CockpitControls.values(targets,reading)
    record.compression=record.compression or {}
    local measured=contact and contact.compressionMeters or {}
    for probe,d in pairs(record.suspensionProfiles or {}) do
        local target=record.gearPosition>=.999 and M.clamp((measured[probe] or 0)/d.travel,0,1) or 0
        record.compression[probe]=A.approach(record.compression[probe] or 0,target,d.rate or 5,dt)
    end
    controlValues,record.controlAnimation=VSC.CockpitControls.animate(record.controlAnimation,controlValues,dt)
    record.effects=VSC.AircraftEffects.step(record.effects,reading,record.definition.effects,dt,targets)
    for _,g in ipairs(record.groups) do
        local d=g.definition
        if d.channel=="canopy" or d.wheelPart or d.visibleParts or d.instrumentLight~=nil or d.retraction or d.effect or d.wear or d.waterFloat or d.gauge then
            local visible=S.partVisible(record.vehicle,d,canopyPresent,record.gearPosition,record.effects,powerMode)
            if d.gauge then
                local state=(cockpit and record.gauges or g.gaugeState) or VSC.CockpitInstruments.values(nil)
                if cockpit then g.gaugeState=state end
                visible=visible and VSC.CockpitInstruments.visible(state,d.gauge)
            end
            if visible~=g.visible then VSC.ModelVisibility.all(g.part,visible);g.visible=visible end
        end
        if not (gearSleeping and d.retraction and g.stowedPose)
            and (cockpit or not (d.attitude or d.cockpit or d.gauge)) and (not d.effect or g.visible) then
            local target=A.channel(targets,d.channel,canopy,opening)*d.limit*d.sign
            if d.channel=="nose" and record.gearPosition<.999 then target=0 end
            g.angle=A.approach(g.angle,target,d.rate,dt)
            if d.channel=="canopy" and d.limit~=0 then record.canopyPosition=M.clamp(g.angle/(d.limit*d.sign),0,1) end
            if d.engineSpin then
                g.spin=record.engineAngle or 0
            elseif d.wheelPart and not (gearSleeping and d.retraction) then
                g.spin=(g.spin+math.deg((wheelSpeed or 0)/d.wheelRadius)*dt)%360
            end
            local gear=d.retraction and record.gearPosition
            local compression=d.compression and record.compression[d.compression.probe]
            local old=g.pose
            -- Opaque airframe and gear poses depend only on these inputs.
            -- Reuse a settled pose, including while parked outside the cockpit.
            if not old or d.gauge or d.cockpit or d.effect or d.attitude
                or g.poseAngle~=g.angle or g.poseSpin~=g.spin or g.poseGear~=gear or g.poseCompression~=compression then
                local offset,rotate=modelPose(record,g,controlValues,attitude,gear,compression)
                if d.channel=="canopy" then offset=A.canopySeat(offset,g.angle,d.limit,record.definition.canopy) end
                if not old or old.ox~=offset.x or old.oy~=offset.y or old.oz~=offset.z
                    or old.rx~=rotate.x or old.ry~=rotate.y or old.rz~=rotate.z then
                    g.model:getOffset():set(offset.x,offset.y,offset.z)
                    g.model:getRotate():set(rotate.x,rotate.y,rotate.z)
                    g.pose={ox=offset.x,oy=offset.y,oz=offset.z,rx=rotate.x,ry=rotate.y,rz=rotate.z}
                end
                g.poseAngle,g.poseSpin,g.poseGear,g.poseCompression=g.angle,g.spin,gear,compression
            end
            -- Cache only after the exact final stowed pose and neutral steering
            -- have been evaluated; never skip the last animation frame.
            g.stowedPose=gearSleeping and g.angle==target or false
        end -- cockpit-only instrument presentation
    end
    record.cockpitActive=cockpit
end
function S.receive(module,command,args)
    if module~="VSC" or command~="motion" or type(args)~="table" or args.version~=1
        or not M.finite(args.vehicleId) or not M.finite(args.epoch) or not M.finite(args.sequence) or not A.valid(args.targets) then return end
    local previous=S.remote[args.vehicleId];local at=getTimestampMs()
    if previous and (args.epoch<previous.epoch or (args.epoch==previous.epoch and args.sequence<=previous.sequence)) then return end
    S.remote[args.vehicleId]={targets=args.targets,sequence=args.sequence,epoch=args.epoch,at=at}
end
local lastMs,nextScan=nil,0
function S.frame()
    local at=getTimestampMs();local dt=lastMs and M.clamp((at-lastMs)/1000,0,0.1) or 0;lastMs=at
    if isGamePaused() then return end -- Keep the exact presented nozzle/effect pose; no stale-input recomputation.
    for id,record in pairs(S.records) do
        if record.vehicle:isRemovedFromWorld() then S.records[id]=nil;S.remote[id]=nil;S.failed[id]=nil
        elseif not record.failed then
            local ok,err=pcall(function()
                local canopy,present=S.canopyState(record)
                local speed=0
                local body=VSC.Physics.read(record.vehicle,nil,0.01,record.definition)
                if body.grounded and body.velocity and body.orientation then
                    speed=M.dot(body.velocity,M.rotate(body.orientation,M.v(0,0,1)))
                end
                local entering=VSC.CockpitView.active(record.vehicle) and not record.cockpitActive
                local instruments=VSC.AvionicsAdapter.observe(record.vehicle,record.definition,body,at,entering)
                S.update(record,S.targets(record.vehicle,at),canopy,dt,present,speed,body.orientation,instruments,body.wheelContact)
            end)
            if not ok then record.failed=true;print("[VSC] motion stopped for "..tostring(id)..": "..tostring(err)) end
        end
    end
    for id,remote in pairs(S.remote) do if not isGamePaused() and at-remote.at>5000 then S.remote[id]=nil end end
end
function S.scan()
    local at=getTimestampMs();if at<nextScan and nextScan-at<=500 then return end;nextScan=at+500
    local cell=getCell();if not cell then return end
    local vehicles=cell:getVehicles();local seen={}
    local iterator=vehicles:iterator()
    while iterator:hasNext() do
        local vehicle=iterator:next();local definition=VSC.Registry.get(vehicle)
        if definition and definition.motion then
            local id=vehicle:getId();seen[id]=true;local record=S.records[id]
            if record and record.vehicle~=vehicle then S.records[id]=nil;S.failed[id]=nil;S.remote[id]=nil;record=nil end
            if S.failed[id] and S.failed[id]~=vehicle then S.failed[id]=nil;S.remote[id]=nil end
            if not record and not S.failed[id] then
                local ok,result=pcall(S.install,vehicle,definition)
                if ok then record=result else S.failed[id]=vehicle;print("[VSC] motion unavailable for "..tostring(id)..": "..tostring(result)) end
            end
        end
    end
    for id in pairs(S.failed) do
        if not seen[id] then S.failed[id]=nil;S.remote[id]=nil end
    end
end
Events.OnPostRender.Add(function() local ok,err=pcall(S.frame);if not ok and S.error~=tostring(err) then S.error=tostring(err);print("[VSC] motion frame: "..S.error) end end)
Events.OnTick.Add(function() local ok,err=pcall(S.scan);if not ok and S.scanError~=tostring(err) then S.scanError=tostring(err);print("[VSC] motion scan: "..S.scanError) end end)
Events.OnServerCommand.Add(S.receive)
Events.OnGameStart.Add(function() S.records={};S.remote={};S.failed={};lastMs=nil;nextScan=0 end)
return S
