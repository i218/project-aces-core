require 'VSC/GroundCart'
require 'TimedActions/VSCAmmoCartAction'
require 'TimedActions/ISTimedActionQueue'
require 'ISUI/ISContextMenu'
local C=VSC.GroundCart
local function choose(player,v,id,world,expected,unload)
 if C.handling(player,v,id,world,expected,unload)then ISTimedActionQueue.add(VSCAmmoCartAction:new(player,v,id,world,expected,unload))end
end
Events.OnFillWorldObjectContextMenu.Add(function(index,context,objects,test)
 if test then return end
 local player=getSpecificPlayer(index);local cell=getCell()
 if not player or player:getVehicle() or player:isDead() or not cell or isGamePaused() then return end
 local square=player:getCurrentSquare();if not square then return end
 local ground={}
 for x=square:getX()-1,square:getX()+1 do for y=square:getY()-1,square:getY()+1 do
  local sq=cell:getGridSquare(x,y,square:getZ())
  if sq then local items=sq:getWorldObjects();for i=0,items:size()-1 do
   local world=items:get(i);local item=world:getItem()
   if item and C.loads[item:getFullType()]then ground[#ground+1]=world end
  end end
 end end
 local iterator=cell:getVehicles():iterator()
 while iterator:hasNext()do local v=iterator:next()
  if C.ours(v) and (v:getX()-player:getX())^2+(v:getY()-player:getY())^2<=36 then
   local sub
   local function add(label,id,world,expected,unload)
    if not sub then local row=context:addOption(getText('UI_VSC_CartHandling'));sub=ISContextMenu:getNew(context);context:addSubMenu(row,sub)end
    sub:addOption(label,player,choose,v,id,world,expected,unload)
   end
   for _,id in ipairs({'AmmoCartA','AmmoCartB'})do
    local part=v:getPartById(id);local container=part and part:getItemContainer()
    if container then
     local items=container:getItems();local item=items:size()==1 and items:get(0)
     local side=id=='AmmoCartA'and 'A'or 'B'
     if item and C.handling(player,v,id,nil,item:getID(),true)then add(getText('UI_VSC_CartUnload',side,getItemName(item:getFullType())),id,nil,item:getID(),true)end
     if items:size()==0 then for _,world in ipairs(ground)do local item=world:getItem()
      if C.handling(player,v,id,world,item:getID(),false)then add(getText('UI_VSC_CartLoad',side,getItemName(item:getFullType())),id,world,item:getID(),false)end
     end end
    end
   end
  end
 end
end)
