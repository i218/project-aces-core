require "ISUI/ISPanel"
require "VSC/CannonSight"
VSC.CannonMarks={objects=setmetatable({},{__mode="k"}),limit=512}
local R=VSC.CannonMarks
local Panel=ISPanel:derive('VSCCannonMarks')
function Panel:onMouseDown()return false end
function Panel:onMouseWheel()return false end
function Panel:onMouseUp()return false end
function Panel:onMouseMove()return false end
function Panel:onRightMouseDown()return false end
function Panel:onRightMouseUp()return false end
function Panel:prerender()end
function R.remember(object,marks)
 marks=marks or object:getModData().VSCCannonMarks
 if type(marks)~='table'or #marks==0 then return end
 R.objects[object]=marks
 local count=0;for _ in pairs(R.objects)do count=count+1 end
 if count>R.limit then for old in pairs(R.objects)do if old~=object then R.objects[old]=nil;break end end end
 if VSCSetCannonMarks then
  local rows={}
  for i=1,math.min(8,#marks)do local p=marks[i];rows[#rows+1]=table.concat({p.x,p.y,p.z,p.face},',')end
  VSCSetCannonMarks(object,table.concat(rows,';'))
 end
end
function R.square(square)
 local objects=square:getObjects()
 for i=0,objects:size()-1 do local o=objects:get(i);if o:hasModData()then R.remember(o)end end
end
function Panel:render()
 if not VSC.CannonSight.isometric()then return end
 local p=getPlayer();if not p then return end
 local n=p:getPlayerNum();local texture=getTexture('media/ui/VSCCannonHole.png');if not texture then return end
 for object,marks in pairs(R.objects)do
  local square=object:getSquare()
  if not square or object:getObjectIndex()<0 then R.objects[object]=nil
  elseif square:isCouldSee(n)and object:getAlpha(n)>.5 then
   for _,point in ipairs(marks)do
    local x=isoToScreenX(n,point.x,point.z,point.y/VSC.Ballistics.scale)
    local y=isoToScreenY(n,point.x,point.z,point.y/VSC.Ballistics.scale)
    local zoom=getCore():getZoom(n);local w=12/zoom
    if x>=0 and y>=0 and x<self.width and y<self.height then self:drawTextureScaled(texture,x-w/2,y-w/2,w,w,1,1,1,1)end
   end
  end
 end
end
Events.LoadGridsquare.Add(R.square)
Events.OnObjectAboutToBeRemoved.Add(function(o)R.objects[o]=nil;if VSCSetCannonMarks then VSCSetCannonMarks(o,'')end end)
Events.OnServerCommand.Add(function(module,command,args)
 if module~='VSCCannon'or command~='marks'or type(args)~='table'then return end
 local cell=getCell();local square=cell and cell:getGridSquare(args.x,args.y,args.z)
 local objects=square and square:getObjects();local o=objects and args.index>=0 and args.index<objects:size()and objects:get(args.index)
 if o and o:getSprite()and o:getSprite():getName()==args.sprite then R.remember(o,args.marks)end
end)
Events.OnGameStart.Add(function()
 if R.panel then R.panel:removeFromUIManager()end
 local p=Panel:new(0,0,getCore():getScreenWidth(),getCore():getScreenHeight());p:initialise()
 p.backgroundColor={r=0,g=0,b=0,a=0};p.borderColor={r=0,g=0,b=0,a=0};p:instantiate();R.panel=p
end)


if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()
 R.objects=setmetatable({},{__mode="k"});if R.panel then R.panel:removeFromUIManager();R.panel=nil end
 if VSCClearCannonMarks then VSCClearCannonMarks()end
end)end

-- Draw-only layers must stay outside UIManager: native hit testing ignores click return values.
Events.OnPreUIDraw.Add(function()if R.panel then R.panel:render()end end)
