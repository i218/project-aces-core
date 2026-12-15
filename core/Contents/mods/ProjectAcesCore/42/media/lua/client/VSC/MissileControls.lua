require 'VSC/Weapons/MissileBodies'
require 'VSC/Weapons/Selection'
require 'VSC/Settings'
require 'VSC/HUD'
VSC.MissileControls={held={},ready=false}
local C,S=VSC.MissileControls,VSC.Missiles
function C.tick()
 local player=getPlayer();local v=S.pilot(player)or VSC.Bombs.pilot(player)
 local menu=player and getPlayerContextMenu and getPlayerContextMenu(player:getPlayerNum())
 local blocked=not v or VSC.Settings.inputBlocked()or isGamePaused()or menu and menu:getIsVisible()
 if VSC.Gamepad.context then local _,_,_,data=VSC.Gamepad.context(player);blocked=blocked or data and data.focus~=nil end
 local nextDown=VSC.Settings.down('nextTarget');local launchDown=VSC.Settings.down('missile');local cycleDown=VSC.Settings.down('weapon')
 if C.vehicle~=v or blocked then C.ready=false end
 if not blocked and not nextDown and not launchDown and not cycleDown then C.ready=true end
 if C.ready and not blocked then
  if cycleDown and not C.held.cycle then VSC.Weapons.request(player,'cycle')end
  if nextDown and not C.held.next then VSC.Weapons.request(player,'next')end
  if launchDown and not C.held.launch then VSC.Weapons.request(player,'launch')end
 end
 C.held={next=nextDown,launch=launchDown,cycle=cycleDown};C.vehicle=v
end
local craftShortcut
local function onCraftShortcut(key)
 local player=getPlayer()
 local settings=VSC.Settings
 if player and key==settings.key('missile') and key~=settings.weaponRadialKey()
  and getCore():isKey(KeybindId.CRAFTING_UI,key) and (S.pilot(player)or VSC.Bombs.pilot(player))then return end
 return craftShortcut(key)
end
Events.OnGameStart.Add(function()
 local original=xpUpdate and xpUpdate.displayCharacterInfo
 if not craftShortcut and type(original)=='function'then
  craftShortcut=original
  Events.OnKeyPressed.Remove(original)
  Events.OnKeyPressed.Add(onCraftShortcut)
 end
end)
local show=VSC.HUD.showMenu
function VSC.HUD.showMenu(player,x,y)
 local context=show(player,x,y);local v=S.pilot(player)
 local mode=v and VSC.Weapons.mode(v)
 if context and v and S.label(mode)then
  local status=S.status(v)
  local nextKey=mode=='fox1' and 'UI_VSC_Fox1Next' or mode=='fox3' and 'UI_VSC_Fox3Next' or 'UI_VSC_MissileNext'
  local launchKey=mode=='fox1' and 'UI_VSC_Fox1Launch' or mode=='fox3' and 'UI_VSC_Fox3Launch' or 'UI_VSC_MissileLaunch'
  context:addOption(getText(nextKey),player,function(p)S.request(p,'next')end)
  local launch=context:addOption(getText(launchKey)..' ('..tostring(status.count)..')',player,function(p)S.request(p,'launch')end)
  launch.notAvailable=not status.locked or status.count<1
 end
 return context
end
Events.OnTick.Add(C.tick)
Events.OnServerCommand.Add(function(module,command,args)
 if module~='VSCMissiles'or command~='status'or type(args)~='table'then return end
 local p=getPlayer();local v=p and p:getVehicle();local c=S.config(v)
 if not c or v:getDriver()~=p or args.id~=v:getId()then return end
 if type(args.count)~='number'or type(args.progress)~='number'or type(args.target)~='number'then return end
 if (args.mode or 'fox2')~=S.mode(v)then return end
 S.remote={id=args.id,mode=args.mode or 'fox2',target=args.target,count=math.max(0,math.min(64,args.count)),progress=math.max(0,math.min(c.lockSeconds,args.progress)),
  locked=args.locked==true,distance=tonumber(args.distance)or 0,at=getTimestampMs()}
end)
