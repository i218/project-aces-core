require "VSC/AircraftTeleport"
if not isServer() then return end
local T=VSC.AircraftTeleport
local last=setmetatable({},{__mode="k"})
local jobs={}
local function result(player,ok,reason)
    sendServerCommand(player,"VSCAircraftTeleport","result",{ok=ok,reason=reason})
end
local function ready(args)
    if VSCPrepareAircraftTeleport then return VSCPrepareAircraftTeleport(args.x,args.y) end
    -- Java stays optional. Without its server prefetch API only an already
    -- loaded destination can be moved to safely; never move first and hope.
    local cell=getCell();if not cell then return false end
    for dy=-24,24,8 do for dx=-24,24,8 do
        if not cell:getGridSquare(math.floor(args.x)+dx,math.floor(args.y)+dy,0) then return false end
    end end
    return true
end
local function advance(v,job)
    local player,args=job.player,job.args
    local online=getOnlinePlayers()
    if not online:contains(player) then jobs[v]=nil;return end
    local checked,reason=T.validate(player,args)
    if checked~=v or v:isRemovedFromWorld() then jobs[v]=nil;result(player,false,reason or "cancelled");return end
    if getTimestampMs()-job.at>30000 then jobs[v]=nil;result(player,false,"destination_timeout");return end
    for seat=0,v:getMaxPassengers()-1 do
        if v:getCharacter(seat)~=job.seats[seat] then jobs[v]=nil;result(player,false,"crew_changed");return end
    end
    for _,crew in ipairs(job.crew) do
        if not online:contains(crew.player) or v:getCharacter(crew.seat)~=crew.player then
            jobs[v]=nil;result(player,false,"crew_changed");return
        end
        if not crew.ready then return end
    end
    if not ready(args) then return end
    jobs[v]=nil
    local message=T.message(v,args.x,args.y)
    local m=VSC.Math
    if not m.finite(message.vx) or not m.finite(message.vy) or not m.finite(message.vz)
        or m.length(m.v(message.vx,message.vy,message.vz))>5000 then result(player,false,"cancelled");return end
    T.move(v,message)
    v:transmitModData()
    sendServerCommand("VSCAircraftTeleport","move",message)
    result(player,true)
end
Events.OnClientCommand.Add(function(module,command,player,args)
    if module~="VSCAircraftTeleport" then return end
    if command=="prepared" and type(args)=="table" then
        local v=player:getVehicle();local job=v and jobs[v]
        if not job or args.token~=job.token or args.vehicleId~=v:getId() then return end
        for _,crew in ipairs(job.crew) do if crew.player==player then
            if args.ready~=true then jobs[v]=nil;result(job.player,false,"client_support_required");return end
            crew.ready=true;advance(v,job);return
        end end
        return
    end
    if command~="request" then return end
    local v,reason=T.validate(player,args)
    if not v then sendServerCommand(player,module,"result",{ok=false,reason=reason});return end
    local at=getTimestampMs();if last[player] and at-last[player]<2000 then return end
    last[player]=at
    if jobs[v] then result(player,false,"busy");return end
    if not args.targetLoaded and not args.nativeHold then result(player,false,"client_support_required");return end
    if not VSCPrepareAircraftTeleport and not ready(args) then result(player,false,"server_support_required");return end
    T.serial=T.serial+1
    local job={player=player,args=args,at=at,token=T.serial,crew={},seats={}};jobs[v]=job
    local online=getOnlinePlayers()
    for seat=0,v:getMaxPassengers()-1 do
        local p=v:getCharacter(seat)
        job.seats[seat]=p
        if p and online:contains(p) then job.crew[#job.crew+1]={player=p,seat=seat,ready=false} end
    end
    for _,crew in ipairs(job.crew) do
        sendServerCommand(crew.player,module,"prepare",{vehicleId=v:getId(),token=job.token,x=args.x,y=args.y})
    end
    advance(v,job)
end)
Events.OnTick.Add(function()
    for v,job in pairs(jobs) do advance(v,job) end
end)
