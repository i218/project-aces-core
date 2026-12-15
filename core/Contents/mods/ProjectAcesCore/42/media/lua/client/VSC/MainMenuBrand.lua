require "ISUI/ISPanel"
require "VSC/Settings"
require "VSC/MenuBackground"
VSC=VSC or {}
if VSC.MainMenuBrand then return end
VSC.MainMenuBrand={}
local B=VSC.MainMenuBrand
local tilt=math.rad(5)
local cosine,sine=math.cos(tilt),math.sin(tilt)
local Panel=ISPanel:derive('VSCMainMenuBrand')
function Panel:onMouseDown()return false end
function Panel:onMouseUp()return false end
function Panel:onRightMouseDown()return false end
function Panel:onMouseWheel()return false end
function B.bounds(main,width,height,texture)
    local logo=main.logoTexture
    if not VSC.MenuBackground.ready(logo) or width<=0 or height<=0 or texture:getWidth()<=0 then return end
    local lh=logo:getHeight();if lh<=0 then return end
    local screenScale=width/1920
    local scale=math.min(main:calcLogoHeight()/lh,screenScale)
    -- Keep C over the final D, clear of the zombie's raised arm. Both
    -- anchors follow the native title scale, including short/ultrawide screens.
    local titleWidth=logo:getWidth()*scale
    local x=50*screenScale+titleWidth*.8025
    local y=50*screenScale+lh*scale*.08
    local available=width-32*screenScale-x
    if available<=0 then return end
    local w=math.min(titleWidth*.448,available)
    local ratio=texture:getHeight()/texture:getWidth()
    if ratio<=0 then return end
    w=math.min(w,available/(cosine+ratio*sine),(height-y-24*screenScale)/(sine+ratio*cosine))
    if w<=0 then return end
    return math.floor(x),math.floor(y),w*cosine+w*ratio*sine,w*sine+w*ratio*cosine,w,w*ratio
end
function Panel:prerender()
    if VSC.Settings and not VSC.Settings.mainMenuBrand() then return end
    local main=self.owner
    if not main or main.inGame or not main:getIsVisible() or not main.bottomPanel or not main.bottomPanel:getIsVisible() then return end
    if not self.texture or self.texture:isDestroyed() then self.texture=getTexture('media/ui/ProjectAcesLogo.png') end
    if not VSC.MenuBackground.ready(self.texture) then return end
    local c=getCore();local x,y,w,h,iw,ih=B.bounds(main,c:getScreenWidth(),c:getScreenHeight(),self.texture)
    if not x then return end
    self:setX(x);self:setY(y);self:setWidth(w);self:setHeight(h)
    local maximum=tonumber(main.warningFadeMax) or 0
    local alpha=maximum>0 and math.max(0,math.min(1,1-(tonumber(main.warningFade) or 0)/maximum)) or 1
    -- Native quad rendering keeps the source texture sharp and preserves its
    -- aspect at every resolution. Screen Y grows downwards: the right edge rises.
    -- Unlike DrawTextureScaled, the native quad overload takes screen coordinates.
    local ax,ay=self:getAbsoluteX(),self:getAbsoluteY()
    self:drawTextureAllPoint(self.texture,ax,ay+iw*sine,ax+iw*cosine,ay,
        ax+w,ay+ih*cosine,ax+ih*sine,ay+h,1,1,1,alpha)
end
function B.close()
 if B.owner and B.wrapper and B.owner.prerender==B.wrapper then B.owner.prerender=B.originalPrerender end
    if B.panel and B.owner then B.owner:removeChild(B.panel) end
 B.panel=nil;B.owner=nil;B.wrapper=nil;B.originalPrerender=nil
 VSC.MenuBackground.close()
end
function B.attach()
    local main=MainScreen and MainScreen.instance
    if not main or main.inGame then return end
    if B.owner==main and B.panel then return end
    B.close()
 B.owner=main
 B.originalPrerender=main.prerender
 local original=B.originalPrerender
 B.wrapper=function(self,...)
  VSC.MenuBackground.draw(self)
  if original then return original(self,...) end
 end
 main.prerender=B.wrapper
    local p=Panel:new(0,0,1,1);p:initialise();p.owner=main
    p.backgroundColor={r=0,g=0,b=0,a=0};p.borderColor={r=0,g=0,b=0,a=0}
 main:addChild(p);B.panel=p
end
Events.OnMainMenuEnter.Add(B.attach)
Events.OnGameStart.Add(B.close)
