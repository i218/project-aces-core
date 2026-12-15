require 'VSC/MenuBackgroundFrames'
require 'VSC/MenuAudioLease'
VSC=VSC or {}
local F=VSC.MenuBackgroundFrames
local B={textures={}}
VSC.MenuBackground=B
local lease=VSC.MenuAudioLease
local audioOwners={}
local ownerCount=0
function B.audio(muted)
 if VSCSetStockMenuAudioMuted then
  VSCSetStockMenuAudioMuted(muted)
 end
 if VSCSetMenuMusicAddonActive then
  VSCSetMenuMusicAddonActive(ownerCount>0)
 end
end

-- An audio add-on can claim the menu before it starts a track and release it
-- once playback ends. Core keeps its visuals regardless of the owner.
function B.setMusicOwner(modId,active)
 if type(modId)~='string' or modId=='' then return false end
 active=active==true
 if active==(audioOwners[modId]==true) then return true end
 audioOwners[modId]=active and true or nil
 ownerCount=ownerCount+(active and 1 or -1)
 if VSCSetMenuMusicAddonActive then VSCSetMenuMusicAddonActive(ownerCount>0) end
 return true
end

local function optionVolume(name)
 local core=getCore()
 local getter=core['getOption'..name..'Volume']
 return getter and getter(core)/10 or nil
end

function B.frame(elapsed)
 local t=math.max(0,elapsed)%F.duration
 for i,duration in ipairs(F.durations)do
  if t<duration then return i end
  t=t-duration
 end
 return 1
end

function B.bounds(width,height)
 local scale=math.max(width/F.width,height/F.height)
 local w,h=F.width*scale,F.height*scale
 return (width-w)/2,(height-h)/2,w,h
end

-- Texture handles may exist while their asynchronous GPU upload is pending.
-- Never present an unready animation frame or expose the stock background between frames.
function B.ready(texture)return texture and not texture:isDestroyed() and texture:isReady()end
function B.loadFrames()
 local cursor=B.frameRequests or 0
 for i=cursor+1,math.min(cursor+4,#F.durations)do
  B.textures[i]=getTexture(string.format('media/ui/VSCMenuBackground/%03d.png',i))
  B.frameRequests=i
 end
 if B.frameRequests~=#F.durations then return false end
 for i=1,#F.durations do
  if not B.ready(B.textures[i])then return false end
 end
 return true
end
function B.draw(main)
 if main.inGame or not main:getIsVisible() or not VSC.Settings.mainMenuBrand() then return end
 local now=getTimestampMs()
 local complete=B.started or B.loadFrames()
 if complete then B.started=B.started or now end
 local index=B.started and B.frame(now-B.started)or 1
 local texture=B.textures[index]
 if B.ready(texture)then B.lastReady=texture else texture=B.lastReady end
 if not B.ready(texture)then texture=nil end
 local core=getCore()
 local width,height=core:getScreenWidth(),core:getScreenHeight()
 local x,y,w,h=B.bounds(width,height)
 main:drawRect(0,0,width,height,1,0,0,0)
 if texture then main:drawTextureScaled(texture,x,y,w,h,1,1,1,1)end
 -- Keep the native white title and menu readable over the bright flight footage.
 main:drawRect(0,0,width,height,.22,0,0,0)
end

function B.close()
 B.audio(false)
 B.started=nil;B.lastReady=nil;B.frameRequests=nil
 -- The engine owns shared textures; never destroy objects still used by its render queue.
 B.textures={}
end

-- Rendering stops when menus are hidden; audio restoration must not depend on another draw.
function B.guardAudio()
 local main=MainScreen and MainScreen.instance
 B.audio(main~=nil and not main.inGame and VSC.Settings.mainMenuBrand() and VSC.Settings.muteMenuBackground())
end
if Events.OnFETick then Events.OnFETick.Add(B.guardAudio) end
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(B.guardAudio) end
if Events.OnPreMapLoad then Events.OnPreMapLoad.Add(B.close) end
if Events.OnCreatePlayer then Events.OnCreatePlayer.Add(B.close) end

-- Recover a lease left by the previous Lua environment before any new menu draw.
local manager=getSoundManager and getSoundManager()
local recovered=lease.read(manager)
if recovered then
 for _,name in ipairs({'Music','Sound'})do
  local saved=recovered.volumes[name]
  local option=optionVolume(name)
  if option~=nil and option~=recovered.options[name] then saved=option end
  if (name=='Music' or recovered.legacy) and manager['get'..name..'Volume'](manager)==0 then
   manager['set'..name..'Volume'](manager,saved)
  end
 end
 if recovered.legacy and manager:isUiSoundMuted() then manager:setUiSoundMuted(recovered.ui) end
 local main=MainScreen and MainScreen.instance
 if not recovered.legacy and main and not main.inGame
  and (not VSCIsStockMenuMusic or VSCIsStockMenuMusic()) then manager:setMusicState('MainMenu') end
 lease.clear()
 print('[VSC] menu audio restored after Lua reload')
end
