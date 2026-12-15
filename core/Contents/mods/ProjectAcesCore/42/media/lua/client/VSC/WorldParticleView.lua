require 'ISUI/ISPanel'
require 'VSC/WorldParticles'
VSC.WorldParticleView={}
local V,P=VSC.WorldParticleView,VSC.WorldParticles
function V.isometric()
 local api=Viewpoint and Viewpoint.View
 if not api or not api.next then return true end
 local ok,nextView=pcall(api.next);return not ok or nextView=='first'
end
function V.project(player,point,anchor,iso)
 local n=player:getPlayerNum()
 if iso then return isoToScreenX(n,point.x,point.z,point.y/2.44949),isoToScreenY(n,point.x,point.z,point.y/2.44949)end
 if not VSCProjectWorldParticle then return end
 local text=VSCProjectWorldParticle(point.x,point.y,point.z,anchor.x,anchor.z)
 if type(text)~='string'then return end
 local x,y=text:match('^([^|]+)|([^|]+)$');x=tonumber(x);y=tonumber(y)
 if x and y then return getPlayerScreenLeft(n)+(x+1)*getPlayerScreenWidth(n)/2,getPlayerScreenTop(n)+(1-y)*getPlayerScreenHeight(n)/2 end
end
local Panel=ISPanel:derive('VSCWorldParticles')
function Panel:prerender()end
function Panel:render()
 local player=getPlayer();if not player then if VSCSetWorldParticles then VSCSetWorldParticles('')end;return end
 local climate=getClimateManager();local night=climate and climate:getNightStrength() or 0
 local light=.2+.8*(1-VSC.Math.clamp(night,0,1));local iso=V.isometric()
 if not iso and VSCSetWorldParticles then
  local rows={}
  for _,p in ipairs(P.items)do local size,alpha=P.appearance(p);local point=p.position
   local row={point.x,point.y,point.z,p.anchor.x,p.anchor.z,size,alpha,light,p.kind}
   if p.colour then row[10]=p.colour.r;row[11]=p.colour.g;row[12]=p.colour.b end
   rows[#rows+1]=table.concat(row,',')
  end
  if VSCSetWorldParticles(table.concat(rows,';'))then return end
 elseif VSCSetWorldParticles then VSCSetWorldParticles('')end
 if not V.texture then local sheet=getTexture('media/textures/FireSmokes.png');V.texture=sheet and sheet:split(0,128,128,128)end
 if not V.texture then return end
 local n=player:getPlayerNum();local l,t=getPlayerScreenLeft(n),getPlayerScreenTop(n)
 self:setWidth(getCore():getScreenWidth());self:setHeight(getCore():getScreenHeight());self:setStencilRect(l,t,getPlayerScreenWidth(n),getPlayerScreenHeight(n))
 for _,p in ipairs(P.items)do
  local radius,alpha=P.appearance(p);local pos=p.position;local x,y=V.project(player,pos,p.anchor,iso)
  local _,top=V.project(player,{x=pos.x,y=pos.y+radius,z=pos.z},p.anchor,iso)
  if x and top then local diameter=math.min(160,math.abs(y-top)*2)
   local colour=p.colour or {r=1,g=1,b=1}
   if diameter>=1 then self:drawTextureScaled(V.texture,x-diameter/2,y-diameter/2,diameter,diameter,alpha,light*colour.r,light*colour.g,light*colour.b)end
  end
 end
 self:clearStencilRect()
end
Events.OnGameStart.Add(function()
 V.panel=Panel:new(0,0,getCore():getScreenWidth(),getCore():getScreenHeight());V.panel:initialise();V.panel:instantiate()
end)
-- Unregistered draw-only layer: cannot intercept the world, dashboard or inventory.
Events.OnPreUIDraw.Add(function()if V.panel then V.panel:render()end end)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()V.panel=nil;V.texture=nil;if VSCSetWorldParticles then VSCSetWorldParticles('')end end)end
return V
