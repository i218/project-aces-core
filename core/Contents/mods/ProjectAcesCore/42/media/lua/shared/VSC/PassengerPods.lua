require "VSC/Mass"
VSC.PassengerPods={services={}}
function VSC.PassengerPods.new(config)
local P={slots=config.slots,vehicles=setmetatable({},{__mode="k"})}
function P.spec(seat) for _,s in ipairs(P.slots) do if s.seat==seat then return s end end end
function P.installed(v,s)
    local part=v:getPartById(s.store);local item=part and part:getInventoryItem()
    local pylon=v:getPartById(s.pylon)
    return item and config.items[item:getFullType()] and pylon and pylon:getInventoryItem()~=nil or false
end
function P.occupied(v,station)
    for _,s in ipairs(P.slots) do if s.station==station and v.getCharacter and v:getCharacter(s.seat) then return true end end
    return false
end
function P.ground(v,allowMoving)
    if not allowMoving and math.abs(v:getCurrentSpeedKmHour())>.5 then return false end
    local d=VSC.Registry.get(v);if not d then return false end
    local p=v:getWorldPos(0,0,0,Vector3f.new());local floor=math.floor(p:z())
    local height=(p:z()-floor)*d.physics.heightScale
    if height<0 or height>2.8 then return false end
    local square=getCell():getGridSquare(math.floor(p:x()),math.floor(p:y()),floor)
    return square and square:TreatAsSolidFloor() and not square:isWaterSquare() or false
end
function P.canBoard(v,seat)
    local s=P.spec(seat);return s and P.installed(v,s) and P.ground(v) and not v:isSeatOccupied(seat) or false
end
function P.exitLocal(v,character,seat)
    if not P.spec(seat) or v:getCharacter(seat)~=character then return false end
    local outside=v:getPassengerPosition(seat,'outside')
    if not outside then return false end
    local offset=outside:getOffset()
    local origin=v:getWorldPos(0,0,0,Vector3f.new())
    local point=v:getWorldPos(offset,Vector3f.new())
    -- PZ mixes native origin floors with local metres in getWorldPos.
    local d=VSC.Registry.get(v);if not d then return false end
    local height=origin:z()+(point:z()-origin:z())/d.physics.heightScale
    local grounded=P.ground(v,true)
    if grounded then
        -- Outside offsets are model-space metres and can end just below the floor.
        -- Resolve a loaded free floor before releasing the native occupant.
        local level=math.floor(origin:z());local cell=getCell();local found
        local offsets={{0,0}}
        for radius=1,3 do for _,axis in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
            offsets[#offsets+1]={axis[1]*radius,axis[2]*radius}
        end end
        for _,offset in ipairs(offsets)do
            local x,y=point:x()+offset[1],point:y()+offset[2]
            local square=cell and cell:getGridSquare(math.floor(x),math.floor(y),level)
            if square and square:TreatAsSolidFloor() and not square:isWaterSquare() and square:isFree(false) then
                point=Vector3f.new();point:set(x,y,level);height=level;found=true;break
            end
        end
        if not found then return false end
    end
    local inherited
    if VSC.DetachedAdapter then local _,__,___,speed=VSC.DetachedAdapter.pose(v);inherited=speed end
    if not v:exit(character) then return false end -- Native client VehicleExit packet handles MP.
    character:setX(point:x());character:setY(point:y());character:setZ(height)
    character:setNextX(point:x());character:setNextY(point:y())
    character:clearVariable('bExitingVehicle');character:clearVariable('ExitAnimationFinished')
    if VSC.DetachedAdapter then VSC.DetachedAdapter.fall[character]=inherited and not grounded and {position=VSC.Math.v(point:x(),height*d.physics.heightScale,point:y()),velocity=inherited,at=getTimestampMs()} or nil end
    character:PlayAnim('Idle');triggerEvent('OnExitVehicle',character)
    return true
end
function P.sync(v)
    if isClient() then return end
    local mass=0
    for _,s in ipairs(P.slots) do
        local installed=P.installed(v,s);local occupant=v.getCharacter and v:getCharacter(s.seat)
        -- Never remove a live occupied attachment on item/replication transitions.
        for _,id in ipairs({s.seatPart,s.door}) do
            local part=v:getPartById(id)
            if part then
                local want=installed or occupant~=nil
                if want and not part:getInventoryItem() then
                    part:setInventoryItem(instanceItem(id==s.seatPart and config.seatItem or config.doorItem))
                    v:transmitPartItem(part)
                elseif not want and part:getInventoryItem() then part:setInventoryItem(nil);v:transmitPartItem(part) end
            end
        end
        if occupant then
            mass=mass+80 -- Provisional adult body mass plus actual carried inventory.
            if occupant.getInventory then mass=mass+occupant:getInventory():getCapacityWeight() end
        end
    end
    -- Part create/init callbacks run before the entire factory inventory exists.
    -- Do not create the aircraft's mass baseline early just to record an empty seat.
    local engine=v:getPartById('Engine');local state=engine and engine:getModData().VSCMass
    local previous=state and state.payload and state.payload[config.massKey] or 0
    if v.getMaxPassengers and mass~=previous then
        VSC.Mass.setPayload(v,config.massKey,mass)
    end
end
function P.init(v)
    if v:getScriptName()~=config.script then return end
    P.vehicles[v]=true;P.sync(v);if config.onInit then config.onInit(v) end
end
VSC.PassengerPods.services[#VSC.PassengerPods.services+1]=P
return P
end
local due=0
Events.OnTick.Add(function()
 if isClient()then return end
 local now=getTimestampMs();if now<due and due-now<250 then return end;due=now+250
 for _,service in ipairs(VSC.PassengerPods.services)do for vehicle in pairs(service.vehicles)do service.sync(vehicle)end end
end)
return VSC.PassengerPods
