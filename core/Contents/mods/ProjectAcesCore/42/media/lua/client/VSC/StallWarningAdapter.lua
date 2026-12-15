require "VSC/CoreEvents"
require "VSC/StallWarning"
require "VSC/Registry"
VSC.StallWarningAdapter={}
local A=VSC.StallWarningAdapter
function A.stop()
    if A.emitter and A.handle then A.emitter:stopSound(A.handle) end
    A.handle=nil;A.emitter=nil;A.state=nil;A.vehicle=nil;A.nextSound=nil
end
function A.tick()
    local r=VSC.Runtime;local player=getPlayer();local vehicle=player and player:getVehicle()
    local d=VSC.Registry.get(vehicle)
    if not r or not r.armed or not d or not d.flight.stallWarning or vehicle:getDriver()~=player or not r.body or r.vehicleId~=vehicle:getId() then A.stop();return end
    if A.vehicle~=vehicle then A.stop();A.vehicle=vehicle end
    A.state=VSC.StallWarning.step(A.state,r.body,d,getGameTime():getPhysicsSecondsSinceLastUpdate(),r.bench)
    if not A.state.active then
        if A.handle and A.emitter then A.emitter:stopSound(A.handle) end
        A.handle=nil;A.nextSound=nil;return
    end
    local now=getTimestampMs();local p=d.flight.stallWarning
    if p.sound and (not A.nextSound or now>=A.nextSound) then
        A.emitter=player:getEmitter()
        if A.emitter and (not A.handle or not A.emitter:isPlaying(A.handle)) then A.handle=A.emitter:playSound(p.sound) end
        A.nextSound=now+p.repeatMs
    end
end
VSC.CoreEvents.add("OnTick","VSC/StallWarningAdapter",function() local ok,err=pcall(A.tick);if not ok then A.stop();if A.error~=tostring(err) then A.error=tostring(err);print("[VSC] stall warning: "..A.error) end end end)
Events.OnGameStart.Add(A.stop)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(A.stop) end
return A
