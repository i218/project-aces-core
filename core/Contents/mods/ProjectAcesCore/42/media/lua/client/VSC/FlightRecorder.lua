require "VSC/Math"
-- Bounded, local diagnostic CSV independent of the game's noisy rotating DebugLog.
VSC.FlightRecorder={mode=0,intervalMs=1000,maxRows=12000,flushMs=1000}
local D,M=VSC.FlightRecorder,VSC.Math
local function path(slot) return "VSC-flight-"..slot..".log" end
local function terrainProbe(vehicle,body)
    local ok,grid,distance=pcall(function()
        local cell=getCell();if not cell then return "","" end
        local cx,cz=math.floor(body.position.x/8),math.floor(body.position.z/8)
        local cells={}
        for dz=-3,3 do for dx=-3,3 do
            local x,z=(cx+dx)*8+4,(cz+dz)*8+4
            local chunk=cell:getChunkForGridSquare(x,z,0)
            cells[#cells+1]=not chunk and "0" or cell:getGridSquare(x,z,0) and "2" or "1"
        end end
        local person=vehicle:getDriver();local delta=""
        if person then delta=math.sqrt((person:getX()-body.position.x)^2+(person:getY()-body.position.z)^2) end
        return table.concat(cells),delta
    end)
    return ok and grid or "",ok and distance or ""
end
local columns={"timestamp_ms","vehicle_id","mode","status","dt_s","mass_kg","speed_mps","native_speed_kmh","height_m","pitch_deg","vertical_mps","pitch_command","roll_command","yaw_command","throttle","brake","parking","grounded","full_contact","engine_running","stick_authority","alpha_deg","cl","min_lift_speed_kmh","weight_n","force_x_n","force_y_n","force_z_n","torque_x_nm","torque_y_nm","torque_z_nm","gear_contacts","gear_force_y_n","gear_torque_x_nm","gear_age_ms","engine_condition","engine_quality","engine_temperature","world_x","world_y","contact_clear","contact_reason","contact_lowest_m","chunk_present","touching_wheels","full_touching_wheels","nosewheel_touch","sample_kind","velocity_x_mps","velocity_z_mps","local_velocity_x_mps","local_velocity_y_mps","local_velocity_z_mps","q_w","q_x","q_y","q_z","rate_x_rads","rate_y_rads","rate_z_rads","ring_present_mask","physics_frozen_chunks","physics_active","local_authority","authority_kind","ring_required_mask","ring_loaded_mask","chunk_map_x","chunk_map_y","chunk_grid_width","invalid_chunk_ahead","invalid_chunk_behind","freeze_transitions","freeze_total_ms","freeze_change_age_ms","camera_sequence","camera_capture_age_ms","camera_align_age_ms","camera_place_age_ms","camera_third_person","camera_model_x","camera_model_y","camera_model_z","camera_eye_x","camera_eye_y","camera_eye_z","camera_pivot_error_m","camera_eye_distance_m","camera_render_age_ms","camera_model_ndc_x","camera_model_ndc_y","camera_model_ndc_z","camera_model_clip_w","camera_model_in_frustum","camera_draw_frame","afterburner","thrust_n","fuel_units","fuel_fraction","engine_available","water_contact","nosewheel_angle_deg","taxi_target_yaw_rads","wheel_grip","wheel_brake_grip","forecast_chunk_x","forecast_chunk_y","forecast_lead_x_m","forecast_lead_y_m","forecast_budget_kmh","forecast_held","forecast_age_ms","terrain_grid_7x7","pilot_carrier_distance_m","relief_active","relief_centre_m","relief_native_height_m","relief_world_height_m","relief_gradient_x","relief_gradient_z","relief_requested_delta_m","relief_applied_delta_m","relief_clamp_m","relief_sync_age_ms","relief_sync_reason","wheel_relief_m","wheel_clearance_m","wheel_floor_levels","wheel_contact_probes","hull_native_lowest_m","hull_relief_lowest_m","hull_relief_probe_count"}
local reliefColumn
for i,name in ipairs(columns)do if name=="relief_active"then reliefColumn=i;break end end
local inputColumns={"runtime_armed","runtime_paused","input_blocked","input_source","gamepad_ready","gamepad_focus"}
local inputColumn=#columns+1
for _,name in ipairs(inputColumns)do columns[#columns+1]=name end
local holdColumn=#columns+1
for _,name in ipairs({"hold_present","hold_age_ms","hold_massless","hold_native_height_m","hold_native_speed_mps","hold_displacement_m","hold_velocity_error_mps"})do columns[#columns+1]=name end
for _,name in ipairs({'ray_loading_enabled','ray_loading_chunks','ray_loading_leases','ray_loading_cold_chunks'})do columns[#columns+1]=name end
local function appendInput(values)
    local r=VSC.Runtime or {};local g=VSC.Gamepad
    local data=JoypadState and JoypadState.players and JoypadState.players[1]
    local focus=data and data.focus
    local fields={r.armed and 1 or 0,r.manualPause and 1 or 0,r.inputBlocked and 1 or 0,
        r.inputSource or "",g and g.ready and 1 or 0,focus and tostring(focus.Type or "UI") or ""}
    for i,value in ipairs(fields)do values[inputColumn+i-1]=tostring(value):gsub("[\r\n,]"," ")end
end
local function prior(slot)
    local reader=getFileReader(path(slot),false)
    if not reader then return -1 end
    local line=reader:readLine();reader:close()
    return tonumber(line and string.match(line,"^#run=(%d+)")) or -1
end
function D.reset()
    if D.pending and #D.pending>0 then pcall(D.flush) end
    D.slot=nil;D.rows=0;D.written=0;D.pending={};D.nextMs=nil;D.lastActive=nil;D.lastError=nil;D.retryMs=nil;D.lastFlush=nil;D.lastNote=nil;D.lastNoteAt=nil
end
D.reset()
function D.configure(mode)
    if mode~=1 and mode~=2 then mode=0 end
    if D.mode~=mode then
        D.reset() -- Flush the previous mode once; files are never deleted on disable.
        D.mode=mode;D.intervalMs=mode==2 and 50 or 1000
    end
    local setter=VSCSetAircraftTelemetryEnabled
    local enabled=mode>0
    if setter and (D.bridgeSetter~=setter or D.bridgeEnabled~=enabled) then
        local ok=pcall(setter,enabled)
        if ok then D.bridgeSetter=setter;D.bridgeEnabled=enabled end
    end
end
function D.envelope(body,definition,result)
    local f=definition.flight
    -- Best-case horizontal lift at maximum CL; advisory bound, not a calibrated Vr.
    local maximum=f.maxLift+(result and result.lefEffects and result.lefEffects.maxLift or 0)+(result and result.flaperonEffects and result.flaperonEffects.maxLift or 0)
    local minimum=math.sqrt(2*body.mass*definition.physics.gravity/(f.density*f.area*maximum))
    local g=definition.ground
    local stick=body.grounded and g and M.clamp((M.length(body.velocity)-g.stickStartSpeed)/g.stickBlendSpeed,0,1) or 1
    return minimum*3.6/(f.airSpeedScale or 1),stick
end
local function nativeNumber(vehicle,name)
    local ok,value=pcall(function() return vehicle[name](vehicle) end)
    return ok and M.number(value) or ""
end
function D.flush()
    if not D.pending or #D.pending==0 then return true end
    local opened,writer=pcall(getFileWriter,path(D.slot),true,D.written>0)
    if not opened or not writer then return false,"writer unavailable: "..path(D.slot) end
    local text=(D.written==0 and ("#run="..string.format("%.0f",D.started).."\n"..table.concat(columns,",").."\n") or "")..table.concat(D.pending)
    local ok,err=pcall(function() writer:write(text) end)
    local closed,closeError=pcall(function() writer:close() end)
    -- Never retry an ambiguously partial write and duplicate frames. IO stays diagnostic only.
    D.pending={}
    if not ok then return false,tostring(err) end
    if not closed then return false,tostring(closeError) end
    D.written=D.rows
    return true
end
local function write(values,now)
    if D.slot==nil then D.slot=prior(0)<=prior(1) and 0 or 1;D.started=now end
    if D.rows>=D.maxRows then
        local ok,err=D.flush();if not ok then return false,err end
        D.slot=1-D.slot;D.rows=0;D.written=0;D.started=now
    end
    D.rows=D.rows+1;D.pending[#D.pending+1]=table.concat(values,",").."\n"
    if D.written==0 or not D.lastFlush or now-D.lastFlush>=D.flushMs or #D.pending>=20 then
        D.lastFlush=now;return D.flush()
    end
    return true
end
local function appendBridge(values,fn,vehicle,count)
    local fields={}
    if fn then
        local ok,text=pcall(fn,vehicle)
        if ok and type(text)=="string" and #text<=4096 then
            for value in string.gmatch(text.."|","(.-)|") do fields[#fields+1]=value end
        end
    end
    for i=1,count do values[#values+1]=fields[i] or "" end
end
local function appendDiagnostics(values,vehicle)
    appendBridge(values,VSCAircraftStreamingTelemetry,vehicle,14)
    appendBridge(values,VSCAircraftCameraTelemetry,vehicle,20)
end
-- Diagnostic-only samples of the CURRENT hull against the aircraft-local terrain
-- datum. A swept/cached contact AABB is not a ground-clearance measurement.
function D.surfaceProbe(vehicle,body,record)
    local native,relief,count=nil,nil,0
    for index,box in ipairs(record and record.boxes or {}) do
        if index>8 then break end -- at most 64 terrain samples per emitted CSV row
        local q=M.multiply(body.orientation,box.rotation or M.q())
        local centre=M.add(body.position,M.rotate(body.orientation,box.center))
        for x=-1,1,2 do for y=-1,1,2 do for z=-1,1,2 do
            local p=M.add(centre,M.rotate(q,M.v(x*box.half.x,y*box.half.y,z*box.half.z)))
            native=math.min(native or math.huge,p.y)
            if VSCAircraftReliefOffset then
                local ok,offset=pcall(VSCAircraftReliefOffset,vehicle,p.x,p.z)
                offset=ok and M.number(offset) or nil
                if offset then relief=math.min(relief or math.huge,p.y-offset);count=count+1 end
            end
        end end end
    end
    return native or "",relief or "",count
end
local function probeValues(survey,key)
    local out={}
    for i=1,survey and survey.total or 0 do
        local value=survey[key] and survey[key][i]
        out[i]=type(value)=="number" and string.format("%.6f",value) or value==true and "1" or value==false and "0" or ""
    end
    return table.concat(out,":")
end
-- Record pauses too, rather than silently leaving a gap that resembles lost telemetry.
function D.captureNote(vehicle,dt,now,status)
    if D.mode==0 then return end
    if D.retryMs and now<D.retryMs then return end
    if D.lastNote==status and now-(D.lastNoteAt or 0)<1000 then return end
    D.lastNote=status;D.lastNoteAt=now
    local values={};for i=1,#columns do values[i]="" end
    values[1]=string.format("%.0f",now);values[2]=tostring(vehicle:getId());values[4]=status
    values[5]=tostring(dt);values[48]="PAUSE"
    -- Loading waits must retain observations of actual motion, not a blank gap.
    -- Read only: never run a solver or a position/velocity setter for telemetry.
    if vehicle.getLinearVelocity and vehicle.getWorldPos and Vector3f then pcall(function()
        local temp=Vector3f.new();local velocity=vehicle:getLinearVelocity(temp)
        values[7]=tostring(math.sqrt(velocity:x()^2+velocity:y()^2+velocity:z()^2))
        values[11]=tostring(velocity:y());values[49]=tostring(velocity:x());values[50]=tostring(velocity:z())
        local definition=VSC.Registry and VSC.Registry.get(vehicle)
        local location=vehicle:getWorldPos(0,0,0,temp)
        values[39]=tostring(location:x());values[40]=tostring(location:y())
        if definition and definition.physics then values[9]=tostring(location:z()*definition.physics.heightScale) end
    end)end
    -- Bridge fields start after the 14 core diagnostic fields.
    local extra={};appendDiagnostics(extra,vehicle)
    for i=1,#extra do values[61+i]=extra[i] end
    local terrain={};appendBridge(terrain,VSCAircraftReliefTelemetry,vehicle,11)
    for i=1,#terrain do values[reliefColumn+i-1]=terrain[i] end
    appendInput(values)
    local hold={};appendBridge(hold,VSCAircraftHoldTelemetry,vehicle,7)
    for i=1,#hold do values[holdColumn+i-1]=hold[i] end
    local ok,err=write(values,now);if not ok then D.retryMs=now+30000;D.lastError=tostring(err) end
end
function D.capture(vehicle,body,input,result,definition,dt,now,mode,status)
    if D.mode==0 then return end
    if D.retryMs and now<D.retryMs and D.retryMs-now<=30000 then return end
    if D.pending and #D.pending>0 and D.lastFlush and now-D.lastFlush>=D.flushMs then
        D.lastFlush=now;local ok,err=D.flush();if not ok then D.retryMs=now+30000;return false,err end
    end
    if D.nextMs and now<D.nextMs and D.nextMs-now<=D.intervalMs then return end
    local active=M.length(body.velocity)>1 or math.abs(input.throttle or 0)>.001
        or math.abs(input.pitch or 0)>.01 or math.abs(input.roll or 0)>.01 or math.abs(input.yaw or 0)>.01
    if active then D.lastActive=now end
    if not active and (not D.lastActive or now-D.lastActive>5000) then return end
    local minimum,stick=D.envelope(body,definition,result)
    local forward=M.rotate(body.orientation,M.v(0,0,1))
    local pitch=math.deg(math.asin(M.clamp(forward.y,-1,1)))
    local gear=VSC.GearAdapter and VSC.GearAdapter.records[vehicle:getId()]
    local age=gear and gear.vehicle==vehicle and gear.at and now-gear.at or nil
    local support=age and age>=0 and age<=200 and gear.result or nil
    local function flag(value) return value and 1 or 0 end
    local engine=vehicle.getPartById and vehicle:getPartById("Engine")
    local condition=engine and nativeNumber(engine,"getCondition") or ""
    local temperature=engine and engine.getModData and M.number(engine:getModData().temperature) or ""
    local contacts=VSC.ContactAdapter and VSC.ContactAdapter.records[vehicle]
    local chunk=""
    if getCell then
        local ok,present=pcall(function() return getCell():getChunkForGridSquare(math.floor(body.position.x),math.floor(body.position.z),0)~=nil end)
        if ok then chunk=flag(present) end
    end
    local presentMask=""
    if getCell then
        local ok,value=pcall(function()
            local cell=getCell();local mask=0
            local x,z=math.floor(body.position.x/8)*8,math.floor(body.position.z/8)*8
            for dz=-1,1 do for dx=-1,1 do
                if cell:getChunkForGridSquare(x+dx*8,z+dz*8,0) then mask=mask+2^((dz+1)*3+dx+1) end
            end end
            return mask
        end)
        if ok then presentMask=value end
    end
    local localVelocity=M.rotate(M.conjugate(body.orientation),body.velocity)
    local rates=body.rates or M.v()
    local v={now,vehicle:getId(),mode,status,dt,body.mass,M.length(body.velocity),nativeNumber(vehicle,"getCurrentSpeedKmHour"),
        body.position.y,pitch,body.velocity.y,input.pitch or 0,input.roll or 0,input.yaw or 0,input.throttle or 0,
        flag(input.brake),flag(input.parking),flag(body.grounded),flag(body.fullContact),flag(vehicle:isEngineRunning()),
        stick,math.deg(result.alpha or 0),result.liftCoefficient or 0,minimum,body.mass*definition.physics.gravity,
        result.force.x,result.force.y,result.force.z,result.torque.x,result.torque.y,result.torque.z,
        support and support.contacts or "",support and support.force.y or "",support and support.torque.x or "",age or "",condition,nativeNumber(vehicle,"getEngineQuality"),temperature,body.position.x,body.position.z,
        contacts and flag(contacts.clear) or "",contacts and contacts.reason or "",
        contacts and contacts.sample and contacts.sample.bounds.ymin or "",chunk,
        body.wheelContact and body.wheelContact.count or "",body.wheelContact and body.wheelContact.fullCount or "",
        body.wheelContact and flag(body.wheelContact.steering) or "",
        "SAMPLE",body.velocity.x,body.velocity.z,localVelocity.x,localVelocity.y,localVelocity.z,
        body.orientation.w,body.orientation.x,body.orientation.y,body.orientation.z,rates.x,rates.y,rates.z,presentMask}
    appendDiagnostics(v,vehicle)
    v[#v+1]=input.afterburner or 0;v[#v+1]=result.thrustN or 0
    local fuel,capacity="","";local p=definition.mass and definition.mass.nativeFuelPart and vehicle.getPartById and vehicle:getPartById(definition.mass.nativeFuelPart)
    if p then fuel=nativeNumber(p,"getContainerContentAmount");capacity=nativeNumber(p,"getContainerCapacity") end
    v[#v+1]=fuel;v[#v+1]=type(fuel)=="number" and type(capacity)=="number" and capacity>0 and fuel/capacity or ""
    v[#v+1]=flag(input.engineAvailable==true)
    local water=VSC.WaterAdapter and VSC.WaterAdapter.records[vehicle];v[#v+1]=flag(water and water.contact==true)
    v[#v+1]=result.grounded and math.deg(result.steering or 0) or ""
    v[#v+1]=result.grounded and result.desired and result.desired.y or ""
    v[#v+1]=body.wheelContact and body.wheelContact.grip or ""
    v[#v+1]=body.wheelContact and body.wheelContact.brake or ""
    appendBridge(v,VSCAircraftPredictionTelemetry,vehicle,7)
    local grid,distance=terrainProbe(vehicle,body);v[#v+1]=grid;v[#v+1]=distance
    appendBridge(v,VSCAircraftReliefTelemetry,vehicle,11)
    for _,key in ipairs({"reliefMeters","clearanceMeters","floorLevels","probes"}) do v[#v+1]=probeValues(body.wheelContact,key) end
    local native,relative,count=D.surfaceProbe(vehicle,body,contacts)
    v[#v+1]=native;v[#v+1]=relative;v[#v+1]=count
    appendInput(v)
    appendBridge(v,VSCAircraftHoldTelemetry,vehicle,7)
    appendBridge(v,VSCAircraftRayLoadingTelemetry,vehicle,4)
    for i,value in ipairs(v) do
        if type(value)=="number" then v[i]=string.format("%.6f",value)
        else v[i]=string.gsub(tostring(value),"[\r\n,]"," ") end
    end
    D.nextMs=now+D.intervalMs
    local ok,err=write(v,now)
    if not ok then D.retryMs=now+30000;return false,err end
    D.retryMs=nil
end
function D.record(...)
    if D.mode==0 then return end
    local ok,result,err=pcall(D.capture,...)
    if not ok then err=result elseif result~=false then return end
    if tostring(err)~=D.lastError then
        D.lastError=tostring(err);print("[VSC] flight recorder: "..D.lastError)
    end -- Diagnostics never disarm or change physics on an IO failure.
end
function D.note(...)
    if D.mode==0 then return end
    local ok,err=pcall(D.captureNote,...)
    if not ok then
        if tostring(err)~=D.lastError then D.lastError=tostring(err);print("[VSC] flight recorder pause: "..D.lastError) end
    end
end
Events.OnGameStart.Add(D.reset)

if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function() D.configure(0) end) end
