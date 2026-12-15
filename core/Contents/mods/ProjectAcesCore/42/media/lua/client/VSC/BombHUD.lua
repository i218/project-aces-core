require 'VSC/Weapons/BombBodies'
require 'VSC/CannonTrails'
require 'VSC/HUD'
require 'VSC/WorldParticles'
require 'VSC/Weapons/SensorPattern'
VSC.BombHUD={impacts={}}
local H,S,W,M=VSC.BombHUD,VSC.Bombs,VSC.Weapons,VSC.Math
local Panel=ISPanel:derive('VSCBombHUD')
local function count(v,kind,service,config)
 local synced=VSC.CockpitState and VSC.CockpitState.count(v,kind)
 return synced or #service.loaded(v,config,kind)
end
function Panel:onMouseDown()return false end
function Panel:onMouseUp()return false end
function Panel:onMouseMove()return false end
function Panel:onMouseWheel()return false end
function Panel:onRightMouseDown()return false end
function Panel:onRightMouseUp()return false end
function Panel:prerender()end
function H.cluster(point,radius)
 if not M.validVector(point)or not M.finite(radius)or radius<=0 or radius>30 then return end
 for _,p in ipairs(VSC.SensorPattern.points(point,radius))do
  VSC.WorldParticles.add(point,M.v(),'smoke',.8)
  local particle=VSC.WorldParticles.items[#VSC.WorldParticles.items]
  if particle then
   particle.velocity=M.add(M.scale(M.sub(p,point),.65),M.v(0,-8,0))
   particle.life=1.5;particle.radius=.12;particle.growth=.04
  end
 end
end
function H.impact(point,radius)
 if not M.validVector(point)or not M.finite(radius)or radius<=0 or radius>30 then return end
 H.impacts[#H.impacts+1]={position=point,radius=radius,at=getTimestampMs()}
 while #H.impacts>16 do table.remove(H.impacts,1)end
 local emitter=getWorld():getFreeEmitter(point.x,point.z,point.y/VSC.Ballistics.scale)
 emitter:playSound('VSCMissileImpact')
 for i=1,20 do
  local angle=i*math.pi/10;local offset=M.v(math.cos(angle)*radius*.2,0,math.sin(angle)*radius*.2)
  VSC.WorldParticles.add(M.add(point,offset),M.scale(offset,-15),'smoke',1)
  local smoke=VSC.WorldParticles.items[#VSC.WorldParticles.items]
  if smoke then smoke.life=2.5;smoke.radius=.4;smoke.growth=1.6;smoke.velocity.y=1.8 end
 end
end
function H.update(v,kind,config)
 local now=getTimestampMs()
 if H.vehicle==v and H.kind==kind and H.at and now>=H.at and now-H.at<250 then return end
 H.vehicle=v;H.kind=kind;H.at=now;H.point=nil;H.time=nil
 local station=S.next(v,S.config(v),kind)
 if station and not config.inert and not config.guided then
  H.point,H.time=VSC.BombTrajectory.predict(VSC.Cannon.body(v),station.spec,config,VSC.CannonWorld.trace)
 end
end
-- Aim projection only: release authority/arming remain independent.
function H.airborne(v)
 local runtime=VSC.Runtime
 local body=runtime and runtime.vehicleId==v:getId() and runtime.body
 if body then return body.grounded==false and not (body.wheelContact and (body.wheelContact.count or 0)>0)end
 local reading=VSC.AvionicsAdapter and VSC.AvionicsAdapter.get(v)
 return reading and reading.grounded==false or false
end
function H.ring(panel,player,point,radius,iso,colour,alpha)
 for i=0,47 do
  local a,b=i*math.pi/24,(i+1)*math.pi/24
  local p=M.add(point,M.v(math.cos(a)*radius,.05,math.sin(a)*radius))
  local q=M.add(point,M.v(math.cos(b)*radius,.05,math.sin(b)*radius))
  local x,y=VSC.CannonTrails.project(player,p,iso);local xx,yy=VSC.CannonTrails.project(player,q,iso)
  if x and xx and math.abs(xx-x)+math.abs(yy-y)<getPlayerScreenWidth(player:getPlayerNum())then
   panel:drawLine(nil,x,y,xx,yy,1,alpha,colour[1],colour[2],colour[3])
  end
 end
end
function H.guided(panel,p,v,config,count,l,t,w,h,iso)
 if not S.airborne(v)then return end
 local G=VSC.GuidedBombs
 local body=VSC.Cannon.body(v);local range=G.range(body)
 local point=S.target(p,v);local distance=point and G.distance(body,point)
 local status=count==0 and 'UI_VSC_BombEmpty'or not point and 'UI_VSC_GuidedUseMap'
  or distance<=range and 'UI_VSC_BombReady'or 'UI_VSC_GuidedOutOfRange'
 local caption=string.format('%s  %d  %s  %.1f km',config.label,count,getText('UI_VSC_GuidedRange'),range/1000)
 if distance then caption=caption..string.format('  /  %s %.1f km',getText('UI_VSC_GuidedTarget'),distance/1000)end
 local ready=point and distance<=range and count>0
 local r,g,b=ready and .5 or 1,ready and 1 or .65,ready and .6 or .2
 panel:drawTextCentre(caption,l+w/2,t+h-174,r,g,b,1,UIFont.Small)
 panel:drawTextCentre(getText(status),l+w/2,t+h-155,r,g,b,1,UIFont.Small)
 if point then H.ring(panel,p,point,config.radius,iso,{r,g,b},.85)end
end
function Panel:render()
 local p=getPlayer();if not p then return end
 local v=S.pilot(p)or VSC.Missiles.pilot(p);if not v then return end
 local n=p:getPlayerNum();local l,t=getPlayerScreenLeft(n),getPlayerScreenTop(n)
 local width,height=getPlayerScreenWidth(n),getPlayerScreenHeight(n);local iso=VSC.CannonSight.isometric()
 self:setWidth(getCore():getScreenWidth());self:setHeight(getCore():getScreenHeight());self:setStencilRect(l,t,width,height)
 local kind=W.mode(v);local c=S.config(v);local config=c and c.types[kind];local now=getTimestampMs()
 local cannon=VSC.Cannon.config(v)
 local rows={{'GUN',cannon and VSC.Cannon.ammunition(v,cannon)or 0,false}}
 for _,mode in ipairs(VSC.Missiles.modes)do
  local missiles=VSC.Missiles.config(v,mode)
  if missiles then rows[#rows+1]={VSC.Missiles.label(mode),((VSC.CockpitState and VSC.CockpitState.count(v,mode))or #VSC.Missiles.loaded(v,missiles)),kind==mode}end
 end
 for _,item in ipairs(c and c.order or {})do
  local count=count(v,item,S,c)
  if count>0 or item==kind then rows[#rows+1]={c.types[item].label,count,item==kind}end
 end
 local unit=math.max(.8,math.min(1.25,height/1080));local x=l+width-180*unit;local y=t+height*.66
 for i,row in ipairs(rows)do
  local alpha=row[3]and 1 or .65
  self:drawText((row[3]and '> 'or '  ')..row[1],x,y+(i-1)*22*unit,.5,1,.6,alpha,UIFont.Small)
  self:drawTextRight(tostring(row[2]),l+width-24*unit,y+(i-1)*22*unit,.5,1,.6,alpha,UIFont.Small)
 end
 if config and config.guided then
  H.guided(self,p,v,config,count(v,kind,S,c),l,t,width,height,iso)
 elseif config then
  H.update(v,kind,config)
  local count=count(v,kind,S,c);local ready=count>0
  local r=S.controllers[v];local reload=r and math.max(0,c.cooldownMs-(now-r.at))or math.max(0,(H.reloadUntil or 0)-now)
  local label=ready and (reload>0 and 'UI_VSC_BombReload'or H.point and (H.time<config.armSeconds and 'UI_VSC_BombUnarmed'or 'UI_VSC_BombReady')or 'UI_VSC_BombNoSolution')or 'UI_VSC_BombEmpty'
  if ready and reload<=0 and config.inert then label='UI_VSC_BombReady'end
  local prefix=config.inert and '' or config.cluster and (config.cluster.blastRadius and 'CBU  'or 'SFW  ')or 'UGB  '
  self:drawTextCentre(prefix..config.label..'  '..tostring(count)..'  '..getText(label),l+width/2,t+height-174,.5,1,.6,1,UIFont.Small)
  if H.point and H.airborne(v)then
   local point=H.point;local x,y=VSC.CannonTrails.project(p,point,iso)
   H.ring(self,p,point,config.cluster and config.cluster.radius or config.radius,iso,{.5,1,.6},.85)
   if x and y and x>=l and x<=l+width and y>=t and y<=t+height then
    self:drawLine(nil,x-9,y,x+9,y,1,1,.5,1,.6);self:drawLine(nil,x,y-9,x,y+9,1,1,.5,1,.6)
    self:drawText(string.format('%.1f s',H.time),x+13,y+8,.5,1,.6,1,UIFont.Small)
    if config.cluster and not config.cluster.blastRadius then self:drawText(getText('UI_VSC_BombSearchArea'),x+13,y+26,.5,1,.6,1,UIFont.Small)end
    local body=VSC.Cannon.body(v);local start=M.add(body.position,M.rotate(body.orientation,M.v(0,0,8)))
    local xx,yy=VSC.CannonTrails.project(p,start,iso)
    if xx and math.abs(xx-x)+math.abs(yy-y)<width+height then self:drawLine(nil,xx,yy,x,y,1,.45,.5,1,.6)end
   end
  end
 end
 for i=#H.impacts,1,-1 do
  local effect=H.impacts[i];local age=(now-effect.at)/1000
  if age>1 then table.remove(H.impacts,i)
  else H.ring(self,p,effect.position,effect.radius*(.3+.7*age),iso,{1,.65,.2},1-age)end
 end
 self:clearStencilRect()
end
local show=VSC.HUD.showMenu
function VSC.HUD.showMenu(p,x,y)
 local context=show(p,x,y);local v=S.pilot(p)or VSC.Missiles.pilot(p)
 if context and v then
  local mode=W.mode(v);local c=S.config(v);local config=c and c.types[mode]
  context:addOption(getText('UI_VSC_WeaponCycle')..': '..(config and config.label or VSC.Missiles.label(mode) or mode),p,function(player)W.request(player,'cycle')end)
  if config then
   local available=count(v,mode,S,c)
   local entry=context:addOption(getText('UI_VSC_BombRelease')..' ('..tostring(available)..')',p,function(player)W.request(player,'launch')end)
   entry.notAvailable=available==0
  end
 end
 return context
end
Events.OnServerCommand.Add(function(module,command,args)
 if type(args)~='table'then return end
 if module=='VSCBombs'and command=='impact'then H.impact(args.position,args.radius)
 elseif module=='VSCBombs'and command=='cluster'then H.cluster(args.position,args.radius)
 elseif module=='VSCBombs'and command=='injury' and M.finite(args.damage)and args.damage>0 then
  for slot=0,3 do
   local person=getSpecificPlayer(slot)
   if person and person:getOnlineID()==args.player and not person:isDead()then
    person:getBodyDamage():ReduceGeneralHealth(math.min(100,args.damage));break
   end
  end
 elseif module=='VSCWeapons'and command=='selection'then
  local p=getPlayer();local v=p and p:getVehicle();local c=S.config(v)
  if v and v:getDriver()==p and args.id==v:getId()and (args.kind=='fox2'or VSC.Missiles.label(args.kind)and VSC.Missiles.config(v,args.kind)or c and c.types[args.kind])then
   W.selected[v]=args.kind;H.at=nil
   if args.released and c and c.types[args.kind]then H.reloadUntil=getTimestampMs()+c.cooldownMs end
  end
 end
end)
Events.OnGameStart.Add(function()
 H.impacts={};H.at=nil;H.vehicle=nil
 if H.panel then H.panel:removeFromUIManager()end
 H.panel=Panel:new(0,0,getCore():getScreenWidth(),getCore():getScreenHeight());H.panel:initialise();H.panel:instantiate()
end)
Events.OnPreUIDraw.Add(function()if H.panel then H.panel:render()end end)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()H.panel=nil;H.impacts={};H.vehicle=nil end)end
return H
