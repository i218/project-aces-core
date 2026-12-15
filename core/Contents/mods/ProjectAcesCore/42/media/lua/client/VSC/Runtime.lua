require "VSC/CoreEvents"
require "VSC/StreamingMomentum"
require "VSC/BoundaryDamage"
require "VSC/PhysicsAdapter"
require "VSC/FlightPersistence"
require "VSC/AvionicsAdapter"
require "VSC/NavigationLights"
require "VSC/RetractableGear"
require "VSC/Simulation/FixedWing"
require "VSC/IsometricFlight"
require "VSC/Protocol"
require "VSC/Settings"
require "VSC/PilotControls"
require "VSC/Parking"
require "VSC/Autopilot"
require "VSC/Motion"
require "VSC/RestAdapter"
require "VSC/GearAdapter"
require "VSC/FlightRecorder"
local M=VSC.Math
VSC.Runtime={armed=false,manualPause=false,bench=false,direct=false,throttle=0,sequence=0,status="DISARMED",lastRequest=-10000,pending={},lastAck=-1}
local R=VSC.Runtime
local function time() return assert(M.number(getTimestampMs()),"clock unavailable") end
local function pilot()
    local player=getPlayer()
    local vehicle=player and player:getVehicle()
    if vehicle and not player:isDead() and not vehicle:isRemovedFromWorld() and vehicle:getDriver()==player and VSC.Registry.get(vehicle) then return player,vehicle end
end
function R.disarm(reason)
    R.streamingMomentum=nil;R.boundaryDamage=nil;R.sentHoldCheckpoint=nil
    R.isometricFlight=nil
    VSC.PilotControls.reset(R)
    VSC.FlightHardware.reset()
    R.autopilot=nil;R.visual=nil;R.result=nil;R.body=nil;R.flaperons=nil;R.lef=nil
    R.armed=false;R.approved=nil;R.pending={};R.previous=nil;R.throttle=0;R.status=reason or "DISARMED"
end
function R.toggleArmed()
    if not pilot() or not R.adminAllowed() or VSC.Settings.inputBlocked() then return false end
    if R.armed then R.manualPause=true;R.disarm("MANUALLY PAUSED") else
        R.manualPause=false
        R.armed=true;R.lastRequest=-10000;R.status="WAITING FOR AUTHORITY"
    end
    return true
end
function R.adminAllowed()
    local player=getPlayer()
    if not player then return false end
    if not isClient() then return R.debugAllowed() end -- Solo admin tools are debug-only.
    return isAdmin and isAdmin()==true or false
end
function R.debugAllowed() return isDebugEnabled and isDebugEnabled() or false end
function R.setBench(bench)
    if not pilot() or (bench and not R.debugAllowed()) then return false end
    R.bench=bench==true;R.disarm("MODE CHANGED");R.lastRequest=-10000
    return true
end
function R.toggleGear()
    local player,vehicle=pilot();local d=VSC.Registry.get(vehicle)
    if not d or not d.retraction or VSC.Settings.inputBlocked() then return false end
    local down=not VSC.RetractableGear.down(vehicle,d)
    if not down and not VSC.RetractableGear.canRetract(vehicle,d) then R.gearMessage=getText("UI_VSC_GearGroundLock");R.gearMessageUntil=time()+2000;R.status=R.gearMessage;return false end
    if isClient() then sendClientCommand(player,"VSC","gear",{vehicleId=vehicle:getId(),down=down})
    else VSC.RetractableGear.request(vehicle,d,down) end
    return true
end
function R.toggleNavigationLights()
    local player,vehicle=pilot();local d=VSC.Registry.get(vehicle)
    if not d or not d.navigationLights or VSC.Settings.inputBlocked() then return false end
    local on=not VSC.NavigationLights.selected(vehicle,d)
    if isClient() then sendClientCommand(player,"VSC","navigationLights",{vehicleId=vehicle:getId(),on=on});return true end
    return VSC.NavigationLights.set(vehicle,d,on)
end
function R.toggleLights()
    local player,vehicle=pilot()
    if not vehicle or VSC.Settings.inputBlocked() or not vehicle:hasHeadlights() then return false end
    sendClientCommand(player,"vehicle","setHeadlightsOn",{on=not vehicle:getHeadlightsOn()})
    return true
end
function R.levelMode(vehicle,body,definition)
    if R.bench or not definition then return 'ground' end
    if (not body or not VSC.Math.validVector(body.velocity) or not VSC.Math.validVector(body.position)) and vehicle then local ok,fresh=pcall(VSC.Physics.read,vehicle,nil,.01,definition);if ok then body=fresh end end
    if not body or not VSC.Math.validVector(body.velocity) or not VSC.Math.validVector(body.position) then return 'ground' end
    if body.grounded or body.wheelContact and (body.wheelContact.count or 0)>0 then return 'ground' end
    if VSC.Physics.recoverySurface(vehicle,body,definition) then return 'ground' end
    return VSC.Math.length(body.velocity)>(definition.ground and definition.ground.recoverySpeed or .15) and 'air' or 'ground'
end
function R.levelAircraft()
    local player,vehicle=pilot()
    if not vehicle or VSC.Settings.inputBlocked() then return false end
    if R.autopilot or R.pendingLevel then R.autopilot=nil;R.pendingLevel=nil;R.pendingLevelMode=nil;return true end
    local mode=R.levelMode(vehicle,R.body,VSC.Registry.get(vehicle))
    if R.bench or R.manualPause then R.bench=false;R.manualPause=false;R.disarm("ALIGN REQUESTED") end
    R.pendingLevel=vehicle:getId();R.pendingLevelMode=mode
    return true
end
function R.levelActionText()
    if R.autopilot then return "UI_VSC_DisableAutopilot" end
    local _,v=pilot()
    if v and R.levelMode(v,R.body,VSC.Registry.get(v))=="air" then return "UI_VSC_EnableAutopilot" end
    return "UI_VSC_LevelAircraft"
end
function R.toggleAssist()
    if not pilot() then return false end
    R.direct=not R.direct
    return true
end
function R.logDiagnostics()
    if not R.debugAllowed() then return false end
    local b=R.body
    if b then
        print(string.format("[VSC] id=%s mode=%s status=%s speed=%.2f altitude=%.2f q=%.3f,%.3f,%.3f,%.3f rates=%.2f,%.2f,%.2f",
            tostring(R.vehicleId),R.bench and "LAB" or "FLIGHT",R.status,VSC.Math.length(b.velocity),b.position.y,
            b.orientation.w,b.orientation.x,b.orientation.y,b.orientation.z,b.rates.x,b.rates.y,b.rates.z))
        print(string.format("[VSC] mass=%.0f kg",b.mass))
        if R.lef then print(string.format("[VSC] LEF mode=%s actual=%.1f target=%.1f degrees pressureProxy=%.4f",R.lef.mode,math.deg(R.lef.positionRad),math.deg(R.lef.targetRad),R.lef.pressureRatio or 0)) end
        if R.flaperons then print(string.format("[VSC] flaperons mode=%s landing=%s left=%.1f right=%.1f degrees",R.flaperons.mode,tostring(R.flaperons.landing),math.deg(R.flaperons.leftRad),math.deg(R.flaperons.rightRad))) end
        print(string.format("[VSC] ground=%s steering=%.3f resting=%s",tostring(b.grounded),R.result and R.result.steering or 0,tostring(R.result and R.result.resting==true)))
        print(string.format("[VSC] throttle=%.3f fullContact=%s velocity=%.3f,%.3f,%.3f force=%.1f,%.1f,%.1f",R.throttle,tostring(b.fullContact),b.velocity.x,b.velocity.y,b.velocity.z,R.result and R.result.force.x or 0,R.result and R.result.force.y or 0,R.result and R.result.force.z or 0))
    end
end
function R.ack(module,command,args)
    if module~="VSC" or command~="lease" or type(args)~="table" or args.version~=1 then return end
    if not M.finite(args.sequence) or args.sequence<=R.lastAck or not R.pending[args.sequence] or args.vehicleId~=R.vehicleId then return end
    if not R.armed or args.enabled~=true or args.bench~=R.bench then return end
    local at=R.pending[args.sequence]
    if time()-at>=VSC.Protocol.leaseMs then return end
    if not R.parkingReady then
        if type(args.parking)=="boolean" then R.parkingBrake=args.parking end
        R.parkingReady=true
    end
    R.approved={at=at,bench=args.bench};R.lastAck=args.sequence
    if args.flight and R.vehicleObject and R.pilotObject then
        VSC.FlightPersistence.offer(R.vehicleObject,VSC.Registry.get(R.vehicleObject),R.pilotObject,args.flight)
    end
    for seq in pairs(R.pending) do if seq<=args.sequence then R.pending[seq]=nil end end
end
function R.tick()
    if R.bench and not R.debugAllowed() then R.bench=false;R.disarm("DEBUG MODE CLOSED") end
    local player,vehicle=pilot()
    if not vehicle then
        if R.vehicleId then R.disarm("PILOT LEFT VEHICLE") end
        R.pendingLevel=nil;R.vehicleId=nil;R.pilotObject=nil;R.vehicleObject=nil;R.body=nil;R.manualPause=false;R.gearHeld=false;return
    end
    local id=assert(M.number(vehicle:getId()))
    if R.vehicleId~=id or R.pilotObject~=player or R.vehicleObject~=vehicle then R.disarm("PILOT ENTERED");R.takeoffReportId=nil;R.parkingBrake=VSC.Parking.get(vehicle);R.parkingReady=not isClient();R.manualPause=false;R.lastRequest=-10000 end
    R.pilotObject=player;R.vehicleObject=vehicle
    R.vehicleId=id
    if VSC.AircraftTeleport and VSC.AircraftTeleport.busy(vehicle) then R.isometricFlight=nil;R.status="TELEPORT: LOADING DESTINATION";return end
    local definition=VSC.Registry.get(vehicle)
    local afloat=VSC.WaterState and VSC.WaterState.get(vehicle)
    if afloat and afloat.floating then
        R.throttle=0;R.afterburner=0;R.previous=nil;R.isometricFlight=nil;R.status="AFLOAT / ENGINE WATER DAMAGE"
        R.body=VSC.Physics.read(vehicle,nil,.01,definition);return
    end
    local now=time()
    local dt=assert(M.number(getGameTime():getPhysicsSecondsSinceLastUpdate()))
    local nativeActive=not vehicle.isPhysicsActive or vehicle:isPhysicsActive()
    local longFrame=dt>definition.physics.maxFrameSeconds
    local waitingForChunks=VSCAircraftWaitingForChunks and VSCAircraftWaitingForChunks(vehicle)
    local recoveringInput,interrupted=VSC.PilotControls.inputRecovery(R,now,definition.physics.maxFrameSeconds,
        longFrame or waitingForChunks)
    if interrupted then
        R.previous=nil
        if not R.autopilot then VSC.Flaperons.releaseRoll(R.flaperons) end
    end
    local held=VSC.Settings.down("gear")
    if held and not R.gearHeld and not recoveringInput then R.toggleGear() end
    R.gearHeld=held
    if dt<=0 then return end
    if VSCSyncAircraftRelief then
        R.previous=VSC.Physics.rebasePrevious(R.previous,VSCSyncAircraftRelief(vehicle,dt))
        if VSC.Physics.invalidate then VSC.Physics.invalidate(vehicle)end
    end
    if R.manualPause then return end
    if longFrame and nativeActive and not (R.streamingMomentum and R.streamingMomentum.waiting) then
        R.previous=nil;R.result=nil;R.status="LONG FRAME: RESAMPLING CONTROLS"
        VSC.FlightRecorder.note(vehicle,dt,now,R.status);return
    end
    -- Keep the flight solve and lease alive while options/chat consume input.
    -- In multiplayer these windows do not pause the world.
    local inputBlocked=recoveringInput or VSC.Settings.inputBlocked()
    R.inputBlocked=inputBlocked
    if inputBlocked then VSC.FlightHardware.reset() end
    if isClient() and not vehicle:isLocalPhysicSim() then VSC.FlightRecorder.note(vehicle,dt,time(),"WAITING FOR NATIVE AUTHORITY");R.disarm("WAITING FOR NATIVE AUTHORITY");return end
    if not R.armed then R.armed=true;R.lastRequest=-10000 end
    VSC.Mass.sync(vehicle)
    local body=VSC.Physics.read(vehicle,R.previous,dt,definition,true)
    R.previous=body;R.body=body
    if not R.armed then return end
    local checkpointWaiting=isClient() and waitingForChunks
    if not checkpointWaiting then R.sentHoldCheckpoint=nil end
    local checkpointDue=checkpointWaiting and not R.sentHoldCheckpoint and now-R.lastRequest>=VSC.Protocol.requestGapMs
    if isClient() and (now-R.lastRequest>=500 or checkpointDue) then
        R.sequence=R.sequence+1;R.lastRequest=now;R.pending[R.sequence]=now
        for seq,at in pairs(R.pending) do if now-at>=VSC.Protocol.leaseMs then R.pending[seq]=nil end end
        local desiredParking
        if R.parkingReady then desiredParking=R.parkingBrake==true end
        local snapshot=not R.bench and VSC.FlightPersistence.snapshot(vehicle,definition) or nil
        if snapshot and snapshot.held then R.sentHoldCheckpoint=true end
        sendClientCommand(player,"VSC","lease",{version=1,vehicleId=id,sequence=R.sequence,enabled=true,bench=R.bench,parking=desiredParking,flight=snapshot})
    end
    if isClient() then
        if not R.approved then R.status="WAITING FOR SERVER";return end
        if now-R.approved.at>=VSC.Protocol.leaseMs then R.disarm("SERVER LEASE EXPIRED: RECONNECTING");return end
    end
    if not R.bench then
        local restoredThrottle=VSC.FlightPersistence.takeThrottle(vehicle,player)
        if restoredThrottle~=nil then R.throttle=restoredThrottle end
    end
    local active=nativeActive
    if not R.bench then
        local contact=VSC.ContactAdapter and VSC.ContactAdapter.records[vehicle]
        local clear=contact and contact.clear and contact.at and now>=contact.at and now-contact.at<=250
        local missing=not active and clear and VSC.BoundaryDamage.missing(vehicle,body)
        local repaired
        R.boundaryDamage,repaired=VSC.BoundaryDamage.step(R.boundaryDamage,vehicle,player,body,active,now,clear,missing)
        if repaired>0 then VSC.FlightRecorder.note(vehicle,dt,now,"BOUNDARY DAMAGE RESTORED: "..repaired) end
    else R.boundaryDamage=nil end
    local delta
    if not R.bench then
        R.streamingMomentum,delta=VSC.StreamingMomentum.step(R.streamingMomentum,vehicle,player,body,active,now,
            VSC.PhysicsBridge and VSC.PhysicsBridge.ready==true and not VSCResumeAircraftMomentum,
            not active and VSC.BoundaryDamage.missing(vehicle,body))
    else R.streamingMomentum=nil end
    if delta then
        -- Step consumed this recovery already. Propagate any queue failure: no retry.
        VSC.Physics.restoreMomentum(vehicle,body,delta,definition)
        R.previous=nil;R.body=nil;R.result=nil;R.status="RESUMING FLIGHT MOMENTUM"
        VSC.FlightRecorder.note(vehicle,dt,now,R.status)
        return -- do not mix the one-shot recovery with a stale zero-speed flight solve
    end
    if vehicle.isPhysicsActive and not vehicle:isPhysicsActive() then
        R.previous=nil;R.body=nil;R.result=nil;R.status="WAITING FOR PHYSICS"
        VSC.FlightRecorder.note(vehicle,dt,time(),"WAITING FOR PHYSICS")
        return
    end
    if longFrame then R.previous=nil;R.result=nil;R.status="LONG FRAME: RESAMPLING CONTROLS";VSC.FlightRecorder.note(vehicle,dt,now,R.status);return end
    if R.pendingLevel and R.pendingLevel~=id then R.pendingLevel=nil end
    if R.pendingLevel then
        local surface=VSC.Physics.recoverySurface(vehicle,body,definition)
        if surface and definition.retraction and not VSC.RetractableGear.locked(vehicle,definition) then
            if not VSC.RetractableGear.down(vehicle,definition) then R.toggleGear() end
            R.status=getText("UI_VSC_ExtendGear");return
        end
        local requestedMode=R.pendingLevelMode or R.levelMode(vehicle,body,definition)
        R.pendingLevel=nil;R.pendingLevelMode=nil
        if surface then
            if VSC.Physics.levelGround(vehicle,surface,definition) then
                R.previous=nil;R.autopilot=nil;R.throttle=0;R.result=nil;R.status="ALIGNED ON GROUND";return
            end
        elseif requestedMode=="air" and R.levelMode(vehicle,body,definition)=="air" then
            R.autopilot=VSC.Autopilot.start(body,R.throttle)
        else R.status="ALIGN: NO LOADED SUPPORT";return end
    end
    local input=inputBlocked and {pitch=0,roll=0,yaw=0,throttleDelta=0,lift=0,
        brake=false,reverse=false,zero=false,throttleHeld=false} or VSC.Settings.input()
    if not inputBlocked and not R.bench then VSC.FlightHardware.merge(input,player,R) end
    local vr=VSCReadPzvrFlightControls and VSCReadPzvrFlightControls(vehicle,
        not inputBlocked and not R.bench and VrApi~=nil and VrApi.status~=nil and VrApi.status()=="VR_ACTIVE",R.throttle)
    if vr then
        if M.finite(vr.pitch) and M.finite(vr.roll) then
            input.pitch=VSC.Settings.orient("pitch",M.clamp(vr.pitch,-1,1))
            input.roll=VSC.Settings.orient("roll",M.clamp(vr.roll,-1,1))
            input.vr=true
        end
        if M.finite(vr.throttle) and not input.zero then
            input.throttleTarget=M.clamp(vr.throttle,0,1)
            input.throttleDelta=0;input.throttleHeld=true;input.reverse=false;input.vr=true
        end
    end
    R.inputSource=input.vr and "vr" or input.flightstick and "flightstick" or input.pedals and "pedals" or input.gamepad and "gamepad" or "keyboard"
    if R.autopilot and (body.grounded or math.abs(input.pitch)>0.01 or math.abs(input.roll)>0.01
        or math.abs(input.yaw)>0.01 or input.throttleDelta~=0 or input.zero or input.brake
        or input.throttleTarget and math.abs(input.throttleTarget-R.throttle)>.01) then R.autopilot=nil end
    local wasParked=R.parkingBrake==true
    if recoveringInput then input.parking=wasParked
    else VSC.PilotControls.update(R,input,body,definition,dt,R.bench) end
    if wasParked~=(R.parkingBrake==true) then
        if isClient() then
            R.sequence=R.sequence+1
            sendClientCommand(player,"VSC","parking",{version=1,vehicleId=id,sequence=R.sequence,
                enabled=true,bench=R.bench,parking=R.parkingBrake==true})
        else VSC.Parking.set(vehicle,R.parkingBrake==true) end
    end
    VSC.Parking.native(vehicle,body,R.parkingBrake==true and not R.bench)
    -- Ignition stays native: stopped engines never retain or generate commanded thrust.
    if not R.bench and not VSC.EnginePower.available(vehicle,definition) then R.throttle=0;R.afterburner=0;R.afterburnerPause=0;input.reverse=false end
    input.throttle=R.throttle;input.direct=R.direct
    if R.autopilot then
        input.autoRates,input.throttle=VSC.Autopilot.update(R.autopilot,body,definition)
        if not VSC.EnginePower.available(vehicle,definition) then input.throttle=0 end
        R.throttle=input.throttle
    end
    if R.autopilot then R.afterburner=0;R.afterburnerPause=0 end
    input.afterburner=R.afterburner or 0
    input.engineAvailable=VSC.EnginePower.available(vehicle,definition)
    VSC.FlightTuning.apply(definition)
    if R.takeoffReportId~=id and VSC.FlightTuning.maximum then
        R.takeoffReportId=id
        print(string.format("[VSC] takeoff id=%s script=%s java=%s mass=%.0f rotation=%.1f km/h limit=%.1f km/h engine=%s parking=%s",
            tostring(id),tostring(definition.script),tostring(VSC.PhysicsBridge and VSC.PhysicsBridge.ready==true or false),body.mass,
            definition.flight.takeoffSpeedKmh or 0,VSC.FlightTuning.maximum(definition,body.mass),
            tostring(input.engineAvailable),tostring(R.parkingBrake==true)))
    end
    body.lef=R.lef
    R.flaperons=VSC.Flaperons.step(R.flaperons,body,input,definition,dt,R.bench)
    input.flaperons=R.flaperons
    R.lef=VSC.LeadingEdgeFlaps.step(R.lef,body,input,definition,dt,R.bench)
    input.lef=R.lef;body.lef=R.lef
    local result=VSC.FixedWing.solve(body,input,definition,R.bench)
    local isometricStatus
    if not R.bench and not R.autopilot and VSC.IsometricFlight.available() then
        R.isometricFlight,isometricStatus=VSC.IsometricFlight.step(R.isometricFlight,body,input,definition,dt,result)
    else R.isometricFlight=nil end
    local water=VSC.WaterAdapter and VSC.WaterAdapter.records[vehicle]
    if water and water.floating then result.force=M.v();result.torque=M.v() end
    result.resting=VSC.RestAdapter.step(vehicle,body,result,dt,R.bench)
    if not result.resting then VSC.Physics.apply(vehicle,result,dt,definition,true) end
    R.visual=VSC.Motion.controls(input,result,definition);R.visualAt=now
    if isClient() and definition.motion and now-(R.lastVisualSend or -10000)>=200 then
        R.visualSequence=(R.visualSequence or 0)+1;R.lastVisualSend=now
        sendClientCommand(player,"VSC","motion",{version=1,vehicleId=id,sequence=R.visualSequence,targets=R.visual})
    end
    R.result=result;R.status=isometricStatus or (R.autopilot and "AUTOPILOT: LEVEL FLIGHT" or R.bench and "LAB: GRAVITY COMPENSATION" or (result.grounded and "GROUND ASSIST" or "FLIGHT PROTOTYPE"))
    VSC.FlightRecorder.record(vehicle,body,input,result,definition,dt,now,R.bench and "LAB" or "FLIGHT",R.status)
    -- Automatic, bounded diagnostics make a live failure reviewable without extra controls.
    if VSC.FlightRecorder.mode>0 and now-(R.lastDiagnostics or -10000)>=5000 then R.lastDiagnostics=now;R.logDiagnostics() end
end
local function safeTick()
    local ok,err=pcall(R.tick)
    if not ok then
        local _,vehicle=pilot()
        if vehicle then VSC.FlightRecorder.note(vehicle,0,time(),"API ERROR: "..tostring(err)) end
        R.manualPause=true;R.disarm("API ERROR: SEE LOG")
        if R.lastError~=tostring(err) then print("[VSC] physics disabled: "..tostring(err));R.lastError=tostring(err) end
    end
end
Events.OnServerCommand.Add(R.ack)
function R.endSession()
    R.disarm('SESSION ENDED');R.vehicleId=nil;R.pilotObject=nil;R.vehicleObject=nil
    R.pendingLevel=nil;R.parkingReady=nil;R.manualPause=false;R.gearHeld=false
    R.sequence=0;R.lastAck=-1;R.lastRequest=-10000
end
for _,event in ipairs({'OnGameStart','OnMainMenuEnter','OnDisconnect'})do
    if Events[event]then Events[event].Add(R.endSession)end
end
VSC.CoreEvents.add("OnTick","VSC/Runtime",safeTick)
print("[VSC] prototype loaded; cockpit panel menu; bindings and inversion in native Mod Options")
