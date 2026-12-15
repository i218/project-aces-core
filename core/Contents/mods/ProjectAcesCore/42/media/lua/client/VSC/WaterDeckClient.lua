require "VSC/WaterDeck"
require "VSC/CoreEvents"
require "TimedActions/ISEnterVehicle"
require "TimedActions/ISExitVehicle"
require "Vehicles/ISUI/ISVehicleMenu"
require "TimedActions/ISTimedActionQueue"
local D=VSC.WaterDeck
D.seated=setmetatable({},{__mode="k"})
VSC.CoreEvents.add("OnPlayerUpdate","VSC/WaterDeckPassenger",function(p)
    if not p or not p:isLocalPlayer() then return end
    local v=p:getVehicle();local s=v and VSC.WaterState.get(v)
    if s and s.floating then D.seated[p]=v elseif v then D.seated[p]=nil end
end)
Events.OnExitVehicle.Add(function(p)
    local v=D.seated[p];D.seated[p]=nil
    local d=v and VSC.Registry.get(v);local s=v and VSC.WaterState.get(v)
    if not d or not d.water or not s or not s.floating then return end
    local spot=d.water.exit;local point=v:getWorldPos(spot.x,0,spot.z,Vector3f.new())
    local sq=getCell():getGridSquare(math.floor(point:x()),math.floor(point:y()),d.water.deckFloor)
    if not sq or not sq:TreatAsSolidFloor() then return end
    p:setX(point:x());p:setY(point:y());p:setNextX(point:x());p:setNextY(point:y());p:setZ(d.water.deckFloor)
    p:setCurrentSquare(sq);p:setMovingSquare(sq)
end)
-- The vanilla exit-blocked probe targets the ordinary outside position, which
-- is water at floor zero. Use the existing exit animation only after a real
-- rescue-deck destination exists; OnExitVehicle places the character there.
function D.exit(p)
    local v=p and p:getVehicle();local d=v and VSC.Registry.get(v)
    local state=v and VSC.WaterState.get(v)
    if not d or not d.water or not state or not state.floating then return false end
    local spot=d.water.exit;local q=v:getWorldPos(spot.x,0,spot.z,Vector3f.new())
    local sq=getCell():getGridSquare(math.floor(q:x()),math.floor(q:y()),d.water.deckFloor)
    if not sq or not sq:TreatAsSolidFloor() or not v:isStopped() then return true end
    if p.isBlockMovement and p:isBlockMovement() then return true end
    if getPlayerRadialMenu then local menu=getPlayerRadialMenu(p:getPlayerNum());if menu and menu:isReallyVisible() then menu:undisplay() end end
    local part=d.canopy and v:getPartById(d.canopy.doorPart)
    if part and part:getInventoryItem() and part:getDoor() then
        if part:getDoor():isLocked() then ISTimedActionQueue.add(ISUnlockVehicleDoor:new(p,part)) end
        if not part:getDoor():isOpen() then ISTimedActionQueue.add(ISOpenVehicleDoor:new(p,v,part)) end
    end
    D.seated[p]=v
    ISTimedActionQueue.add(ISExitVehicle:new(p))
    return true
end
if ISVehicleMenu and ISVehicleMenu.onExit then
    local original=ISVehicleMenu.onExit
    ISVehicleMenu.onExit=function(p,...)
        if D.exit(p) then return end
        return original(p,...)
    end
end
local function canBoard(p,v,d)
    if p:getVehicle() or not d.water or not VSC.WaterState.get(v) or not VSC.WaterState.get(v).floating then return false end
    local q=v:getWorldPos(d.water.exit.x,0,d.water.exit.z,Vector3f.new())
    if math.abs(p:getZ()-d.water.deckFloor)>.1 or (p:getX()-q:x())^2+(p:getY()-q:y())^2>4 then return false end
    local door=d.canopy and v:getPartById(d.canopy.doorPart)
    return not v:isSeatOccupied(0) and door and door:getInventoryItem() and door:getDoor():isOpen()
end
Events.OnFillWorldObjectContextMenu.Add(function(index,menu)
    local p=getSpecificPlayer(index);if not p then return end
    local it=getCell():getVehicles():iterator()
    while it:hasNext() do local v=it:next();local d=VSC.Registry.get(v)
        if d and canBoard(p,v,d) then menu:addOption(getText("UI_VSC_WaterBoard"),v,function(plane)
            if canBoard(p,plane,d) then ISTimedActionQueue.add(ISEnterVehicle:new(p,plane,0)) end
        end) end
    end
end)
