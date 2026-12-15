require "VSC/ModelVisibility"
require "VSC/AircraftSystems"
require "VSC/AircraftScan"
VSC.CockpitLighting={records=setmetatable({},{__mode='k'}),nextScan=0}
local L=VSC.CockpitLighting
function L.update()
 local now=getTimestampMs();if now<L.nextScan and L.nextScan-now<=100 then return end;L.nextScan=now+100
 local cell=getCell();if not cell then return end
 local seen={}
 for _,v in ipairs(VSC.AircraftScan.list())do
  local systems=VSC.AircraftSystems.get(v);local cfg=systems and systems.lighting
  if cfg then
   seen[v]=true;local mode=cfg.mode(v);local previous=L.records[v]
   if not previous or previous.mode~=mode then
    for _,entry in ipairs(cfg.parts)do local part=v:getPartById(entry.id);if part then VSC.ModelVisibility.all(part,mode==entry.mode)end end
    L.records[v]={mode=mode}
   end
  end
 end
 for v in pairs(L.records)do if not seen[v]then L.records[v]=nil end end
end
Events.OnTick.Add(L.update)
Events.OnGameStart.Add(function()L.records=setmetatable({},{__mode='k'});L.nextScan=0 end)
return L
