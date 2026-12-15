require "ISUI/ISPanel"
require "VSC/Weapons/Cannon"
require "VSC/CockpitView"
require "VSC/FlightMarkers"
VSC.CannonSight={}
local S,C,M=VSC.CannonSight,VSC.Cannon,VSC.Math
local Panel=ISPanel:derive('VSCCannonSight')
function Panel:onMouseDown()return false end
function Panel:onMouseWheel()return false end
function Panel:onMouseUp()return false end
function Panel:onMouseMove()return false end
function Panel:onRightMouseDown()return false end
function Panel:onRightMouseUp()return false end
function Panel:prerender()end
function S.isometric()
 if not Viewpoint then return true end
 local api=Viewpoint.View;if not api or not api.next then return false end
 local ok,nextView=pcall(api.next);return ok and nextView=='first'
end
function S.thirdPerson()
 local api=Viewpoint and Viewpoint.View
 if not api or not api.next then return false end
 local ok,nextView=pcall(api.next);return ok and (nextView=='isometric' or nextView=='iso')
end
function S.update(v)
 local now=getTimestampMs()
 if S.vehicle==v and S.at and now>=S.at and now-S.at<33 then return end
 S.vehicle=v;S.at=now;S.body=C.body(v);S.directions=VSC.FlightMarkers.directions(S.body)
 S.contact=nil
 if S.directions and S.isometric() then
  local start=M.add(S.body.position,M.scale(S.directions.waterline,8))
  local hit=VSC.CannonWorld.trace(start,M.add(start,M.scale(S.directions.waterline,2400)),{})
  if hit and hit.position and not hit.blocked then S.contact=hit end
 end
end
function S.marker(kind)return not VSC.Settings or not VSC.Settings.hudMarker or VSC.Settings.hudMarker(kind)end
function S.contactColour(hit,v)
 local object=hit and hit.object
 local traversable=hit and (hit.face=='zombie' or object and (instanceof(object,'IsoWindow')or object.isBush and object:isBush()))
 if hit and hit.face=='floor' and v then
  local runtime=VSC.Runtime
  local body=runtime and runtime.vehicleId==v:getId() and runtime.body
  local definition=VSC.Registry.get(v)
  local gear=definition and definition.gear
  if body and gear and body.gearDown~=false and S.directions.waterline.y>-.2
   and M.rotate(body.orientation,M.v(0,1,0)).y>=gear.minimumUp
   and body.velocity.y>=-(definition.landingDamage and definition.landingDamage.softSink or 2)then
   traversable=true
   for _,wheel in ipairs(gear.wheels)do
    local tyre=v:getPartById('Tire'..wheel.id);local strut=v:getPartById('Suspension'..wheel.id)
    if not tyre or not tyre:getInventoryItem()or not strut or not strut:getInventoryItem()then traversable=false;break end
   end
  end
 end
 -- Trunks, terrain, walls and solid objects block the projected nose path.
 -- Glass and soft contacts can take damage while the aircraft keeps moving.
 return traversable and {1,.82,.08} or {1,.08,.08}
end
-- A flight instrument, independent of cannon installation, ammunition and terrain.
function S.project(player,v,direction,iso)
 if not direction then return end
 local n=player:getPlayerNum();local body=S.body
 if iso then
  if not S.contact then return end
  local point=M.v(S.contact.position.x,S.contact.position.y,S.contact.position.z)
  -- The contact belongs to the real world, not the lowered aircraft presentation.
  return isoToScreenX(n,point.x,point.z,point.y/VSC.Ballistics.scale),isoToScreenY(n,point.x,point.z,point.y/VSC.Ballistics.scale)
 end
 local value
 if VSCProjectAircraftDirection then value=VSCProjectAircraftDirection(v,direction.x,direction.y,direction.z)
 elseif VSCProjectCannonPoint then
  -- Compatibility with older Java: use a distant ray, never a terrain impact.
  local point=M.add(body.position,M.scale(direction,1000));value=VSCProjectCannonPoint(v,point.x,point.y,point.z)
 end
 if type(value)~='string'then return end
 local a,b=value:match('^([^|]+)|([^|]+)$');a=tonumber(a);b=tonumber(b)
 if a and b then return getPlayerScreenLeft(n)+(a+1)*getPlayerScreenWidth(n)/2,getPlayerScreenTop(n)+(1-b)*getPlayerScreenHeight(n)/2 end
end
function S.inside(player,x,y)
 if not x or not y then return false end
 local n=player:getPlayerNum();local l,t=getPlayerScreenLeft(n),getPlayerScreenTop(n)
 return x>=l+30 and y>=t+30 and x<=l+getPlayerScreenWidth(n)-30 and y<=t+getPlayerScreenHeight(n)-30
end
function S.path(panel,x,y)
 for i=0,47 do
  local a,b=i*math.pi/24,(i+1)*math.pi/24
  panel:drawLine(nil,x+math.cos(a)*12,y+math.sin(a)*12,x+math.cos(b)*12,y+math.sin(b)*12,1,1,.57,1,.63)
 end
 panel:drawLine(nil,x-31,y,x-12,y,1,1,.57,1,.63)
 panel:drawLine(nil,x+12,y,x+31,y,1,1,.57,1,.63)
 panel:drawLine(nil,x,y-12,x,y-26,1,1,.57,1,.63)
end
function S.waterline(panel,x,y,colour)
 local c=colour or {.57,1,.63}
 local points={{-23,0},{-16,0},{-8,13},{0,0},{8,13},{16,0},{23,0}}
 for i=2,#points do local a,b=points[i-1],points[i];panel:drawLine(nil,x+a[1],y+a[2],x+b[1],y+b[2],1,1,c[1],c[2],c[3])end
end
function Panel:render()
 local player=getPlayer();local v=player and player:getVehicle()
 if not v or not VSC.Registry.get(v) or v:getDriver()~=player or player:isDead() then return end
 local iso=S.isometric()
 if not iso and not S.thirdPerson() then return end -- Cockpit uses the glass HUD only.
 S.update(v);if not S.directions then return end
 local x,y=S.project(player,v,S.directions.waterline,iso)
 if S.marker('waterline') and S.inside(player,x,y)then
  local c=iso and S.contact and S.contactColour(S.contact,v) or nil
  S.waterline(self,x,y,c)
 end
 if iso or not S.marker('path') then return end
 x,y=S.project(player,v,S.directions.path,iso)
 if S.inside(player,x,y)then S.path(self,x,y)end
end
function S.open()
 if S.panel then S.panel:removeFromUIManager()end
 local p=Panel:new(0,0,getCore():getScreenWidth(),getCore():getScreenHeight());p:initialise()
 p.backgroundColor={r=0,g=0,b=0,a=0};p.borderColor={r=0,g=0,b=0,a=0};p:instantiate();S.panel=p
 S.vehicle=nil
end
Events.OnGameStart.Add(S.open)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()if S.panel then S.panel:removeFromUIManager();S.panel=nil end end)end
-- Draw-only layers stay outside UIManager; native hover occlusion ignores click return values.
Events.OnPreUIDraw.Add(function()if S.panel then S.panel:render()end end)
return S
