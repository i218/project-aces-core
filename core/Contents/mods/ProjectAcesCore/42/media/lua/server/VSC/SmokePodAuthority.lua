require 'VSC/SmokePods'
require 'VSC/AircraftIndex'
if isClient()then return end
local S=VSC.SmokePods
local requests=setmetatable({},{__mode='k'})
Events.OnClientCommand.Add(function(module,command,player,args)
 if module~='VSC'or command~='displaySmoke'or type(args)~='table'or type(args.on)~='boolean'then return end
 local v=player and player:getVehicle();if not v or v:getId()~=args.vehicleId then return end
 local now=getTimestampMs();local last=requests[v]
 if last and now>=last and now-last<200 then return end
 requests[v]=now;S.set(player,args.on)
end)
local at
Events.OnTick.Add(function()
 local now=getTimestampMs();local dt=at and (now-at)/1000 or 0;at=now
 if isGamePaused()or dt<=0 or dt>.5 then return end
 for _,v in ipairs(VSC.AircraftScan.list())do local c=S.config(v);if c then S.burn(v,c,dt)end end
end)
local function reset()at=nil;requests=setmetatable({},{__mode='k'});S.owners=setmetatable({},{__mode='k'})end
Events.OnGameStart.Add(reset)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(reset)end
