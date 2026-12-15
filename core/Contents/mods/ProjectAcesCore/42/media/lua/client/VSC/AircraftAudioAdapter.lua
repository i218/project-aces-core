require "VSC/AircraftAudio"
require "VSC/AircraftSystems"
require "VSC/AircraftScan"
require "VSC/AvionicsAdapter"
require "VSC/MotionAdapter"
require "VSC/Settings"
VSC.AircraftAudioAdapter={records={},failures={},limit=12}
local S,A,M=VSC.AircraftAudioAdapter,VSC.AircraftAudio,VSC.Math
function S.remove(v)
 local r=S.records[v];if not r then return end
 r.emitter:stopAll();r.emitter:tick();r.world:returnOwnershipOfEmitter(r.emitter);S.records[v]=nil
end
function S.reset()
 for v in pairs(S.records)do S.remove(v)end
 S.failures={};S.at=nil;S.cell=nil
end
-- On a multiplayer client the jniTransform behind getWorldPos (and so the avionics
-- snapshot position) is not refreshed for vehicles simulated by another player;
-- only the networked native coordinates keep moving. Use those for such aircraft.
function S.position(v,d,snapshot)
 local remote=isClient and isClient() and v.isLocalPhysicSim and not v:isLocalPhysicSim()
 if remote or not (snapshot and snapshot.position) then
  return {x=v:getX(),y=v:getZ()*d.physics.heightScale,z=v:getY()}
 end
 return snapshot.position
end
function S.input(v,d,now,player)
 local snapshot=VSC.AvionicsAdapter.get(v)
 local targets=VSC.MotionAdapter.targets(v,now)
 local part=d.canopy and v:getPartById(d.canopy.doorPart)
 local door=part and part:getDoor()
 local open=d.canopy and (not part or not part:getInventoryItem() or door and door:isOpen()) or false
 local speed=snapshot and snapshot.modelAirspeedMps or math.abs(v:getCurrentSpeedKmHour())/3.6
 local alpha=snapshot and snapshot.alphaRad
 local stall=snapshot and snapshot.stallAngleRad or d.flight.stallAngle
 return {running=v:isEngineRunning(),starting=v:isStarting(),throttle=targets.throttle or 0,afterburner=targets.afterburner or 0,
  speed=speed,cockpit=VSC.CockpitView.active(v),open=open,
  canopyPosition=part and part:getInventoryItem() and VSC.MotionAdapter.canopyPosition and VSC.MotionAdapter.canopyPosition(v) or nil,
  buffet=snapshot and not snapshot.grounded and alpha and math.abs(alpha)>stall*.85 or false,
  gear=VSC.RetractableGear.position(v,d),grounded=snapshot and snapshot.grounded,
  sink=snapshot and snapshot.verticalSpeedMps or 0,
  position=S.position(v,d,snapshot),
  own=player and player:getVehicle()==v}
end
function S.layer(r,key,name,volume,pitch,localSound)
 local channel=r.channels[key]
 if not name or volume<.001 then
  if channel then r.emitter:stopSound(channel);r.channels[key]=nil end
  if r.pitches then r.pitches[key]=nil end
  return
 end
 if not channel or not r.emitter:isPlaying(channel) then
  channel=r.emitter:playSound(name);r.channels[key]=channel
  if r.pitches then r.pitches[key]=nil end
 end
 if channel and channel~=0 then
  r.emitter:set3D(channel,not localSound);r.emitter:setVolume(channel,volume)
  r.pitches=r.pitches or {}
  local before=r.pitches[key]
  -- Native default is 1. Avoid redundant calls (42.22 logs each instance update).
  -- A .001 change is under two musical cents; smooth spool changes remain audible.
  if (before==nil and math.abs(pitch-1)>=.001) or (before~=nil and math.abs(pitch-before)>=.001) then
   if VSCSetAircraftSoundPitch then VSCSetAircraftSoundPitch(r.emitter,channel,pitch)
   else r.emitter:setPitch(channel,pitch) end
   r.pitches[key]=pitch
  end
 end
end
function S.effect(r,name,volume,localSound)
 if not name then return end
 local id=r.emitter:playSound(name)
 if id and id~=0 then r.emitter:set3D(id,not localSound);r.emitter:setVolume(id,volume) end
 return id
end
function S.update(v,d,config,input,dt,player,listenerAltitude)
 local r=S.records[v]
 if not r then
  local world=getWorld();local emitter=world:getFreeEmitter();world:takeOwnershipOfEmitter(emitter)
  r={world=world,emitter=emitter,channels={}};S.records[v]=r
 end
 -- PZ's listener follows the native player floor; aircraft altitude is separate.
 -- Preserve relative height without moving the global listener or the Viewpoint camera.
 r.emitter:setPos(input.position.x,input.position.z,player:getZ()+(input.position.y-listenerAltitude)/d.physics.heightScale)
 local mix=A.mix(r.mix,input,dt);r.mix=mix
 local levels=VSC.Settings.audioLevels();local previous=r.previous
 for _,key in ipairs({'idleExt','militaryExt','afterburnerExt','idleInt','militaryInt','afterburnerInt','whine','airflow','buffet'})do
  local gain=(key=='airflow' or key=='buffet') and levels.wind or levels.engine*.9
  S.layer(r,key,config[key],mix[key]*gain,(key=='airflow' or key=='buffet') and 1 or mix.pitch,input.own)
 end
 local effects=levels.effects*(input.cockpit and not input.open and .45 or 1)
 local moving=previous and math.abs(input.gear-previous.gear)>.0001 or false
 S.layer(r,'gearTransit',config.gearTransit,moving and effects*.5 or 0,1,input.own)
 if previous then
  if input.starting and not previous.starting then r.starter=S.effect(r,config.start,levels.engine*.54,input.own) end
  if previous.starting and not input.starting and r.starter then r.emitter:stopSound(r.starter);r.starter=nil end
  if previous.running and not input.running then S.effect(r,config.shutdown,levels.engine*.405,input.own) end
  if moving and not r.gearMoving then S.effect(r,config.gearOpen,effects*.6,input.own) end
  if not moving and r.gearMoving and (input.gear<.005 or input.gear>.995) then S.effect(r,config.gearLock,effects*.7,input.own) end
  if input.grounded and not previous.grounded and previous.sink<-.4 then S.effect(r,config.touchdown,effects*M.clamp(-previous.sink/4,.15,1),input.own) end
 end
 local current=VSC.Math.number(input.canopyPosition);local before=previous and VSC.Math.number(previous.canopyPosition)
 local canopyMoving=current~=nil and before~=nil and math.abs(current-before)>.0001 or false
 local canopyGain=M.clamp(VSC.Math.number(config.canopyVolume) or .2,0,.25)
 local direction=canopyMoving and (current>before and 1 or -1) or 0
 -- Reversing the actuator starts a new short motor cycle, never the remainder
 -- of the opening recording while the door is already closing.
 if direction~=0 and r.canopyDirection and direction~=r.canopyDirection and r.channels.canopy then
  r.emitter:stopSound(r.channels.canopy);r.channels.canopy=nil
 end
 S.layer(r,'canopy',config.canopy,canopyMoving and effects*canopyGain or 0,1,input.own)
 r.canopyDirection=direction~=0 and direction or nil
 if r.canopyMoving and not canopyMoving and current and current<=.001 and not input.open then S.effect(r,config.canopyLock,effects*canopyGain,input.own) end
 r.canopyMoving=canopyMoving
 r.gearMoving=moving;r.previous=input;r.emitter:tick()
end
function S.tick()
 local now=getTimestampMs();if S.at and now>=S.at and now-S.at<50 then return end
 local dt=S.at and M.clamp((now-S.at)/1000,0,.1) or .05;S.at=now
 local cell=getCell();local player=getPlayer()
 if not cell or not player then S.reset();return end
 if S.cell and S.cell~=cell then S.reset();S.at=now end;S.cell=cell
 if isGamePaused() then
  for _,r in pairs(S.records)do r.emitter:stopAll();r.channels={};r.pitches={};r.emitter:tick() end
  return
 end
 local own=player:getVehicle();local ownSnapshot=own and VSC.AvionicsAdapter.get(own)
 local listenerAltitude=ownSnapshot and ownSnapshot.altitudeM or player:getZ()*2.44949
 local candidates={}
 for _,v in ipairs(VSC.AircraftScan.list())do
  local profile=VSC.AircraftSystems.get(v);local config=profile and profile.audio;local d=VSC.Registry.get(v)
  if config and d and not v:isRemovedFromWorld() then
   local p=S.position(v,d,VSC.AvionicsAdapter.get(v))
   local distance=(p.x-player:getX())^2+(p.z-player:getY())^2+(p.y-listenerAltitude)^2
   if v==own or distance<(config.range or 350)^2 then candidates[#candidates+1]={v=v,d=d,config=config,distance=v==own and -1 or distance} end
  end
 end
 table.sort(candidates,function(a,b)return a.distance<b.distance end)
 local seen={}
 for i=1,math.min(#candidates,S.limit)do
  local c=candidates[i];local v=c.v;seen[v]=true
  local failure=S.failures[v]
  if not failure or now<failure.at or now-failure.at>=5000 then
   local ok,err=pcall(function()S.update(v,c.d,c.config,S.input(v,c.d,now,player),dt,player,listenerAltitude)end)
   if not ok then
    S.remove(v);if not failure or failure.message~=tostring(err) then print('[VSC] aircraft audio: '..tostring(err)) end
    S.failures[v]={at=now,message=tostring(err)}
   else S.failures[v]=nil end
  end
 end
 for v in pairs(S.records)do if not seen[v] then S.remove(v)end end
 for v in pairs(S.failures)do if not seen[v] then S.failures[v]=nil end end
end
Events.OnTick.Add(S.tick)
Events.OnGameStart.Add(S.reset)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(S.reset)end
return S
