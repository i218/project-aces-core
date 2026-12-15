require 'ISUI/ISPanel'
require 'VSC/CannonSight'
-- Cosmetic copies only: never damage, consume ammunition or send client hits.
VSC.CannonTrails={shots={},limit=96}
local T,M,B=VSC.CannonTrails,VSC.Math,VSC.Ballistics
function T.add(position,velocity,life)
 if not M.validVector(position)or not M.validVector(velocity)or M.length(velocity)>5000 then return end
 if #T.shots>=T.limit then table.remove(T.shots,1)end
 T.shots[#T.shots+1]={position=M.v(position.x,position.y,position.z),velocity=M.v(velocity.x,velocity.y,velocity.z),age=0,life=math.min(life or 3,3)}
end
function T.reset()T.shots={};T.at=nil end
function T.step()
 local now=getTimestampMs();local dt=T.at and (now-T.at)/1000 or 0;T.at=now
 if isGamePaused()or dt<0 or dt>.25 then T.reset();T.at=now;return end
 for i=#T.shots,1,-1 do
  local hit,expired=B.advance(T.shots[i],dt,function(a,b,shot)
   local contact=VSC.CannonWorld.trace(a,b,shot)
   -- Visual flight continues beyond loaded terrain. Authoritative rounds still
   -- stop there and cannot damage objects in an unknown chunk.
   if contact and contact.blocked and contact.reason=='unloaded' then return end
   return contact
  end)
  if hit or expired then table.remove(T.shots,i)end
 end
end
function T.receive(module,command,args)
 if module~='VSCCannon'or command~='tracer'or type(args)~='table'then return end
 local p,v=args.position,args.velocity
 if type(p)=='table'and type(v)=='table'then T.add(p,v,3)end
end
local Panel=ISPanel:derive('VSCCannonTrails')
function Panel:onMouseDown()return false end
function Panel:onMouseUp()return false end
function Panel:onMouseMove()return false end
function Panel:onMouseWheel()return false end
function Panel:onRightMouseDown()return false end
function Panel:onRightMouseUp()return false end
function Panel:prerender()end
function T.project(player,point,iso)
 local n=player:getPlayerNum();local l,t=getPlayerScreenLeft(n),getPlayerScreenTop(n)
 if iso then return isoToScreenX(n,point.x,point.z,point.y/B.scale),isoToScreenY(n,point.x,point.z,point.y/B.scale)end
 local project=VSCProjectCannonTracerPoint or VSCProjectCannonPoint
 if not project then return end
 local v=player:getVehicle();if not v then return end
 local value=project(v,point.x,point.y,point.z)
 if type(value)~='string'then return end
 local a,b=value:match('^([^|]+)|([^|]+)$');a=tonumber(a);b=tonumber(b)
 if a and b then return l+(a+1)*getPlayerScreenWidth(n)/2,t+(1-b)*getPlayerScreenHeight(n)/2 end
end
function Panel:render()
 local player=getPlayer();if not player or isGamePaused()then if VSCSetCannonTracers then VSCSetCannonTracers('')end;return end
 local iso=VSC.CannonSight.isometric();local n=player:getPlayerNum()
 if not iso and VSCSetCannonTracers then
  local rows={}
  for _,shot in ipairs(T.shots)do
   local p=shot.position;local tail=M.sub(p,M.scale(M.unit(shot.velocity),math.min(22,shot.age*M.length(shot.velocity))))
   rows[#rows+1]=table.concat({p.x,p.y,p.z,tail.x,tail.y,tail.z},',')
  end
  if VSCSetCannonTracers(table.concat(rows,';'))then return end
 elseif VSCSetCannonTracers then VSCSetCannonTracers('')end
 local l,t=getPlayerScreenLeft(n),getPlayerScreenTop(n);local w,h=getPlayerScreenWidth(n),getPlayerScreenHeight(n)
 self:setWidth(getCore():getScreenWidth());self:setHeight(getCore():getScreenHeight())
 self:setStencilRect(l,t,w,h)
 for _,shot in ipairs(T.shots)do
  local head=shot.position
  local tail=M.sub(head,M.scale(M.unit(shot.velocity),math.min(22,shot.age*M.length(shot.velocity))))
  local x,y=T.project(player,head,iso);local a,b=T.project(player,tail,iso)
  if x and a and math.abs(x-a)+math.abs(y-b)<w+h then
   self:drawLine(nil,a,b,x,y,3,.45,1,.42,.08)
   self:drawLine(nil,a,b,x,y,1,1,1,.93,.55)
  end
 end
 self:clearStencilRect()
end
Events.OnTick.Add(T.step)
Events.OnServerCommand.Add(T.receive)
Events.OnGameStart.Add(function()
 T.reset()
 if T.panel then T.panel:removeFromUIManager()end
 local p=Panel:new(0,0,getCore():getScreenWidth(),getCore():getScreenHeight());p:initialise()
 p.backgroundColor={r=0,g=0,b=0,a=0};p.borderColor={r=0,g=0,b=0,a=0};p:instantiate();T.panel=p
end)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()T.reset();if T.panel then T.panel:removeFromUIManager();T.panel=nil end end)end
-- Draw-only layers stay outside UIManager; native hover occlusion ignores click return values.
Events.OnPreUIDraw.Add(function()if T.panel then T.panel:render()end end)
return T
