require "VSC/Weapons/Cannon"
require "VSC/Settings"
require "VSC/Gamepad"
VSC.CannonControls={held=false,ready=false}
local A,C=VSC.CannonControls,VSC.Cannon
function A.tick()
 local p=getPlayer();local v=p and p:getVehicle();local c=C.config(v)
 local menu=c and p and getPlayerContextMenu and getPlayerContextMenu(p:getPlayerNum())
 local blocked=menu and menu:getIsVisible()or not c or v:getDriver()~=p or VSC.Settings.inputBlocked()or isGamePaused()
 if VSC.Gamepad.context then local _,_,_,data=VSC.Gamepad.context(p);blocked=blocked or data and data.focus~=nil end
 local down=VSC.Settings.down('fire')or VSC.Gamepad.fireDown()
 if A.vehicle~=v or blocked then A.ready=false end
 if not down and not blocked then A.ready=true end
 local on=not blocked and A.ready and down
 local now=getTimestampMs()
 -- Local feedback follows the physical press, never the network keep-alive or
 -- the moment the last round leaves a held trigger.
 if on and not A.held and C.operational(p) and not C.magazine(v,c) and v.getEmitter then
  v:getEmitter():playSound(c.emptySound or 'M16Jam')
 end
 if A.held and (not on or A.vehicle~=v)then C.request(A.player,false)end
 if on and (not A.held or now>=(A.due or 0))then C.request(p,true);A.due=now+100 end
 A.vehicle=v;A.player=p;A.held=on
end
Events.OnTick.Add(A.tick)
Events.OnServerCommand.Add(function(module,command,args)
 if module~='VSCCannon'or command~='burst'or type(args)~='table'then return end
 local v=getVehicleById(args.id);local c=C.config(v)
 if c and v:getEmitter()then v:getEmitter():playSound(c.sound or 'M16Shoot')end
end)
