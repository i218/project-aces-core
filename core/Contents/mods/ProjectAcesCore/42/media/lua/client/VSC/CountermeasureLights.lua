require "VSC/CountermeasureBodies"
local B,F=VSC.CountermeasureBodies,VSC.CountermeasureFlight
local lights={};local due=0
local function remove(v)
 local e=lights[v];if e then e.cell:removeLamppost(e.light);lights[v]=nil end
end
local function reset()for v in pairs(lights)do remove(v)end end
Events.OnTick.Add(function()
 local now=getTimestampMs();if now<due and due-now<100 then return end;due=now+100
 local cell=getCell();if not cell then reset();return end
 if VSCRegisterAircraftRender and not B.renderReady then
  VSCRegisterAircraftRender('Base.VSCIRDecoy',0,.3,0,1);B.renderReady=true
 end
 for v,record in pairs(B.records)do
  local p=v:getPartById('VSCFlare');local s=record.predicted or p and p:getModData().VSCIR
  if F.valid(s) then
   local heat=F.heat(s);local x,y,z=math.floor(s.position.x),math.floor(s.position.z),math.floor(s.position.y/2.44949)
   if heat>0 and cell:getGridSquare(x,y,z) then
    local e=lights[v]
    if not e or e.cell~=cell or e.x~=x or e.y~=y or e.z~=z or math.abs(e.heat-heat)>.15 then
     local light=IsoLightSource.new(x,y,z,heat,.62*heat,.23*heat,7)
     cell:addLamppost(light);remove(v);lights[v]={light=light,cell=cell,x=x,y=y,z=z,heat=heat}
    end
   else remove(v) end
  else remove(v) end
 end
 for v in pairs(lights)do if not B.records[v] then remove(v)end end
end)
Events.OnGameStart.Add(function()reset();B.at=nil;B.renderReady=nil end)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(reset)end
