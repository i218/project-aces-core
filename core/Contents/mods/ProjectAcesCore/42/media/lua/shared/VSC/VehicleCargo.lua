require "VSC/VehicleTransport"

VSC = VSC or {}
VSC.VehicleCargo = VSC.VehicleCargo or {}
local legacyFlightStates = {"C172FlightData","PA18FlightData","MWHFlightData","JetFlightData"}
-- All carriers share these reservations for the life of the active world.
local reservedVehicles = setmetatable({}, {__mode="k"})
local stageMarker="VSCVehicleCargoPending"
Events.OnInitGlobalModData.Add(function()
    reservedVehicles = setmetatable({}, {__mode="k"})
end)

-- A carrier provides persistent slot IDs, world-data and journal names. It owns
-- proximity, orientation, capacity and legacy formats. Never expose the slot
-- operations directly to client commands.
function VSC.VehicleCargo.new(options)
    local S = {}
    local pending, recovery, nextRecovery = {}, nil, 0
    local placementCache = {}

    -- Global ModData and the vehicle DB are saved independently. Persist a
    -- placement intent before spawning so an older world save cannot replay it.
    local function journalPath(receipt)
        assert(#receipt==36 and receipt:match("^[%x%-]+$"),"invalid cargo receipt")
        return options.journal.."/"..receipt..".txt"
    end

    local function readPlacement(path)
        local reader=getFileReader(path,false)
        if not reader then return nil,false end
        local line=reader:readLine()
        reader:close()
        return line,true
    end

    local function placement(receipt)
        if placementCache[receipt]==nil then
            local line,exists=readPlacement(journalPath(receipt))
            placementCache[receipt]=exists and (line or "placing") or false
        end
        return placementCache[receipt]
    end

    local function recordPlacement(receipt,line)
        local path=journalPath(receipt)
        local writer=getFileWriter(path,true,false)
        if not writer then return false end
        local ok=pcall(function() writer:writeln(line) end)
        local closed=pcall(function() writer:close() end)
        if not (ok and closed and readPlacement(path)==line) then
            placementCache[receipt]=nil
            return false
        end
        placementCache[receipt]=line
        return true
    end

    local function placementLocked(receipt)
        local line=placement(receipt)
        return line and line~="rolled back" and line~="loaded"
    end

    local function checkpoint(row,phase)
        return recordPlacement(row.receipt, string.format("%s %d %d %d %d",
            phase,row.x,row.y,row.level,row.sqlId or row.candidateId or 0))
    end

    local function key(car, slot)
        return tostring(car)..":"..tostring(slot)
    end

    local function records()
        return ModData.getOrCreate(options.records)
    end

    local function present(vehicle)
        if not vehicle or vehicle:isRemovedFromWorld() or not vehicle:getCurrentSquare() then return false end
        return getCell():getVehicles():contains(vehicle)
    end

    local function atDestination(vehicle,row)
        if not present(vehicle) then return false end
        local square=vehicle:getCurrentSquare()
        -- Stock addVehicleDebug starts at the tile origin. Core's native restore centers it.
        local offset=row.centered and .5 or 0
        return square:getZ()==row.level and math.floor(vehicle:getZ())==row.level
            and square:TreatAsSolidFloor() and not square:isWaterSquare()
            and (vehicle:getX()-row.x-offset)^2+(vehicle:getY()-row.y-offset)^2<.6^2
    end

    local function recoverLater(id)
        recovery = recovery or {}
        recovery[id] = recovery[id] or true
    end

    function S.status(car, slot)
        local id=key(car,slot)
        local row = records()[id]
        if not row then return "empty" end
        if row.phase == "loaded" and not placementLocked(row.receipt) then return row.receipt end
        if not pending[id] then recoverLater(id) end
        return "busy"
    end

    function S.script(car, slot)
        local row = records()[key(car,slot)]
        return row and row.state.portable.script
    end

    function S.metadata(car, slot, receipt, name)
        local row = records()[key(car,slot)]
        if row and row.receipt == receipt and row.metadata then return row.metadata[name] end
    end

    local function parked(vehicle)
        local data=vehicle:getModData()
        local saved=data.AviationCoreAirbornePersistenceV1
        if type(saved)=="table" and saved.airborne==true then return false end
        for _, key in ipairs(legacyFlightStates) do
            local state=data[key]
            if type(state)=="table" and type(state.mode)=="string" and state.mode~="GROUND" then return false end
        end
        local definition=VSC.Registry and VSC.Registry.get(vehicle)
        return not (definition and VSC.WaterDeck and VSC.WaterDeck.hasRiders(vehicle,definition))
    end

    function S.load(car, slot, vehicle, level, metadata)
        local id = key(car,slot)
        if records()[id] or reservedVehicles[vehicle] or vehicle and vehicle:getModData()[stageMarker] then return "busy" end
        if not present(vehicle) or vehicle:getCurrentSquare():getZ() ~= level
            or math.floor(vehicle:getZ()) ~= level or not vehicle:isStopped()
            or not vehicle:getCurrentSquare():TreatAsSolidFloor() or vehicle:getCurrentSquare():isWaterSquare()
            or vehicle:isEngineRunning() or vehicle:isEngineStarted()
            or vehicle:getVehicleTowing() or vehicle:getVehicleTowedBy()
            or (options.isAircraft(slot) and not parked(vehicle)) then return "unsafeAircraft" end
        for seat=0,vehicle:getMaxPassengers()-1 do
            if vehicle:getCharacter(seat) then return "unsafeAircraft" end
        end
        local ok,state = pcall(VSC.VehicleTransport.capture,vehicle)
        if not ok then print(options.log.." cargo capture: "..tostring(state));return "error" end
        local row = {phase="loading",receipt=getRandomUUID(),state=state,level=level,
            sourceId=vehicle.getSqlId and vehicle:getSqlId() or nil}
        if metadata then
            if type(metadata) ~= "table" then return "error" end
            row.metadata = {}
            for name, value in pairs(metadata) do
                local kind = type(value)
                if type(name) ~= "string"
                    or (kind ~= "boolean" and kind ~= "string" and kind ~= "number") then return "error" end
                row.metadata[name] = value
            end
        end
        records()[id] = row
        if VSCCheckpointVehicleCargo and not VSCCheckpointVehicleCargo() then
            records()[id]=nil
            return "error"
        end
        reservedVehicles[vehicle] = true
        local removed,err = pcall(vehicle.permanentlyRemove,vehicle)
        if not removed then
            print(options.log.." cargo removal: "..tostring(err))
            if present(vehicle) then
                records()[id] = nil
                reservedVehicles[vehicle] = nil
                return "error"
            end
        end
        pending[id] = {vehicle=vehicle, at=getTimestampMs()+500}
        return "busy"
    end

    local function clearance(x,y,level,heading,length,width)
        local cell = getCell()
        local span = math.ceil(length+width)
        local angle = math.rad(heading)
        local dx,dy = math.sin(angle),math.cos(angle)
        local tiles = {}
        for ty=y-span,y+span do
            for tx=x-span,x+span do
                local along = math.abs((tx-x)*dx+(ty-y)*dy)
                local across = math.abs((tx-x)*dy-(ty-y)*dx)
                if along<=length and across<=width then
                    local sq = cell:getGridSquare(tx,ty,level)
                    if not sq or not sq:TreatAsSolidFloor() or sq:isWaterSquare() or sq:isSolid() or sq:isSolidTrans()
                       or sq:isVehicleIntersecting() or sq:getMovingObjects():size()>0 then return end
                    local north, west = tiles[tx..":"..(ty-1)], tiles[(tx-1)..":"..ty]
                    if (north and sq:isSomethingTo(north)) or (west and sq:isSomethingTo(west)) then return end
                    tiles[tx..":"..ty]=sq
                end
            end
        end
        return cell:getGridSquare(x,y,level)
    end

    local function rollback(id, row, candidate)
        row.phase="removing"
        if row.candidateId then checkpoint(row,"removing") end
        local ok,err=pcall(candidate.permanentlyRemove,candidate)
        if not ok then
            print(options.log.." rollback removal: "..tostring(err))
            if present(candidate) then recoverLater(id); return end
        end
        pending[id]={vehicle=candidate,at=getTimestampMs()+500}
    end

    local function release(id,row)
        if not recordPlacement(row.receipt,"rolled back") then return false end
        row.phase="loaded"
        row.x,row.y,row.centered,row.sqlId,row.candidateId=nil,nil,nil,nil,nil
        if recovery then recovery[id]=nil end
        return true
    end

    local function commit(id,row)
        if row.x then
            if not checkpoint(row,"placed") then return false end
        elseif not recordPlacement(row.receipt,"placed") then return false end
        records()[id]=nil
        if recovery then recovery[id]=nil end
        return true
    end

    local function removedInSave(sqlId)
        return not (sqlId and sqlId>0 and VSCVehicleTransportRecord)
            or VSCVehicleTransportRecord(sqlId,nil)=="missing"
    end

    function S.unload(car, slot, receipt, x, y, level, heading, length, width)
        local id = key(car,slot)
        local row = records()[id]
        if not row then return "empty" end
        if not length or not width then return options.missingAircraft end
        if row.phase ~= "loaded" or row.receipt ~= receipt then return "busy" end
        if placementLocked(receipt) then return "busy" end
        if not getScriptManager():getVehicle(row.state.portable.script) then return options.missingAircraft end
        local square=clearance(x,y,level,heading,length,width)
        if not square then return "unsafeGround" end
        row.x,row.y,row.level=x,y,level
        if not checkpoint(row,"placing") then return "error" end
        row.phase="placing"
        local candidate,native
        local ok,err=pcall(function()
            candidate,native=VSC.VehicleTransport.spawn(row.state,square,heading,stageMarker,"pending."..receipt)
            if not candidate then return end
            reservedVehicles[candidate] = true
            local sqlId=candidate.getSqlId and candidate:getSqlId()
            if sqlId and sqlId>0 then row.candidateId=sqlId end
            assert(checkpoint(row,"placing"),"could not record the replacement vehicle")
            row.centered=native==true
            candidate:setPreviouslyEntered(true)
            if not native then candidate:setAngles(0,heading,0) end
            local intact,mismatch=VSC.VehicleTransport.restore(row.state,candidate,native)
            assert(intact,"restored vehicle differs from cargo: "..tostring(mismatch))
            if options.isAircraft(slot) then candidate:getModData().VSCFlightState = nil end
            if options.restored then options.restored(candidate) end
            local data=candidate:getModData()
            data[stageMarker]=nil
            data[options.marker]=receipt
            candidate:transmitModData()
            if native and VSCSaveVehicleTransport and VSCVehicleTransportSaved then
                row.sqlId=VSCSaveVehicleTransport(candidate)
                assert(row.sqlId>0,"unable to queue native vehicle save")
            end
        end)
        if not ok or not candidate then
            if candidate then
                rollback(id,row,candidate)
            elseif not ok or not release(id,row) then
                recoverLater(id)
            end
            print(options.log.." cargo placement: "..tostring(err))
            return "error"
        end
        pending[id]={vehicle=candidate,at=getTimestampMs()+1000}
        return "busy"
    end

    -- Recover only from an identified vehicle, an acknowledged rollback, or a
    -- database answer. A streamed-out vehicle is not evidence of removal.
    local function recover(id,row,vehicles,restarted)
        if row.phase=="loading" then
            if not row.sourceId or row.sourceId<1 then return end
            local source=vehicles.byId[row.sourceId]
            if source and source:getScriptName()==row.state.portable.script then
                records()[id]=nil -- The source survived; leave it in the world.
                return true
            end
            if placement(row.receipt)=="loaded"
                or VSCVehicleTransportRecord and VSCVehicleTransportRecord(row.sourceId,nil)=="missing" then
                row.phase="loaded"
                return true
            end
            return
        end

        local line=placement(row.receipt)
        if line=="rolled back" then
            row.phase="loaded"
            row.x,row.y,row.centered,row.sqlId,row.candidateId=nil,nil,nil,nil,nil
            return true
        end
        local phase,x,y,z,sqlId
        if line then phase,x,y,z,sqlId=line:match("^(%a+) (%-?%d+) (%-?%d+) (%-?%d+) (%d+)$") end
        if line=="placed" then phase="placed" end
        if x then row.x,row.y,row.level=tonumber(x),tonumber(y),tonumber(z) end
        local candidateId=row.sqlId or row.candidateId or tonumber(sqlId)
        if candidateId and candidateId<1 then candidateId=nil end
        local vehicle=vehicles.byReceipt[row.receipt]
        local db=candidateId and VSCVehicleTransportRecord
            and VSCVehicleTransportRecord(candidateId,row.receipt)
        if restarted and not candidateId and VSCFindVehicleTransportRecord then
            local found=VSCFindVehicleTransportRecord(row.receipt)
            if found~="missing" or phase=="placing" then db=found end
        end
        if phase~="removing" and row.phase~="removing" then
            if db=="marked" or (vehicle and vehicle:getScriptName()==row.state.portable.script) then
                return commit(id,row)
            end
            -- Lua already verified placement in this world. On an older save,
            -- honour the durable receipt even if the aircraft has since moved.
            if phase=="placed" then
                records()[id]=nil
                return true
            end
        end
        if row.x and (row.phase=="placing" or row.phase=="removing" or phase=="placing" or phase=="removing") then
            local staged=vehicles.staged[row.receipt]
            local partial=vehicle or staged or (candidateId and vehicles.byId[candidateId])
            if partial and partial:getScriptName()==row.state.portable.script
                and (vehicle or staged or atDestination(partial,row)) then
                reservedVehicles[partial]=true
                rollback(id,row,partial)
                return pending[id]~=nil
            end
            if not partial and db=="missing" then return release(id,row) end
        end
    end

    function S.tick(now)
        for id, job in pairs(pending) do
            if now>=job.at then
                local row = records()[id]
                local vehicle = job.vehicle
                if not row then
                    reservedVehicles[vehicle], pending[id] = nil, nil
                elseif row.phase=="loading" or row.phase=="removing" then
                    local sqlId=row.phase=="loading" and row.sourceId or row.candidateId
                    if vehicle:isRemovedFromWorld() and not present(vehicle) and removedInSave(sqlId) then
                        if row.phase=="loading" and recordPlacement(row.receipt,"loaded") then row.phase="loaded" end
                        if row.phase=="loaded" or release(id,row) then
                            reservedVehicles[vehicle], pending[id] = nil, nil
                        end
                    elseif not vehicle:isRemovedFromWorld() and now-job.at>15000 then
                        pending[id],reservedVehicles[vehicle]=nil,nil
                        recoverLater(id)
                    elseif vehicle:isRemovedFromWorld() then
                        job.at=now+1000
                    end
                elseif row.phase=="placing" then
                    if job.verified or atDestination(vehicle,row) and vehicle:getModData()[options.marker]==row.receipt then
                        job.verified=true
                        if not row.sqlId or VSCVehicleTransportSaved and VSCVehicleTransportSaved(row.sqlId,row.receipt) then
                            if commit(id,row) then reservedVehicles[vehicle], pending[id] = nil, nil end
                        else
                            job.at=now+1000
                        end
                    elseif present(vehicle) then
                        print(options.log.." refusing misplaced cargo at "..tostring(vehicle:getX())..","..
                            tostring(vehicle:getY())..","..tostring(vehicle:getZ()).." for "..row.x..","..row.y..","..row.level)
                        rollback(id,row,vehicle)
                    else
                        pending[id],reservedVehicles[vehicle]=nil,nil
                        recoverLater(id)
                    end
                end
            end
        end
        if recovery and now>=nextRecovery then
            nextRecovery=now+1000
            local vehicles={byId={},byReceipt={},staged={}}
            local cell=getCell()
            if not cell then return end
            local iter=cell:getVehicles():iterator()
            while iter:hasNext() do
                local vehicle=iter:next()
                local sqlId=vehicle:getSqlId()
                if sqlId>0 then vehicles.byId[sqlId]=vehicle end
                local data=vehicle:getModData()
                local receipt=data[options.marker]
                if receipt then vehicles.byReceipt[receipt]=vehicle end
                local staged=data[stageMarker]
                if type(staged)=="string" then vehicles.staged[staged:sub(9)]=vehicle end
            end
            local unresolved=false
            for id,restarted in pairs(recovery) do
                local row=records()[id]
                if not row or pending[id] or recover(id,row,vehicles,restarted=="restart") then recovery[id]=nil end
                if recovery[id] then unresolved=true end
            end
            if not unresolved then recovery=nil end
        end
    end

    Events.OnInitGlobalModData.Add(function()
        pending,placementCache,recovery,nextRecovery={},{},nil,0
        if isClient and isClient() then return end
        for id,row in pairs(records()) do
            if row.phase~="loaded" or placementLocked(row.receipt) then
                recoverLater(id)
                recovery[id]="restart"
            end
        end
    end)
    return S
end
