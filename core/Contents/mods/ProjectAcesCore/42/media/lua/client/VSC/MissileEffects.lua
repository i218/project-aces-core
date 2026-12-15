require 'VSC/MissileControls'
require 'VSC/CannonTrails'
VSC.MissileEffects={impacts={}}
local E,S,B,M=VSC.MissileEffects,VSC.Missiles,VSC.MissileBodies,VSC.Math
function E.impact(point)
 if not M.validVector(point)then return end
 E.impacts[#E.impacts+1]={position=point,at=getTimestampMs()}
 while #E.impacts>16 do table.remove(E.impacts,1)end
end
local Panel=ISPanel:derive('VSCMissileEffects')
function Panel:onMouseDown()return false end
function Panel:onMouseUp()return false end
function Panel:onMouseMove()return false end
function Panel:onMouseWheel()return false end
function Panel:onRightMouseDown()return false end
function Panel:onRightMouseUp()return false end
function Panel:prerender()end
local function circle(p,x,y,r,alpha,green)
 for i=0,31 do local a,b=i*math.pi/16,(i+1)*math.pi/16
  p:drawLine(nil,x+math.cos(a)*r,y+math.sin(a)*r,x+math.cos(b)*r,y+math.sin(b)*r,1,alpha,green and .5 or 1,1,green and .6 or .5)
 end
end
local function illuminationZone(panel,player,v,c,l,t,w,h,locked)
 local body=VSC.Cannon.body(v)
 local depth=80;local radius=math.tan(S.cone(v,c))*depth
 local function sample(angle)
  return VSC.CannonTrails.project(player,M.add(body.position,M.rotate(body.orientation,
     M.v(radius*math.cos(angle),radius*math.sin(angle),depth))),false)
 end
 -- Gap-free red outline on lock; green separated arcs while searching.
 local gap=locked and 0 or .10
 local dx=(math.pi/2-gap*2)/10
 local green=locked and .18 or 1
 local red=locked and 1 or .5
 for quadrant=0,3 do
  local start=quadrant*math.pi/2+gap
  local x,y=sample(start)
  for i=1,10 do
   local nx,ny=sample(start+dx*i)
   if x and nx and math.abs(nx-x)+math.abs(ny-y)<math.min(w,h)*.35
    and math.max(x,nx)>=l and math.min(x,nx)<=l+w and math.max(y,ny)>=t and math.min(y,ny)<=t+h then
    panel:drawLine(nil,x,y,nx,ny,locked and 2 or 1,locked and .95 or .65,red,green,locked and .16 or .6)
   end
   x,y=nx,ny
  end
 end
end
function Panel:render()
 local p=getPlayer();local v,c=S.pilot(p);if not v or isGamePaused()then return end
 local n=p:getPlayerNum();local l,t=getPlayerScreenLeft(n),getPlayerScreenTop(n)
 local w,h=getPlayerScreenWidth(n),getPlayerScreenHeight(n);local iso=VSC.CannonSight.isometric()
 self:setWidth(getCore():getScreenWidth());self:setHeight(getCore():getScreenHeight());self:setStencilRect(l,t,w,h)
 local status=S.status(v);local now=getTimestampMs();local target=status.target and getVehicleById(status.target)
 local mode=S.mode(v);local selected=not VSC.Weapons or VSC.Weapons.mode(v)==mode
 if target and selected then
  local point=VSC.Cannon.body(target).position;local x,y=VSC.CannonTrails.project(p,point,iso)
  if x and y and x>=l and x<=l+w and y>=t and y<=t+h then
   self:drawRectBorder(x-16,y-16,32,32,1,.5,1,.6)
   if status.locked then circle(self,x,y,22,1,true)end
  end
 end
 local label=getText(status.locked and 'UI_VSC_MissileLocked' or status.target and status.target>=0 and 'UI_VSC_MissileAcquiring' or 'UI_VSC_MissileSearch')
 if mode=='fox1' and selected then
  if not iso then illuminationZone(self,p,v,c,l,t,w,h,status.locked)end
  local supporting,lost=false,false
  for _,record in pairs(B.records)do
   local shot=record.visual
   if shot and shot.sourceId==v:getId()and (shot.guidance=='semiActiveRadar'or shot.config and shot.config.guidance=='semiActiveRadar')then
    if shot.illuminationLost then lost=true else supporting=true end
   end
  end
  if supporting or lost then label=getText(supporting and status.locked and 'UI_VSC_Fox1Maintain' or 'UI_VSC_Fox1Lost')end
 elseif mode=='fox3'then
  for _,record in pairs(B.records)do
   local shot=record.visual
   if shot and shot.sourceId==v:getId()and (shot.guidance=='activeRadar'or shot.config and shot.config.guidance=='activeRadar')and shot.active then
    label=getText('UI_VSC_MissileActive');break
   end
  end
 end
 if selected and (mode~='fox2' or status.locked or status.target and status.target>=0) then
  self:drawTextCentre(S.label(mode)..'  '..tostring(status.count)..'  '..label,l+w/2,t+h-174,.5,1,.6,1,UIFont.Small)
 end
 for _,r in pairs(B.records)do
  local s=r.visual
  if s and (not r.trailAt or now-r.trailAt>=50)then
   r.trail=r.trail or {};r.trail[#r.trail+1]={x=s.position.x,y=s.position.y,z=s.position.z};r.trailAt=now
   while #r.trail>14 do table.remove(r.trail,1)end
  end
  for i=2,#(r.trail or {})do
   local a,b=r.trail[i-1],r.trail[i];local x,y=VSC.CannonTrails.project(p,a,iso);local xx,yy=VSC.CannonTrails.project(p,b,iso)
   if x and xx and math.abs(xx-x)+math.abs(yy-y)<w+h then self:drawLine(nil,x,y,xx,yy,2,i/#r.trail*.5,.85,.88,.9)end
  end
 end
 for i=#E.impacts,1,-1 do local impact=E.impacts[i];local age=(now-impact.at)/1000
  if age>.5 then table.remove(E.impacts,i)
  else local x,y=VSC.CannonTrails.project(p,impact.position,iso);if x and y then circle(self,x,y,6+age*60,1-age*2,false)end end
 end
 if selected and status.target and status.target>=0 and now-(E.beepAt or 0)>(status.locked and 500 or 800)then
  E.beepAt=now;local id=p:getEmitter():playSound(status.locked and 'VSCIRLock' or 'VSCIRSearch')
  if p:getEmitter().setVolume then p:getEmitter():setVolume(id,VSC.Settings.audioLevels().effects*.3)end
 end
 self:clearStencilRect()
end
Events.OnServerCommand.Add(function(module,command,args)if module=='VSCMissiles'and command=='impact'and type(args)=='table'then E.impact(args.position)end end)
Events.OnGameStart.Add(function()
 E.impacts={};E.beepAt=nil
 if E.panel then E.panel:removeFromUIManager()end
 E.panel=Panel:new(0,0,getCore():getScreenWidth(),getCore():getScreenHeight());E.panel:initialise();E.panel:instantiate()
end)
Events.OnPreUIDraw.Add(function()if E.panel then E.panel:render()end end)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()E.panel=nil;E.impacts={};S.remote=nil end)end
return E
