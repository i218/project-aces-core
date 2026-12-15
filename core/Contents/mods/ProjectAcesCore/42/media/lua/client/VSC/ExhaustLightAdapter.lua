require 'VSC/AircraftScan'
require 'VSC/MotionAdapter'
require 'VSC/NavigationLights'
require 'VSC/EnginePower'
VSC.ExhaustLightAdapter={records={}}
local A,M=VSC.ExhaustLightAdapter,VSC.Math
local function remove(entry)
 if entry and entry.light then entry.cell:removeLamppost(entry.light);entry.light=nil end
end
function A.reset()
 for v,entry in pairs(A.records)do remove(entry);if VSCSetAircraftExhaustLight then VSCSetAircraftExhaustLight(v,0,0,0,0,0)end end
 A.records={};A.at=nil
end
function A.step(v,d,cell,now)
 local spec=d.exhaustLight;local entry=A.records[v]or {};A.records[v]=entry
 local targets=VSC.MotionAdapter.targets(v,now)
 local running=VSC.EnginePower.available(v,d)
 local heat=running and (.25+.55*M.clamp(targets.throttle or 0,0,1)+M.clamp(targets.afterburner or 0,0,1))or 0
 heat=math.floor(heat*10+.5)/10
 local radius=heat>0 and math.floor(3+heat*2)or 0
 local p=spec.point
 if VSCSetAircraftExhaustLight then VSCSetAircraftExhaustLight(v,p.x,p.y,p.z,heat,radius)end
 -- Viewpoint receives the exact model-frame light through Java; retain the native lamp for isometric and Lua-only clients.
 if VSCSetAircraftExhaustLight and Viewpoint and Viewpoint.View and Viewpoint.View.next then
  local ok,nextView=pcall(Viewpoint.View.next)
  if ok and (nextView=='third' or nextView=='isometric')then remove(entry);return end
 end
 local point=heat>0 and VSC.NavigationLights.point(v,d,p,Vector3f.new())
 local x=point and math.floor(point.x);local y=point and math.floor(point.z);local z=point and math.floor(point.y/d.physics.heightScale)
 if not point or not cell:getGridSquare(x,y,z)then remove(entry);return end
 if not entry.light or entry.cell~=cell or entry.x~=x or entry.y~=y or entry.z~=z or entry.heat~=heat then
  local light=IsoLightSource.new(x,y,z,math.min(1,heat),math.min(1,heat*.42),heat*.12,radius)
  cell:addLamppost(light);remove(entry);entry.light=light;entry.cell=cell;entry.x=x;entry.y=y;entry.z=z;entry.heat=heat
 end
end
function A.tick()
 if isServer()or isGamePaused()then return end
 local now=getTimestampMs();if A.at and now>=A.at and now-A.at<100 then return end;A.at=now
 local cell=getCell();if not cell then A.reset();return end
 local seen={}
 for _,v in ipairs(VSC.AircraftScan.list())do
  local d=VSC.Registry.get(v)
  if d and d.exhaustLight and not v:isRemovedFromWorld()then seen[v]=true;A.step(v,d,cell,now)end
 end
 for v,entry in pairs(A.records)do if not seen[v]then remove(entry);if VSCSetAircraftExhaustLight then VSCSetAircraftExhaustLight(v,0,0,0,0,0)end;A.records[v]=nil end end
end
Events.OnTick.Add(function()local ok,err=pcall(A.tick);if not ok and A.error~=tostring(err)then A.error=tostring(err);print('[VSC] exhaust light: '..A.error)end end)
Events.OnGameStart.Add(A.reset)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(A.reset)end
return A
