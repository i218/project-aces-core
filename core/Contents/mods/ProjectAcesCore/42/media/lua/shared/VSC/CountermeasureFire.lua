require "VSC/CountermeasureFlight"
VSC.CountermeasureFire={scale=2.44949}
local R,F,M=VSC.CountermeasureFire,VSC.CountermeasureFlight,VSC.Math
function R.enabled()
 local options=SandboxVars and SandboxVars.VehicleSystemsCore
 if options and (options.FlareFires==false or options.FlareFireChance==0) then return false end
 local server=getServerOptions and getServerOptions()
 return not (server and server:getBoolean('NoFire'))
end
-- Sweep only loaded squares, including roofs. Never generate/load map for a flare.
function R.contact(old,position)
 local cell=getCell();local distance=M.length(M.sub(position,old))
 local steps=math.max(1,math.ceil(distance/.5))
 if steps>256 then return nil,false end
 local previous=old
 for i=1,steps do
  local t=i/steps;local point=M.add(old,M.scale(M.sub(position,old),t))
  local x,z=math.floor(point.x),math.floor(point.z)
  local chunk=cell:getChunkForGridSquare(x,z,0)
  if not chunk then return nil,false end
  local top=math.min(chunk:getMaxLevel(),math.floor(math.max(previous.y,point.y)/R.scale))
  local bottom=math.max(chunk:getMinLevel(),math.ceil((math.min(previous.y,point.y)-.04)/R.scale))
  for level=top,bottom,-1 do
   local square=cell:getGridSquare(x,z,level)
   if square and (square:TreatAsSolidFloor() or square:isWaterSquare()) then
    local height=level*R.scale+.04
    if previous.y>=height-.001 and point.y<=height then
     local fraction=(previous.y-height)/math.max(.000001,previous.y-point.y)
     local at=(i-1+M.clamp(fraction,0,1))/steps
     return {square=square,position=M.add(old,M.scale(M.sub(position,old),at)),fraction=at},true
    end
   end
  end
  previous=point
 end
 return nil,true
end
function R.ignite(hit,age)
 if isClient() or not R.enabled() or age<=0 or age>=F.lifetime then return false end
 local square=hit.square
 if square:isWaterSquare() and not square:hasFloorOverWater() then return false end
 -- Non-forced native fire respects safehouses, nonflammable/burnt tiles and server policy.
 if not IsoFire.CanAddFire(square,false) then return false end
 local options=SandboxVars and SandboxVars.VehicleSystemsCore
 local chance=M.clamp(M.number(options and options.FlareFireChance or 20),0,100)
 if ZombRand(100)>=chance then return false end
 IsoFireManager.StartFire(getCell(),square,false,100,500)
 return true
end
-- Same trajectories and surface sweep as the actual flare, evaluated only when opening the menu.
function R.status(v,config)
 local unknown=false
 for _,spec in ipairs(config.dispensers) do
  local p=v:getPartById(spec.part);local item=p and p:getInventoryItem()
  if item and item:getFullType()==config.item and p:getCondition()>0 and item:getCurrentUses()>0 then
   local position,q,_,velocity=VSC.DetachedAdapter.point(v,spec.point)
   local s={schema=1,token='preview',age=0,seq=0,orientation=q,position=position,velocity=M.add(velocity,M.rotate(q,spec.velocity))}
   if not F.valid(s) then return 'unknown' end
   for i=1,30 do
    local nextState=F.step(s,.2);local hit,loaded=R.contact(s.position,nextState.position)
    if hit then
     if hit.square:isWaterSquare() and not hit.square:hasFloorOverWater() then break end
     if s.age+(nextState.age-s.age)*hit.fraction<F.lifetime then return 'risk' end
    end
    if not loaded then unknown=true end
    s=nextState
   end
  end
 end
 return unknown and 'unknown' or 'safe'
end
return R
