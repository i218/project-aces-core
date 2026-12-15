VSC=VSC or {};VSC.Surface={}
-- Vanilla water may report a solid floor to vehicle logic. It is not a runway.
function VSC.Surface.supports(square)
    return square and square:TreatAsSolidFloor() and not (square.isWaterSquare and square:isWaterSquare()
        and not (square.hasFloorOverWater and square:hasFloorOverWater()))
end
function VSC.Surface.classify(material,texture)
    local m=string.lower(tostring(material or ""));local t=string.lower(tostring(texture or ""))
    if string.find(m,"gravel",1,true) or t=="blends_street_01_55" then return "gravel" end
    for _,kind in ipairs({"sand","grass","dirt"}) do if string.find(m,kind,1,true) then return kind end end
    if string.find(m,"concrete",1,true) or string.find(m,"wood",1,true) or string.find(m,"stone",1,true) or string.find(m,"tile",1,true) or string.find(t,"blends_street",1,true) then return "hard" end
    if string.find(t,"blends_natural",1,true) or string.find(t,"floors_exterior_natural",1,true) then return "grass" end
    return "unknown"
end
function VSC.Surface.read(square,profiles)
    if not profiles then return 1,1 end
    local floor=square.getFloor and square:getFloor();local sprite=floor and floor:getSprite()
    local props=sprite and sprite:getProperties()
    local material=props and props:get("FootstepMaterial")
    local name=sprite and sprite:getName()
    local kind=VSC.Surface.classify(material,name)
    local p=profiles[kind] or profiles.unknown
    return p and p.grip or 1,p and p.brake or 1,kind
end
return VSC.Surface
