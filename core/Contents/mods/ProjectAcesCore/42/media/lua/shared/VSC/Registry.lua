require "VSC/Math"
require "VSC/Mods"
VSC.Registry={vehicles={},spawnScripts={},aircraftScripts={}}

local function isQualifiedScript(script)
    return type(script)=="string" and script:match("^[%w_]+%.[%w_.-]+$")
end

-- Classification for integrations that only need the aircraft's script ID.
function VSC.Registry.registerAircraftScript(script)
    assert(isQualifiedScript(script),"invalid aircraft script")
    VSC.Registry.aircraftScripts[script]=true
end

function VSC.Registry.registerTransport(script)
    assert(isQualifiedScript(script),"invalid transport script")
    VSC.Registry.spawnScripts[script]=true
end
-- Debug compilation tracks every declared loop local, even after its scope ends.
-- Keep each validation function below the installed compiler debug-local limit.
local function validateFlight(d)
    assert(d.physics.origin=="chassis-center","native physics origin must be the chassis centre")
    for _,k in ipairs({"gravity","stepSeconds","impulseGain","heightScale","coupleArm","maxFrameSeconds","maxForcePerKg"}) do
        assert(VSC.Math.finite(d.physics[k]) and d.physics[k]>0,"invalid physics parameter: "..k)
    end
    for _,k in ipairs({"area","density","liftSlope","stallAngle","maxLift","drag","inducedDrag","sideDrag"}) do
        assert(VSC.Math.finite(d.flight[k]) and d.flight[k]>0,"invalid flight parameter: "..k)
    end
    if d.flight.afterburner then
        local a=d.flight.afterburner
        for _,key in ipairs({"maxThrustN","fuelMultiplier","controlRate","detentSeconds"}) do
            assert(VSC.Math.finite(a[key]) and a[key]>0,"invalid afterburner profile: "..key)
        end
        assert(d.flight.maxThrustN and a.maxThrustN>d.flight.maxThrustN and a.fuelMultiplier>=1,"invalid afterburner rating")
    end
    if d.flight.lef then
        local p=d.flight.lef
        for _,key in ipairs({"maxRad","rateRadS","alphaFilterRate","alphaLeadGain","alphaGain","pressureGain","offsetRad","referencePressurePa","servoSeconds","gearRad","minimumSpeed","mainWheelCount","stallGainRad","slopeGain","maxLiftGain","dragGain","meanChordM","maxPitchAcceleration","flowFadeStart","flowFadeEnd","slipFadeStart","slipFadeEnd"}) do
            assert(VSC.Math.finite(p[key]) and p[key]>0,"invalid LEF profile: "..key)
        end
        assert(VSC.Math.finite(p.groundRad) and p.groundRad>=0 and p.groundRad<=p.maxRad and p.gearRad<=p.maxRad,"invalid LEF ground/gear position")
        assert(p.maxRad<=math.pi/3 and p.stallGainRad<.35 and d.flight.stallAngle+p.stallGainRad<math.pi/2,"invalid LEF envelope")
        assert(p.flowFadeEnd>p.flowFadeStart and p.slipFadeEnd>p.slipFadeStart and VSC.Math.finite(p.pitchCoefficient),"invalid LEF flow/moment")
    end
    if d.flight.flaperons then
        local p=d.flight.flaperons
        for _,key in ipairs({"maxDownRad","maxUpRad","rollRad","rateRadS","takeoffRad","landingRad","turnRad","aoaRad","takeoffThrottle","goAroundThrottle","goAroundDelta","minimumSpeed","speedFadeStart","speedFadeEnd","takeoffEndRatio","stallFadeStart","stallFadeEnd","aoaStartRatio","aoaFullRatio","liftGain","maxLiftGain","dragGain"}) do
            assert(VSC.Math.finite(p[key]) and p[key]>0,"invalid flaperon profile: "..key)
        end
        if p.ailerons then
            local a=p.ailerons
            for _,key in ipairs({"maxDownRad","maxUpRad","rollRad","rateRadS","areaShare","commonRatio"}) do
                assert(VSC.Math.finite(a[key]) and a[key]>0,"invalid aileron profile: "..key)
            end
            assert(a.areaShare<1 and a.commonRatio<=1 and a.maxDownRad<=math.pi/3 and a.maxUpRad<=math.pi/3
                and a.rollRad<=a.maxUpRad and a.rollRad<=a.maxDownRad,"invalid aileron range/share")
        end
        assert(p.maxDownRad<=math.pi/3 and p.maxUpRad<=math.pi/3 and p.rollRad<=p.maxDownRad and p.rollRad<=p.maxUpRad,"invalid flaperon travel")
        for _,key in ipairs({"takeoffRad","landingRad","turnRad","aoaRad"}) do assert(p[key]<=p.maxDownRad,"invalid flaperon schedule") end
        assert(p.goAroundThrottle<=1 and p.takeoffThrottle<p.goAroundThrottle and p.goAroundDelta<=1,"invalid flaperon throttle gates")
        assert(p.speedFadeEnd>p.speedFadeStart and p.stallFadeEnd>p.stallFadeStart and p.aoaFullRatio>p.aoaStartRatio,"invalid flaperon fade")
    end
    if d.gear and d.gear.landing then
        local p=d.gear.landing
        for _,k in ipairs({"softSink","referenceMassKg","damageGain","rearmClearance","rearmSeconds","captureHeight"}) do assert(VSC.Math.finite(p[k]) and p[k]>0,"invalid landing damage: "..k) end
        assert(p.rearmClearance<p.captureHeight,"invalid landing capture range")
    end
    if d.ground and d.ground.surfaces then
        assert(d.ground.surfaces.unknown,"missing unknown surface policy")
        for _,p in pairs(d.ground.surfaces) do for _,k in ipairs({"grip","brake"}) do assert(VSC.Math.finite(p[k]) and p[k]>0 and p[k]<=1,"invalid surface factor") end end
    end
    assert(d.flight.stallAngle<math.pi/2,"stall angle must be below 90 degrees")
    if d.flight.postStallDrag~=nil then assert(VSC.Math.finite(d.flight.postStallDrag) and d.flight.postStallDrag>=0,"invalid post-stall drag") end
    if d.flight.stallWarning then
        local p=d.flight.stallWarning
        assert(VSC.Math.finite(p.enterRatio) and VSC.Math.finite(p.exitRatio) and p.enterRatio>p.exitRatio and p.exitRatio>0 and p.enterRatio<=1,"invalid stall hysteresis")
        assert(VSC.Math.finite(p.delaySeconds) and p.delaySeconds>0 and VSC.Math.finite(p.minimumSpeed) and p.minimumSpeed>0,"invalid stall timing/airflow")
        assert(type(p.sound)=="string" and p.sound:match("^[%w_]+$") and VSC.Math.finite(p.repeatMs) and p.repeatMs>=500,"invalid stall sound")
    end
end
local function validateVisuals(d)
    if d.effects then
        local e=d.effects
        for _,key in ipairs({"idleExhaust","humidityStart","humidityFull","alphaStart","alphaFull","loadStart","loadFull","maximumSlip","speedStart","speedFull","fadeRate","pulseRate"}) do
            assert(VSC.Math.finite(e[key]) and e[key]>0,"invalid visual effect profile: "..key)
        end
        assert(e.idleExhaust<=1 and e.humidityFull<=1 and e.humidityFull>e.humidityStart and e.alphaFull>e.alphaStart and e.loadFull>e.loadStart and e.speedFull>e.speedStart,"invalid visual effect ranges")
    end
    for _,g in ipairs(d.motion or {}) do
        if g.modelId then assert(type(g.modelId)=="string" and g.modelId:match("^[A-Za-z][A-Za-z0-9_]*$"),"invalid motion model slot") end
        if g.compression then
            local c=g.compression
            assert(VSC.Math.finite(c.probe) and c.probe>=1 and c.probe<=8 and c.probe%1==0,"invalid suspension probe")
            assert(VSC.Math.finite(c.travel) and c.travel>.001 and c.travel<2,"invalid suspension travel")
            assert(type(c.steps)=="table" and #c.steps>0 and #c.steps<=4,"invalid suspension hierarchy")
            for _,step in ipairs(c.steps) do
                assert(step.kind=="rotate" or step.kind=="translate","invalid suspension transform")
                assert(VSC.Math.finite(step.factor) and VSC.Math.finite(step.offset),"invalid suspension scale")
                assert(VSC.Math.validVector(step.axis) and math.abs(VSC.Math.length(step.axis)-1)<1e-5,"invalid suspension axis")
                if step.kind=="rotate" then assert(VSC.Math.validVector(step.pivot),"invalid suspension hinge") end
            end
        end
        if g.cockpit then
            assert(type(g.cockpit.steps)=="table" and #g.cockpit.steps>0 and #g.cockpit.steps<=4,"invalid cockpit transforms")
            for _,step in ipairs(g.cockpit.steps) do
                assert(step.kind=="rotate" or step.kind=="translate","invalid cockpit transform kind")
                assert(type(step.input)=="string" and VSC.Math.finite(step.factor) and VSC.Math.finite(step.offset),"invalid cockpit channel")
                assert(step.additionalInput==nil or type(step.additionalInput)=="string","invalid additional cockpit channel")
                assert(VSC.Math.validVector(step.axis) and math.abs(VSC.Math.length(step.axis)-1)<1e-5,"invalid cockpit axis")
                if step.kind=="rotate" then assert(VSC.Math.validVector(step.pivot),"invalid cockpit pivot") end
            end
        end
        if g.waterFloat~=nil then assert(type(g.waterFloat)=="boolean","invalid float visibility") end
        if g.wear then assert(type(g.wear.part)=="string" and VSC.Math.finite(g.wear.level) and g.wear.level>=0 and g.wear.level<=9 and g.wear.level%1==0,"invalid canopy wear material") end
        if g.effect then
            if g.effect.frame~=nil then assert(VSC.Math.finite(g.effect.frameCount) and g.effect.frameCount>=2 and g.effect.frameCount<=16 and g.effect.frameCount%1==0 and VSC.Math.finite(g.effect.frame) and g.effect.frame%1==0 and g.effect.frame>=0 and g.effect.frame<g.effect.frameCount,"invalid effect animation frame") end
            if g.effect.travel then assert(VSC.Math.validVector(g.effect.travel),"invalid effect travel") end
            assert(g.effect.kind=="coreFire" or g.effect.kind=="exhaust" or g.effect.kind=="afterburner" or g.effect.kind=="vortex","invalid aircraft effect")
            assert(VSC.Math.finite(g.effect.minimum) and VSC.Math.finite(g.effect.maximum) and g.effect.minimum>0 and g.effect.maximum>g.effect.minimum,"invalid effect band")
        end
        if g.attitude then
            assert(type(g.attitude.steps)=="table" and #g.attitude.steps>0 and #g.attitude.steps<=4,"invalid attitude gimbal")
            for _,step in ipairs(g.attitude.steps) do
                assert(step.input=="roll" or step.input=="pitch","invalid attitude input")
                assert(VSC.Math.finite(step.factor) and VSC.Math.finite(step.offset),"invalid attitude scale")
                assert(VSC.Math.validVector(step.pivot) and VSC.Math.validVector(step.axis) and math.abs(VSC.Math.length(step.axis)-1)<1e-5,"invalid attitude hinge")
            end
        end
        if g.retraction and g.retraction.hideWhenStowed~=nil then
            assert(type(g.retraction.hideWhenStowed)=="boolean","invalid gear visibility condition")
        end
        if g.instrumentLight~=nil then assert(g.instrumentLight==0 or g.instrumentLight==1 or g.instrumentLight==2,"invalid instrument light mode") end
    end
    if d.nozzle then
        local n=d.nozzle
        if n.afterburner~=nil then assert(VSC.Math.finite(n.afterburner) and n.afterburner>=0 and n.afterburner<=1,"invalid afterburner aperture") end
        for _,key in ipairs({"idle","off","full"}) do assert(VSC.Math.finite(n[key]) and n[key]>=0 and n[key]<=1,"invalid nozzle aperture") end
    end
    if d.formationLights then
        local n=d.formationLights
        assert(type(n.statePart)=="string" and type(n.lights)=="table" and #n.lights>0 and #n.lights<=8,"invalid formation lights")
        assert(n.batteryDrainPerMinute==nil or (VSC.Math.finite(n.batteryDrainPerMinute) and n.batteryDrainPerMinute>=0 and n.batteryDrainPerMinute<=.01),"invalid formation battery drain")
        for _,light in ipairs(n.lights) do
            assert(type(light.part)=="string" and type(light.replaceLens)=="boolean","invalid formation lamp")
            assert(type(light.glowTexture)=="string" and #light.glowTexture<=128 and light.glowTexture:match("^VSC_[A-Za-z0-9_]+%.png$"),"invalid formation glow texture")
        end
    end
    if d.navigationLights then
        local n=d.navigationLights
        assert(type(n.statePart)=="string" and type(n.lights)=="table" and #n.lights>0 and #n.lights<=8,"invalid navigation lights")
        assert(n.batteryDrainPerMinute==nil or (VSC.Math.finite(n.batteryDrainPerMinute) and n.batteryDrainPerMinute>=0 and n.batteryDrainPerMinute<=.01),"invalid navigation battery drain")
        for _,light in ipairs(n.lights) do
            assert(light.replaceLens==nil or type(light.replaceLens)=="boolean","invalid navigation lens replacement flag")
            assert(type(light.part)=="string" and VSC.Math.validVector(light.point),"invalid navigation light position")
            assert(VSC.Math.finite(light.radius) and light.radius>=1 and light.radius<=8 and light.radius==math.floor(light.radius),"invalid navigation light radius")
            assert(type(light.glowTexture)=="string" and #light.glowTexture<=128 and light.glowTexture:match("^VSC_[A-Za-z0-9_]+%.png$"),"invalid navigation glow texture")
            assert(type(light.colour)=="table","invalid navigation colour")
            for _,channel in ipairs({"r","g","b"}) do assert(VSC.Math.finite(light.colour[channel]) and light.colour[channel]>=0 and light.colour[channel]<=1,"invalid navigation colour") end
        end
    end
end
local function validateSystems(d)
    if d.flight.takeoffCalibration then
        local t=d.flight.takeoffCalibration
        assert(type(t)=="table","invalid takeoff calibration")
        for _,key in ipairs({"referenceMassKg","rotationAoA","defaultKmh","luaMaxKmh"}) do
            assert(VSC.Math.finite(t[key]) and t[key]>0,"invalid takeoff calibration: "..key)
        end
        assert(t.defaultKmh>=40 and t.defaultKmh<=600 and t.luaMaxKmh>=40 and t.luaMaxKmh<=99,"invalid takeoff speed range")
        assert(t.rotationAoA<=d.flight.stallAngle and d.flight.liftOffset+d.flight.liftSlope*t.rotationAoA>0,"invalid rotation lift")
    end
    if d.flight.airSpeedScale then assert(VSC.Math.finite(d.flight.airSpeedScale) and d.flight.airSpeedScale>0,"invalid aerodynamic speed scale") end
    assert((VSC.Math.finite(d.flight.maxThrustN) and d.flight.maxThrustN>0) or (VSC.Math.finite(d.flight.thrustWeight) and d.flight.thrustWeight>0),"missing engine thrust")
    if d.flight.maxThrustN then assert(VSC.Math.finite(d.flight.maxThrustN) and d.flight.maxThrustN>0,"invalid rated thrust") end
    if d.mass then
        for _,key in ipairs({"emptyKg","fullInternalFuelKg","ratedTakeoffKg"}) do
            assert(VSC.Math.finite(d.mass[key]) and d.mass[key]>0,"invalid mass profile: "..key)
        end
        assert(d.mass.defaultFuelPreset=="full" or d.mass.defaultFuelPreset=="empty","invalid default fuel preset")
        assert(type(d.mass.statePart)=="string" and #d.mass.statePart>0,"missing mass state part")
        if d.mass.nativeFuelPart~=nil then
            assert(type(d.mass.nativeFuelPart)=="string" and #d.mass.nativeFuelPart>0,"invalid native internal fuel part")
        end
    end
    if d.fuel then
        assert(d.mass and d.mass.nativeFuelPart and type(d.fuel.externalParts)=="table" and type(d.fuel.tanks)=="table","invalid fuel profile")
        assert(VSC.Math.finite(d.fuel.densityKgL) and d.fuel.densityKgL>0,"invalid fuel density")
        for _,id in ipairs(d.fuel.externalParts) do assert(type(id)=="string" and #id>0,"invalid external fuel part") end
        for id,tank in pairs(d.fuel.tanks) do assert(type(id)=="string" and VSC.Math.finite(tank.capacityLitres) and tank.capacityLitres>0,"invalid external tank capacity") end
    end
    if d.fuelShield then assert(type(d.fuelShield.part)=="string" and #d.fuelShield.part>0,"invalid fuel casing") end
    if d.retraction then
        assert(type(d.retraction.statePart)=="string" and #d.retraction.statePart>0,"missing gear state part")
        assert(VSC.Math.finite(d.retraction.seconds) and d.retraction.seconds>0,"invalid gear travel time")
        assert(VSC.Math.finite(d.retraction.minimumClearance) and d.retraction.minimumClearance>0,"invalid gear ground lock")
    end
    if d.gear then
        assert(VSC.Math.finite(d.gear.nativeWheelForceLimit) and d.gear.nativeWheelForceLimit>=0,"invalid native gear force limit")
        for _,key in ipairs({"stiffness","compressionDamping","reboundDamping","maxCompression","minimumUp","loadFactor"}) do
            assert(VSC.Math.finite(d.gear[key]) and d.gear[key]>0,"invalid gear profile: "..key)
        end
        assert(d.gear.minimumUp<=1 and type(d.gear.wheels)=="table" and #d.gear.wheels>0,"invalid gear geometry")
        local ids,total={},0
        for _,wheel in ipairs(d.gear.wheels) do
            assert(type(wheel.id)=="string" and not ids[wheel.id] and VSC.Math.validVector(wheel.point),"invalid gear wheel")
            assert(VSC.Math.finite(wheel.loadShare) and wheel.loadShare>0,"invalid wheel load share")
            ids[wheel.id]=true;total=total+wheel.loadShare
        end
        assert(math.abs(total-1)<0.0001,"gear load shares must sum to one")
        if d.ground and d.ground.rest then
            for _,key in ipairs({"springGain","damping","maxAcceleration"}) do
                assert(VSC.Math.finite(d.ground.rest[key]) and d.ground.rest[key]>0,"invalid heavy ground rest: "..key)
            end
        end
    end
end
local function validateControls(d)
    assert(VSC.Math.validVector(d.controls.inertiaPerKg),"invalid inertia")
    assert(VSC.Math.finite(d.flight.liftOffset),"invalid lift offset")
    for _,k in ipairs({"pitchRate","rollRate","yawRate","rateGain","maxAcceleration","referenceSpeed","directGain","passiveDamping"}) do
        assert(VSC.Math.finite(d.controls[k]) and d.controls[k]>0,"invalid control parameter: "..k)
    end
    for _,k in ipairs({"x","y","z"}) do assert(d.controls.inertiaPerKg[k]>0,"nonpositive inertia") end
    if d.ground then
        for _,k in ipairs({"contactTolerance","wheelbase","steeringAngle","fadeSpeed","maxYawRate","yawGain","maxYawAcceleration","stickStartSpeed","stickBlendSpeed","lateralGain","gripAcceleration","brakeGain","brakeAcceleration","reverseSpeed","reverseGain","reverseAcceleration"}) do
            assert(VSC.Math.finite(d.ground[k]) and d.ground[k]>0,"invalid ground parameter: "..k)
        end
        assert(type(d.ground.probes)=="table" and #d.ground.probes>=2,"missing ground probes")
        if d.ground.touchTolerance~=nil then assert(VSC.Math.finite(d.ground.touchTolerance) and d.ground.touchTolerance>=0 and d.ground.touchTolerance<=d.ground.contactTolerance,"invalid touchdown tolerance") end
        if d.ground.steeringProbe~=nil then assert(d.ground.steeringProbe==math.floor(d.ground.steeringProbe) and d.ground.steeringProbe>=1 and d.ground.steeringProbe<=#d.ground.probes,"invalid steering probe") end
        for _,point in ipairs(d.ground.probes) do assert(VSC.Math.validVector(point),"invalid ground probe") end
    end
    if d.contacts then
        local c=d.contacts
        assert(type(c.poolPrefix)=="string" and c.poolPrefix:match("^[%w_]+%.[%w_]+_$"),"invalid contact slot prefix")
        for _,key in ipairs({"poolSize","worldLevels","protrusion","minorHeight","enterMargin","exitMargin","lookAheadSeconds","maxLookAhead","intervalMs","maxSquares"}) do
            assert(VSC.Math.finite(c[key]) and c[key]>0,"invalid contact policy: "..key)
        end
        assert(c.exitMargin<c.enterMargin and c.poolSize==math.floor(c.poolSize) and c.poolSize<=128,"invalid contact margins/slot count")
    end
    if d.walkCollision then
        assert(type(d.walkCollision.boxes)=="table" and #d.walkCollision.boxes>0,"missing walking collision boxes")
        for _,box in ipairs(d.walkCollision.boxes) do
            for _,axis in ipairs({"x","y","z"}) do
                assert(VSC.Math.finite(box[axis.."min"]) and VSC.Math.finite(box[axis.."max"])
                    and box[axis.."min"]<box[axis.."max"],"invalid walking collision box")
            end
        end
    end
end
local function validateWeapons(d)
    for kind,w in pairs(d.weapons) do
      if kind=='bombs' then
        assert(type(w)=='table'and type(w.types)=='table'and type(w.order)=='table'and #w.order>0 and type(w.stations)=='table'and #w.stations>0,'invalid bomb equipment')
        assert(VSC.Math.finite(w.cooldownMs)and w.cooldownMs>=100,'invalid bomb release interval')
        for item,spec in pairs(w.types)do
            assert(type(item)=='string'and type(spec)=='table'and type(spec.label)=='string','invalid bomb type')
            if spec.inert then
                assert(spec.inert==true and not spec.projectile and not spec.cluster and not spec.damage,'invalid inert store')
            else
                assert(type(spec.projectile)=='string','missing bomb carrier')
                for _,key in ipairs({'radius','ejectSpeed','armSeconds','lifeSeconds'})do
                    assert(VSC.Math.finite(spec[key])and spec[key]>0,'invalid bomb parameter: '..key)
                end
                assert(VSC.Math.finite(spec.damage)and (spec.cluster and spec.damage==0 or not spec.cluster and spec.damage>0),'invalid bomb damage')
                if spec.cluster then
                    local c=spec.cluster;assert(type(c)=='table','invalid sensor profile')
                    for _,key in ipairs({'height','radius','delay','damage'})do
                        assert(VSC.Math.finite(c[key])and c[key]>0,'invalid sensor parameter: '..key)
                    end
                    assert(c.height<=128 and c.radius<=30 and c.delay<=10 and c.damage<=200,'unbounded cluster profile')
                    if c.blastRadius then
                        assert(VSC.Math.finite(c.blastRadius)and c.blastRadius>0 and c.blastRadius<=8,'invalid cluster blast radius')
                    else
                        assert(VSC.Math.finite(c.searchRadius)and c.searchRadius>0 and c.searchRadius<=30
                            and VSC.Math.finite(c.hitsPerTarget)and c.hitsPerTarget>=1 and c.hitsPerTarget<=4
                            and c.hitsPerTarget==math.floor(c.hitsPerTarget),'invalid sensor footprint')
                    end
                end
                assert(spec.radius<=30 and spec.lifeSeconds<=3600 and spec.armSeconds<spec.lifeSeconds,'unbounded bomb profile')
                assert(VSC.Math.finite(spec.drag)and spec.drag>=0 and spec.drag<=5,'invalid bomb drag')
                if spec.retardSeconds then
                    assert(VSC.Math.finite(spec.retardSeconds)and spec.retardSeconds>0 and spec.retardSeconds<spec.lifeSeconds
                        and VSC.Math.finite(spec.retardDrag)and spec.retardDrag>=spec.drag and spec.retardDrag<=5,'invalid bomb retarder')
                end
            end
            if spec.group then assert(w.types[spec.group]and not w.types[spec.group].group,'invalid bomb family')end
        end
        local ordered={}
        for _,item in ipairs(w.order)do assert(w.types[item]and not ordered[item],'invalid bomb selector');ordered[item]=true end
        local seen={}
        for _,s in ipairs(w.stations)do
            assert(type(s.part)=='string'and not seen[s.part]and (s.pylon==nil or type(s.pylon)=='string')and (s.side=='left'or s.side=='right'or s.side=='center'),'invalid bomb station')
            assert(type(s.points)=='table','missing bomb release points')
            for item,point in pairs(s.points)do assert(w.types[item]and VSC.Math.validVector(point),'invalid measured bomb release point')end
            seen[s.part]=true
        end
      elseif kind=='missiles' then
        assert(type(w)=='table' and type(w.types)=='table' and type(w.stations)=='table' and #w.stations>0,'invalid missile equipment')
        for _,key in ipairs({'range','lockSeconds','cooldownMs','launchSpeed','dropSeconds','burnSeconds','acceleration','speed','coastDrag','turnRate','lifeSeconds','hitRadius','flareAttraction','damage'})do
            assert(VSC.Math.finite(w[key]) and w[key]>0,'invalid missile parameter: '..key)
        end
        for _,key in ipairs({'acquireCone','seekerCone'})do
            assert(VSC.Math.finite(w[key]) and w[key]>=-1 and w[key]<=1,'invalid missile cone: '..key)
        end
        if w.radar then assert(type(w.radar.part)=='string'and VSC.Math.finite(w.radar.minimum)and w.radar.minimum>=1 and w.radar.minimum<=100,'invalid radar lock equipment')end
        local typeCount=0
        for item,spec in pairs(w.types)do
            assert(type(item)=='string' and #item>0 and type(spec)=='table' and type(spec.projectile)=='string' and #spec.projectile>0,'invalid missile type')
            typeCount=typeCount+1
        end
        assert(typeCount>0,'missing missile types')
        local seen={}
        for _,station in ipairs(w.stations)do
            assert(type(station)=='table' and type(station.part)=='string' and #station.part>0 and not seen[station.part]
                and type(station.pylon)=='string' and #station.pylon>0 and (station.side=='left' or station.side=='right')
                and VSC.Math.validVector(station.point),'invalid missile station')
            seen[station.part]=true
        end
      else
        assert(VSC.Math.validVector(w.position) and VSC.Math.validVector(w.direction)
            and VSC.Math.length(w.direction)>0 and VSC.Math.finite(w.muzzleVelocity) and w.muzzleVelocity>0,"invalid weapon geometry")
        if w.part then
            for _,key in ipairs({'part','item','ammoPart','belt'})do assert(type(w[key])=='string'and #w[key]>0,'invalid cannon equipment: '..key)end
            assert(VSC.Math.finite(w.roundsPerSecond)and w.roundsPerSecond>0 and w.roundsPerSecond<=200,'invalid cannon fire rate')
            assert(VSC.Math.finite(w.lifeSeconds)and w.lifeSeconds>0 and w.lifeSeconds<=10,'invalid cannon lifetime')
        end
      end
    end
end
local function validateSmoke(d)
 local p=d.smokePods;if not p then return end
 assert(type(p.statePart)=='string'and VSC.Math.finite(p.seconds)and p.seconds>0 and p.seconds<=3600,'invalid smoke endurance')
 assert(VSC.Math.finite(p.minimumKmh)and p.minimumKmh>=0 and p.minimumKmh<=500,'invalid smoke airflow')
 assert(type(p.stations)=='table'and #p.stations>0 and #p.stations<=8 and type(p.types)=='table','invalid smoke stations')
 for _,station in ipairs(p.stations)do assert(type(station.part)=='string'and type(station.pylon)=='string'and VSC.Math.validVector(station.point),'invalid smoke outlet')end
 local count=0
 for kind,entry in pairs(p.types)do
  count=count+1;assert(type(kind)=='string'and kind:match('^Base%.')and type(entry.colour)=='table','invalid smoke type')
  for _,k in ipairs({'r','g','b'})do local n=entry.colour[k];assert(VSC.Math.finite(n)and n>=0 and n<=1,'invalid smoke colour')end
 end
 assert(count>0 and count<=16,'invalid smoke type count')
end
function VSC.Registry.register(d)
    assert(type(d)=="table" and type(d.id)=="string" and type(d.script)=="string","invalid vehicle definition")
    assert(not VSC.Registry.vehicles[d.script],"duplicate vehicle script")
    assert(d.physics and d.flight and d.controls and d.weapons,"incomplete vehicle definition")
    if d.engineShield then assert(type(d.engineShield.part)=="string" and d.engineShield.part~="Engine" and VSC.Math.finite(d.engineShield.maxLoss) and d.engineShield.maxLoss>=0 and d.engineShield.maxLoss<=1,"invalid engine shield") end
    for id,rule in pairs(d.partArmour or {})do assert(type(id)=='string'and type(rule.part)=='string'and id~=rule.part,'invalid component armour')end
    if d.canopy and d.canopy.closedLift then assert(VSC.Math.finite(d.canopy.closedLift) and d.canopy.closedLift>=0 and d.canopy.closedLift<=.05,"invalid canopy seat clearance") end
    if d.scriptVersion then local p=d.scriptVersion;assert(type(p.current)=='number'and type(p.minimumSupported)=='number'and p.current>=p.minimumSupported and p.minimumSupported>0 and type(p.recoveryPart)=='string','invalid aircraft script version policy')end
    validateFlight(d)
    validateVisuals(d)
    validateSystems(d)
    validateControls(d)
    validateWeapons(d)
    validateSmoke(d)
    VSC.Registry.registerAircraftScript(d.script)
    VSC.Registry.registerTransport(d.script)
    VSC.Registry.vehicles[d.script]=d
end
function VSC.Registry.get(v) return v and VSC.Registry.vehicles[tostring(v:getScriptName())] end
