require "VSC/CoreEvents"
require "VSC/WalkingCollision"
require "VSC/Registry"
local M,C=VSC.Math,VSC.WalkingCollision
VSC.WalkingCollisionAdapter={starts={},vehicles={},nextScan=0}
local S=VSC.WalkingCollisionAdapter
local function eligible(player)
    return player and player:isLocalPlayer() and not player:isDead() and not player:isNoClip() and not player:getVehicle()
end
-- B42 OnPlayerUpdate precedes movement; OnTick follows IsoWorld.update/postupdate.
function S.capture(player)
    if not player then return end
    if not eligible(player) then S.starts[player]=nil;return end
    S.starts[player]={x=M.number(player:getX()),y=M.number(player:getY()),z=M.number(player:getZ()),at=getTimestampMs()}
end
local function vector(v) return M.v(M.number(v:x()),M.number(v:y()),M.number(v:z())) end
function S.adjust(player,start)
    if not eligible(player) or getTimestampMs()-start.at>250 then return end
    local x,y,z=M.number(player:getX()),M.number(player:getY()),M.number(player:getZ())
    if math.abs(z-start.z)>0.1 or (x-start.x)^2+(y-start.y)^2>4 then return end -- stairs/teleports/long stalls
    local radius=M.clamp(M.number(player:getWidth()) or 0.24,0.1,0.5)
    for _,entry in ipairs(S.vehicles) do
        local v,d=entry.vehicle,entry.definition
        if not v:isRemovedFromWorld() then
            local temp=Vector3f.new()
            local origin=vector(v:getWorldPos(0,0,0,temp))
            if (x-origin.x)^2+(y-origin.y)^2<64 then
                local up=vector(v:getUpVector(temp));local forward=vector(v:getForwardVector(temp))
                local length=math.sqrt(forward.x^2+forward.z^2)
                local water=VSC.WaterState and VSC.WaterState.get(v)
                local supported=water and water.floating and d.water and math.abs(z-d.water.deckFloor)<.1
                if VSCIsAircraftWalkSupport and d.walkSurfaces then supported=supported or VSCIsAircraftWalkSupport(v,x,y,z) end
                if up.y>0.9 and length>0.9 and not supported then
                    local fx,fy=forward.x/length,forward.z/length;local rx,ry=fy,-fx
                    local right=M.cross(up,forward);local boxes={}
                    -- Check actual physical heights, including supported pitch/roll and nonzero floors.
                    for _,b in ipairs(d.walkCollision.boxes) do
                        local low,high=math.huge,-math.huge
                        for _,bx in ipairs({b.xmin,b.xmax}) do for _,by in ipairs({b.ymin,b.ymax}) do for _,bz in ipairs({b.zmin,b.zmax}) do
                            local h=origin.z*d.physics.heightScale+bx*right.y+by*up.y+bz*forward.y
                            low=math.min(low,h);high=math.max(high,h)
                        end end end
                        local feet=z*d.physics.heightScale
                        if feet<high-.05 and feet+2.1>low then boxes[#boxes+1]=b end
                    end
                    local sx,sy=start.x-origin.x,start.y-origin.y
                    local dx,dy=x-origin.x,y-origin.y
                    local cx,cz,blocked=C.clip(sx*rx+sy*ry,sx*fx+sy*fy,dx*rx+dy*ry,dx*fx+dy*fy,boxes,radius,false)
                    if blocked then
                        -- Stop on the original, already wall-resolved segment. Do not invent a
                        -- tangent that could bypass a neighbouring wall/fence. Parallel motion is free.
                        x,y=origin.x+cx*rx+cz*fx,origin.y+cx*ry+cz*fy
                    end
                end
            end
        end
    end
    if math.abs(x-M.number(player:getX()))+math.abs(y-M.number(player:getY()))>0.00001 then
        local cell=getCell()
        local square=cell and cell:getGridSquare(math.floor(x),math.floor(y),math.floor(z))
        if not square then return end -- never move an actor into an unloaded tile
        player:setX(x);player:setY(y);player:setNextX(x);player:setNextY(y)
        player:setCurrentSquare(square);player:setMovingSquare(square)
    end
end
function S.tick()
    local at=getTimestampMs()
    if at>=S.nextScan or S.nextScan-at>250 then
        S.vehicles={};S.nextScan=at+250
        local cell=getCell()
        if cell then
            local iterator=cell:getVehicles():iterator()
            while iterator:hasNext() do
                local vehicle=iterator:next();local d=VSC.Registry.get(vehicle)
                if d and d.walkCollision then S.vehicles[#S.vehicles+1]={vehicle=vehicle,definition=d} end
            end
        end
    end
    for player,start in pairs(S.starts) do
        local ok,err=pcall(S.adjust,player,start)
        if not ok and S.error~=tostring(err) then S.error=tostring(err);print("[VSC] walking collision: "..S.error) end
    end
    S.starts={}
end
VSC.CoreEvents.add("OnPlayerUpdate","VSC/WalkingCollisionCapture",S.capture)
VSC.CoreEvents.add("OnTick","VSC/WalkingCollision",S.tick)
Events.OnGameStart.Add(function() S.starts={};S.vehicles={};S.nextScan=0 end)
return S
