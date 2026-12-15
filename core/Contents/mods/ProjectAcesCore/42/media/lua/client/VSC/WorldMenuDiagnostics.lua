require 'VSC/Registry'
-- Observe three real world-menu openings after an aircraft exit. Never rebuild,
-- clear or replace the vanilla menu or change the user's debug settings.
VSC.WorldMenuDiagnostics={seated=setmetatable({},{__mode='k'}),pending=setmetatable({},{__mode='k'})}
local D=VSC.WorldMenuDiagnostics
function D.status()
 return 'debug='..tostring(isDebugEnabled())..' hidden='..tostring(getDebugOptions():getBoolean('UI.HideDebugContextMenuOptions'))
end
function D.enter(p)
 local v=p and p:getVehicle()
 if isDebugEnabled() and v and (VSC.Registry.get(v) or VSC.DetachedBodies and VSC.DetachedBodies.profile(v))then
  D.seated[p]={id=v:getId(),status=D.status()}
 end
end
function D.exit(p)
 local old=D.seated[p];D.seated[p]=nil;if not old then return end
 D.pending[p]={untilTime=getTimestampMs()+300000,left=3,id=old.id}
 print('[VSC] world menu exit id='..tostring(old.id)..' before '..old.status..' after '..D.status())
end
function D.menu(index,context,objects,test,phase)
 if test then return end
 local p=getSpecificPlayer(index);local record=p and D.pending[p]
 if not record then return end
 if getTimestampMs()>record.untilTime or record.left<=0 and phase=='pre' then D.pending[p]=nil;return end
 if phase=='pre' then record.left=record.left-1 end
 local fetch=ISWorldObjectContextMenu and ISWorldObjectContextMenu.fetchVars
 print('[VSC] world menu '..phase..' '..D.status()..' objects='..tostring(objects and #objects or 0)
  ..' fetched='..tostring(fetch and fetch.c)..' options='..tostring(context and context.numOptions)
  ..' vehicle='..tostring(p:getVehicle()~=nil)..' floor='..tostring(p:getZ()))
end
Events.OnEnterVehicle.Add(D.enter);Events.OnExitVehicle.Add(D.exit)
Events.OnGameStart.Add(function()for i=0,3 do local p=getSpecificPlayer(i);if p then D.enter(p)end end end)
Events.OnPreFillWorldObjectContextMenu.Add(function(index,context,objects,test)D.menu(index,context,objects,test,'pre')end)
Events.OnFillWorldObjectContextMenu.Add(function(index,context,objects,test)D.menu(index,context,objects,test,'filled')end)
return D
