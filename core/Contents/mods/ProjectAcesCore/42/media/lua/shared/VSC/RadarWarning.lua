require "VSC/Math"
VSC.RadarWarning = {tracks = {}, incoming = {}, lifetimeMs = 750}
local W, M = VSC.RadarWarning, VSC.Math

function W.receive(receiver, source, now)
    local tracks = W.tracks[receiver] or {}
    W.tracks[receiver] = tracks
    tracks[source] = now
end

function W.track(source, target)
    if not target then return end
    if isServer() then
        local pilot = target:getDriver()
        if pilot and instanceof(pilot, "IsoPlayer") then
            sendServerCommand(pilot, "VSCRadar", "track", {receiver = target:getId(), source = source:getId()})
        end
    else
        W.receive(target:getId(), source:getId(), getTimestampMs())
    end
end
function W.receiveMissile(receiver,source,position,now)
    if type(source)~='number'or not M.validVector(position)then return end
    local list=W.incoming[receiver]or {};W.incoming[receiver]=list
    list[source]={position=M.v(position.x,position.y,position.z),at=now}
end
function W.missile(shot)
    local now=getTimestampMs()
    if shot.warningAt and now>=shot.warningAt and now-shot.warningAt<200 then return end
    shot.warningAt=now
    if not shot.body or not shot.body.getId then return end
    local target=shot.target;local source=shot.body:getId()
    if isServer()then
        local pilot=target:getDriver()
        if pilot and instanceof(pilot,'IsoPlayer')then
            sendServerCommand(pilot,'VSCRadar','missile',{receiver=target:getId(),source=source,position=shot.position})
        end
    else W.receiveMissile(target:getId(),source,shot.position,now)end
end

function W.signal(source, receiverBody, now, receiverId)
    local missiles = VSC.Missiles
    local config = missiles and missiles.config(source)
    if not config or not config.radar or source:isRemovedFromWorld()
        or not source:isKeysInIgnition() or source:getBatteryCharge() <= 0 then return end
    local quality = missiles.radar(source, config)
    if quality <= 0 then return end
    local body = VSC.Cannon.body(source)
    local ray = M.sub(receiverBody.position, body.position)
    local distance = M.length(ray)
    local forward = M.rotate(body.orientation, M.v(0, 0, 1))
    if distance < 1 or distance > config.range * (.25 + .75 * quality)
        or M.dot(M.unit(ray), forward) < math.cos(config.acquireCone * (.5 + .5 * quality)) then return end
    if VSC.CannonWorld.trace(body.position, receiverBody.position, {vehicle = source}) then return end
    local localRay = M.rotate(M.conjugate(receiverBody.orientation), M.scale(ray, -1))
    local tracks = W.tracks[receiverId]
    local at = tracks and tracks[source:getId()]
    return {
        id = source:getId(),
        bearing = math.atan2(-localRay.x, localRay.z),
        tracking = at ~= nil and now >= at and now - at <= W.lifetimeMs,
    }
end

function W.read(vehicle, body, now)
    for receiver,tracks in pairs(W.tracks) do
        local active = false
        for source,at in pairs(tracks) do
            if now < at or now - at > W.lifetimeMs then tracks[source] = nil
            else active = true end
        end
        if not active then W.tracks[receiver] = nil end
    end
    local result = {contacts = {}, tracking = false}
    local missiles = VSC.Missiles
    if not missiles or not body then return result end
    for receiver,list in pairs(W.incoming)do
        local keep=false
        for source,signal in pairs(list)do
            if now<signal.at or now-signal.at>W.lifetimeMs then list[source]=nil
            else
                keep=true
                if receiver==vehicle:getId()then
                    local ray=M.rotate(M.conjugate(body.orientation),M.sub(signal.position,body.position))
                    result.contacts[#result.contacts+1]={id=source,bearing=math.atan2(-ray.x,ray.z),tracking=true,missile=true}
                    result.tracking=true
                end
            end
        end
        if not keep then W.incoming[receiver]=nil end
    end
    for _,source in ipairs(missiles.contacts(vehicle)) do
        local signal = W.signal(source, body, now, vehicle:getId())
        if signal then
            result.contacts[#result.contacts + 1] = signal
            result.tracking = result.tracking or signal.tracking
        end
    end
    return result
end

Events.OnGameStart.Add(function() W.tracks = {};W.incoming={} end)
return W
