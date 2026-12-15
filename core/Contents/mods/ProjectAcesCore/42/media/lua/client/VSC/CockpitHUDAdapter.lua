require "VSC/ModelVisibility"
require "VSC/CockpitHUD"
require "VSC/AircraftSystems"
require "VSC/AvionicsAdapter"
require "VSC/CockpitView"
VSC.CockpitHUDAdapter={records={},missing=setmetatable({},{__mode='k'}),failed=setmetatable({},{__mode='k'})}
local A,H=VSC.CockpitHUDAdapter,VSC.CockpitHUD
function A.hide(record)
 for _,g in ipairs(record.groups)do
  if g.shown then VSC.ModelVisibility.all(g.part,false);g.shown=nil end
 end
end
function A.style(profile)
 if profile.configurable and VSC.Settings and VSC.Settings.hudStyle then return VSC.Settings.hudStyle() end
 return 100,1
end
function A.install(v,profile)
 local brightness,scale=A.style(profile)
 local record={vehicle=v,profile=profile,groups={},brightness=brightness,scale=scale}
 local text={'vehicle VSCHUDPrivate {'}
 for _,desc in ipairs(profile.groups)do
  local part=v:getPartById(desc.part)
  if not part and not desc.optional then return nil,'HUD carriers missing; recreate this aircraft to add the HUD' end
  if part then
   local g={part=part,descriptor=desc,original=part:getScriptPart()};record.groups[#record.groups+1]=g
   -- Legacy profiles retain their native digit carriers. Configurable profiles own every model.
   if not desc.field or profile.configurable then
    text[#text+1]='part '..desc.part..' { category = nodisplay,'
    for _,mode in ipairs({'Day','Night'})do
     for digit=0,(desc.field and 9 or 0)do
      local id=desc.field and ('d'..digit..mode) or mode
      local file=desc.field and g.original:getModelById(id):getFile() or desc.model..mode
      if profile.configurable then file=file..'_L'..tostring(math.max(25,brightness)) end
      local centre=profile.centre;local glyphScale=scale*(desc.path and (profile.pathScale or 1)or 1);local k=1-glyphScale
      text[#text+1]='model '..id..' { file = '..file..', scale = '..tostring(glyphScale)..', offset = '..tostring(centre.x*k)..' '..tostring(centre.y*k)..' '..tostring(centre.z*k)..', rotate = 0 0 0, }'
     end
    end
    text[#text+1]='}'
   end
  end
 end
 text[#text+1]='}';local script=VehicleScript.new();script:setModule(v:getScript():getModule());script:InitLoadPP('VSCHUDPrivate');script:Load('VSCHUDPrivate',table.concat(text,'\n'))
 record.owned=script
 for _,g in ipairs(record.groups)do
  VSC.ModelVisibility.all(g.part,false)
  if not g.descriptor.field or profile.configurable then g.script=script:getPartById(g.descriptor.part);g.part:setScriptPart(g.script) else g.original=nil end
 end
 for _,texture in ipairs(profile.textures or {}) do if VSCRegisterAircraftHUD then VSCRegisterAircraftHUD(texture) end end
 return record
end
function A.update(record,reading,invertX)
 if record.brightness==0 then A.hide(record);return end
 if VSCSetAircraftHUDBrightness and A.renderBrightness~=record.brightness then VSCSetAircraftHUDBrightness(record.brightness/100);A.renderBrightness=record.brightness end
 local profile=record.profile;local state=H.values(reading,profile)
 for _,g in ipairs(record.groups)do
  local desc=g.descriptor;local visible=H.visible(state,desc,profile)
  if VSC.Settings and VSC.Settings.hudMarker then
   if desc.path and not VSC.Settings.hudMarker('path') or desc.waterline and not VSC.Settings.hudMarker('waterline') then visible=false end
  end
  local mode=state.mode==2 and 'Night' or 'Day'
  local name=visible and (desc.field and ('d'..tostring(state[desc.field][desc.digit])..mode) or mode) or nil
  if name~=g.shown then
   VSC.ModelVisibility.all(g.part,false)
   if name then VSC.ModelVisibility.set(g.part,name,true)end
   g.shown=name
  end
  if visible and not desc.field then
   local offset,rotate=H.pose(state,desc,profile,invertX,record.scale)
   local old=g.pose
   if not old or old.x~=offset.x or old.y~=offset.y or old.z~=offset.z or old.rx~=rotate.x or old.ry~=rotate.y or old.rz~=rotate.z then
    for _,key in ipairs({'Day','Night'})do local model=g.script:getModelById(key);model:getOffset():set(offset.x,offset.y,offset.z);model:getRotate():set(rotate.x,rotate.y,rotate.z)end
    g.pose={x=offset.x,y=offset.y,z=offset.z,rx=rotate.x,ry=rotate.y,rz=rotate.z}
   end
  end
 end
end
function A.reset()
 if VSCSetCockpitStableFiltering then VSCSetCockpitStableFiltering(false)end
 for _,r in pairs(A.records)do
  A.hide(r)
  for _,g in ipairs(r.groups)do if g.original then g.part:setScriptPart(g.original);VSC.ModelVisibility.all(g.part,false)end end
 end
 A.records={};A.missing=setmetatable({},{__mode='k'});A.failed=setmetatable({},{__mode='k'})
end
function A.frame()
 local player=getPlayer();local v=player and player:getVehicle()
 local profile=VSC.AircraftSystems.get(v);profile=profile and profile.hud
 local active=profile and not v:isRemovedFromWorld() and v:getDriver()==player and VSC.CockpitView.active(v)
 if VSCSetCockpitStableFiltering then VSCSetCockpitStableFiltering(active and VSC.Settings and VSC.Settings.cockpitStableFiltering and VSC.Settings.cockpitStableFiltering()==true or false)end
 for vehicle,record in pairs(A.records)do
  if vehicle~=v or not active or vehicle:isRemovedFromWorld() then
   A.hide(record)
   for _,g in ipairs(record.groups)do if g.original then g.part:setScriptPart(g.original);VSC.ModelVisibility.all(g.part,false)end end
   A.records[vehicle]=nil;A.missing[vehicle]=nil
  end
 end
 if not active or A.failed[v] then return end
 local record=A.records[v]
 local brightness,scale=A.style(profile)
 if record and (record.brightness~=brightness or record.scale~=scale) then
  A.hide(record);for _,g in ipairs(record.groups)do if g.original then g.part:setScriptPart(g.original);VSC.ModelVisibility.all(g.part,false)end end
  A.records[v]=nil;record=nil
 end
 if not record and not A.missing[v] then
  local why;record,why=A.install(v,profile)
  if not record then A.missing[v]=true;print('[VSC] '..tostring(why));return end
  A.records[v]=record
 end
 if not record then return end
 local reading=VSC.AvionicsAdapter.get(v);local now=getTimestampMs()
 if not reading or not reading.timestampMs or now-reading.timestampMs>1000 and not isGamePaused() then A.hide(record);return end
 local d=VSC.Registry.get(v);A.update(record,reading,d and d.modelInvertX)
end
Events.OnPostRender.Add(function()
 local ok,err=pcall(A.frame)
 if not ok then
  for _,r in pairs(A.records)do A.hide(r)end
  local p=getPlayer();local v=p and p:getVehicle();if v then A.failed[v]=true end
  if A.error~=tostring(err)then A.error=tostring(err);print('[VSC] HUD: '..A.error)end
 end
end)
Events.OnGameStart.Add(A.reset)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(A.reset)end
return A
