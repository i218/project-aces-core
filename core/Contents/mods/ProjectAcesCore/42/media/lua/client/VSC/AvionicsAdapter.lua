require "VSC/AircraftIndex"
require "VSC/CoreEvents"
require "VSC/Avionics"
require "VSC/EnginePower"
require "VSC/Registry"
require "VSC/PhysicsAdapter"
VSC.AvionicsAdapter={records=setmetatable({},{__mode="k"}),intervalMs=50,errors=setmetatable({},{__mode="k"}),clock=0,clockAvailable=false}
local S,M=VSC.AvionicsAdapter,VSC.Math
local function number(object,name)
    if not object or not object[name] then return nil end
    local ok,value=pcall(object[name],object)
    return ok and M.number(value) or nil
end
local function boolean(object,name)
    if not object or not object[name] then return nil end
    local ok,value=pcall(object[name],object)
    if ok then return value==true end
end
function S.power(vehicle)
    local charge=number(vehicle,"getBatteryCharge")
    local keys=boolean(vehicle,"isKeysInIgnition");local lights=boolean(vehicle,"getHeadlightsOn")
    return {batteryFraction=charge,keysInIgnition=keys,headlightsOn=lights,lightingMode=keys and charge and charge>0 and (lights and 2 or 1) or 0}
end
function S.sensors(vehicle,definition)
    local s=S.power(vehicle)
    s.enginePowerNative=number(vehicle,"getEnginePower");s.engineRunning=boolean(vehicle,"isEngineRunning");s.engineRpm=number(vehicle,"getEngineSpeed")
    local engine=vehicle.getPartById and vehicle:getPartById("Engine")
    if engine then
        s.engineCondition=number(engine,"getCondition")
        local data=engine.getModData and engine:getModData();s.engineTemperature=data and M.number(data.temperature)
    end
    local profile=definition and definition.mass
    if profile and profile.nativeFuelPart and vehicle.getPartById then
        local tank=vehicle:getPartById(profile.nativeFuelPart)
        s.tankInstalled=tank and tank.getInventoryItem and tank:getInventoryItem()~=nil or false
        if s.tankInstalled then
            s.fuelGameUnits=number(tank,"getContainerContentAmount");s.fuelCapacityGameUnits=number(tank,"getContainerCapacity")
            if s.fuelGameUnits and s.fuelCapacityGameUnits and s.fuelCapacityGameUnits>0 then
                s.fuelFraction=M.clamp(s.fuelGameUnits/s.fuelCapacityGameUnits,0,1)
            end
        else s.fuelFraction=0;s.fuelGameUnits=0 end
        if s.fuelFraction and profile.fullInternalFuelKg then s.internalFuelKg=s.fuelFraction*profile.fullInternalFuelKg end
    end
    if definition.fuel then
        local fuel=VSC.Fuel.read(vehicle,definition)
        s.internalFuelKg=fuel.internalKg;s.externalFuelKg=fuel.externalKg;s.totalFuelKg=fuel.totalKg
        s.internalFuelFraction=fuel.internalFraction;s.externalFuelFraction=fuel.externalFraction;s.externalFuelCapacityKg=fuel.externalCapacityKg
        s.fuelFraction=fuel.capacityKg>0 and fuel.totalKg/fuel.capacityKg or 0
    end
    local runtime=VSC.Runtime
    local flap=runtime and runtime.vehicleId==vehicle:getId() and runtime.flaperons
    if flap then s.flaperons={leftRad=flap.leftRad,rightRad=flap.rightRad,mode=flap.mode,landing=flap.landing} end
    if flap and flap.aileronLeftRad~=nil then
        s.ailerons={leftRad=flap.aileronLeftRad,rightRad=flap.aileronRightRad,mode=flap.mode}
    end
    local leading=runtime and runtime.vehicleId==vehicle:getId() and runtime.lef
    if leading then s.lef={positionRad=leading.positionRad,targetRad=leading.targetRad,mode=leading.mode,pressureRatio=leading.pressureRatio} end
    if runtime and runtime.vehicleId==vehicle:getId() and runtime.result then s.stallAngleRad=runtime.result.stallAngle end
    local own=runtime and runtime.vehicleId==vehicle:getId()
    local visual=own and runtime.visual
    if visual then
        s.controls={};for _,key in ipairs({"pitch","roll","yaw","throttle","afterburner","airbrake","brake","parking","landing"}) do s.controls[key]=visual[key] or 0 end
    else s.controls={pitch=0,roll=0,yaw=0,throttle=0,airbrake=0,brake=0,parking=0,landing=0} end
    s.afterburner=s.engineRunning and VSC.EnginePower.fraction(s.controls,definition.flight) or 0
    s.thrustN=s.engineRunning and VSC.EnginePower.thrust(s.controls,definition,definition.mass and definition.mass.emptyKg or 1)*VSC.EngineShield.factor(vehicle,definition) or 0
    if own then s.controls.parking=runtime.parkingBrake and 1 or 0 end
    s.gearSelectedDown=not VSC.RetractableGear or VSC.RetractableGear.down(vehicle,definition)
    s.gearPosition=VSC.RetractableGear and VSC.RetractableGear.position(vehicle,definition) or 1
    s.navigationSelected=vehicle.getPartById and VSC.NavigationLights and VSC.NavigationLights.selected(vehicle,definition) or false
    local climate=getClimateManager and getClimateManager()
    s.humidity=number(climate,"getHumidity")
    return s
end
function S.get(vehicle) local r=vehicle and S.records[vehicle];return r and r.snapshot end
function S.powerMode(vehicle)
    local value=S.get(vehicle)
    return value and value.lightingMode or S.power(vehicle).lightingMode
end
function S.agl(body,definition)
    local cell=getCell and getCell();if not cell or not cell.getChunkForGridSquare then return nil end
    local x,y=math.floor(body.position.x),math.floor(body.position.z)
    local chunk=cell:getChunkForGridSquare(x,y,0)
    if not chunk or not chunk.getMinLevel or not chunk.getMaxLevel then return nil end
    local low,high=M.number(chunk:getMinLevel()),M.number(chunk:getMaxLevel())
    if not low or not high or high-low>64 then return nil end
    local scale=definition.physics.heightScale
    for level=math.min(math.floor(body.position.y/scale),high),low,-1 do
        local square=cell:getGridSquare(x,y,level)
        if square and square:TreatAsSolidFloor() then return math.max(0,body.position.y-level*scale) end
    end
end
local function observe(vehicle,definition,body,at,force)
    local old=S.records[vehicle]
    if not force and old and at>=old.at and at-old.at<S.intervalMs then return old.snapshot end
    if isGamePaused and isGamePaused() then return old and old.snapshot end
    local physicsTime=old and S.clockAvailable and old.clock~=nil
    local dt=old and (physicsTime and S.clock-old.clock or (at-old.at)/1000)
    local previous=old and old.snapshot
    -- Teleports/stream resets are not measured acceleration.
    if old and (dt<=0 or dt>.25 or M.length(M.sub(body.position,old.body.position))>M.length(body.velocity)*math.max(dt,0)+10) then previous=nil end
    local snapshot=VSC.Avionics.calculate(body,definition,previous,dt)
    for key,value in pairs(S.sensors(vehicle,definition)) do snapshot[key]=value end
    snapshot.aglM=S.agl(body,definition);snapshot.timestampMs=at;snapshot.derivativeClock=physicsTime and "physics" or "wall-fallback"
    S.errors[vehicle]=nil
    S.records[vehicle]={at=at,clock=S.clockAvailable and S.clock or nil,body=body,snapshot=snapshot}
    return snapshot
end
function S.observe(vehicle,definition,body,at,force)
    local failure=S.errors[vehicle]
    if failure and at>=failure.at and at<failure.retry then return nil end
    local ok,result=pcall(observe,vehicle,definition,body,at,force)
    if ok then return result end
    S.records[vehicle]=nil
    if not failure or failure.message~=tostring(result) then print("[VSC] avionics: "..tostring(result)) end
    S.errors[vehicle]={at=at,retry=at+5000,message=tostring(result)}
end
function S.update()
    if isGamePaused and isGamePaused() then return end
    local cell=getCell();if not cell then return end
    local time=getGameTime and getGameTime();local step=number(time,"getPhysicsSecondsSinceLastUpdate")
    S.clockAvailable=step~=nil and step>0
    if S.clockAvailable then S.clock=S.clock+step end
    local at=getTimestampMs()
    for _,vehicle in ipairs(VSC.AircraftScan.list(true)) do
        local definition=VSC.Registry.get(vehicle)
        if definition then
            local old=S.records[vehicle]
            local failure=S.errors[vehicle]
            if (not failure or at>=failure.retry or at<failure.at) and (not old or at<old.at or at-old.at>=S.intervalMs) then
                local elapsed=old and (S.clockAvailable and old.clock~=nil and S.clock-old.clock or (at-old.at)/1000)
                local dt=elapsed and M.clamp(elapsed,.001,.1) or .05
                local ok,err=pcall(function() S.observe(vehicle,definition,VSC.Physics.read(vehicle,old and old.body,dt,definition,true),at) end)
                if not ok then
                    S.records[vehicle]=nil
                    if not failure or failure.message~=tostring(err) then print("[VSC] avionics: "..tostring(err)) end
                    S.errors[vehicle]={at=at,retry=at+5000,message=tostring(err)}
                end
            end
        end
    end
end
VSC.CoreEvents.add("OnTick","VSC/AvionicsAdapter",S.update)
Events.OnGameStart.Add(function() S.records=setmetatable({},{__mode="k"});S.errors=setmetatable({},{__mode="k"});S.clock=0;S.clockAvailable=false end)
return S
