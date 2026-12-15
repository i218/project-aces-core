require 'VSC/Math'
-- Read-only server snapshots for cockpit displays; never accept client conditions/ammunition.
VSC.CockpitState={received=setmetatable({},{__mode='k'}),sent=setmetatable({},{__mode='k'}),sequence=0}
local S,M=VSC.CockpitState,VSC.Math
function S.get(v)
 if not isClient()or not v then return end
 local p=getPlayer();local record=S.received[v];local now=getTimestampMs()
 if not p or p:isDead()or p:getVehicle()~=v or v:getDriver()~=p or v:isRemovedFromWorld()then S.received[v]=nil;return end
 if record and now>=record.at and now-record.at<=2500 then return record end
end
function S.count(v,kind)
 local record=S.get(v);return record and record.counts[kind]
end
function S.capture(v)
 local counts={};local cannon=VSC.Cannon;local c=cannon and cannon.config(v)
 counts.gun=c and cannon.ammunition(v,c)or 0
 local missiles=VSC.Missiles
 for _,mode in ipairs(missiles and missiles.modes or {})do local config=missiles and missiles.config(v,mode);counts[mode]=config and #missiles.loaded(v,config)or 0 end
 local bombs=VSC.Bombs;local config=bombs and bombs.config(v)
 for _,kind in ipairs(config and config.order or {})do counts[kind]=#bombs.loaded(v,config,kind)end
 local flares=VSC.Countermeasures and VSC.Countermeasures.service(v);counts.flares=flares and flares.count(v)or 0
 local parts={}
 for i=0,math.min(v:getPartCount(),512)-1 do local p=v:getPartByIndex(i)
  parts[p:getId()]={condition=math.max(-1,math.min(100,p:getCondition())),installed=p:getTable('install')==nil or p:getInventoryItem()~=nil}
 end
 return {id=v:getId(),counts=counts,parts=parts}
end
local function number(n,max)return M.finite(n)and n>=0 and n<=max and n==math.floor(n)end
function S.receive(args)
 if not isClient()or type(args)~='table'or not number(args.sequence,9007199254740991)or type(args.counts)~='table'or type(args.parts)~='table'then return false end
 local p=getPlayer();local v=p and p:getVehicle()
 if not v or p:isDead()or v:getDriver()~=p or v:getId()~=args.id then return false end
 local previous=S.received[v];if previous and args.sequence<=previous.sequence then return false end
 local counts,parts={},{};local n=0
 for kind,value in pairs(args.counts)do n=n+1;if n>64 or type(kind)~='string'or #kind>100 or not number(value,1000000)then return false end;counts[kind]=value end
 n=0
 for id,part in pairs(args.parts)do
  n=n+1;if n>512 or type(id)~='string'or #id>100 or type(part)~='table'or (part.condition~=-1 and not number(part.condition,100))or type(part.installed)~='boolean'then return false end
  parts[id]={condition=part.condition,installed=part.installed}
 end
 S.received[v]={at=getTimestampMs(),sequence=args.sequence,counts=counts,parts=parts};return true
end
local function same(a,b)
 for _,key in ipairs({'counts','parts'})do
  for id,value in pairs(a[key])do
   local old=b[key][id]
   if key=='counts'then if old~=value then return false end
   elseif not old or old.condition~=value.condition or old.installed~=value.installed then return false end
  end
  for id in pairs(b[key])do if a[key][id]==nil then return false end end
 end
 return true
end
function S.tick()
 if not isServer()then return end
 local now=getTimestampMs();if S.next and now>=S.next-200 and now<S.next then return end;S.next=now+200
 local players=getOnlinePlayers();if not players then return end
 for i=0,players:size()-1 do local p=players:get(i);local v=p:getVehicle()
  if v and not p:isDead()and not v:isRemovedFromWorld()and v:getDriver()==p and VSC.Registry.get(v)then
   local packet=S.capture(v);local old=S.sent[p]
   if not old or old.vehicle~=v or now<old.at or now-old.at>=1000 or not same(packet,old.packet)then
    S.sequence=S.sequence+1;packet.sequence=S.sequence
    sendServerCommand(p,'VSCCockpit','state',packet);S.sent[p]={vehicle=v,packet=packet,at=now}
   end
  else S.sent[p]=nil end
 end
end
function S.reset()S.received=setmetatable({},{__mode='k'});S.sent=setmetatable({},{__mode='k'});S.sequence=0;S.next=nil end
Events.OnServerCommand.Add(function(module,command,args)if module=='VSCCockpit'and command=='state'then S.receive(args)end end)
for _,name in ipairs({'OnGameStart','OnServerStarted','OnDisconnect','OnMainMenuEnter'})do if Events[name]then Events[name].Add(S.reset)end end
return S
