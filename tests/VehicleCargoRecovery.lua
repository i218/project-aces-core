-- Run this fixture before VehicleCargo.lua, then call testVehicleCargoRecovery().
local save, journal, vehicles, database = {}, {}, {}, {}
local startup = {}
local spawned, now, nextId, nextReceipt = 0, 0, 0, 0
local refuse, failRestore, native, laggingSave, throwAfterSpawn, failJournalOpen

function require() end
function getTimestampMs() return now end
function getRandomUUID()
    nextReceipt=nextReceipt+1
    return string.format("%036d",nextReceipt)
end
Events={OnInitGlobalModData={Add=function(callback) startup[#startup+1]=callback end}}
ModData={getOrCreate=function(name)
    save[name]=save[name] or {}
    return save[name]
end}
function getFileReader(path)
    if journal[path] then
        return {readLine=function() return journal[path] end,close=function() end}
    end
end
function getFileWriter(path)
    if failJournalOpen then return nil end
    return {writeln=function(_,line) journal[path]=line end,close=function() end}
end

local floor={getZ=function() return 0 end,TreatAsSolidFloor=function() return true end,
    isWaterSquare=function() return false end,isSolid=function() return false end,
    isSolidTrans=function() return false end,isVehicleIntersecting=function() return false end,
    isSomethingTo=function() return false end,getMovingObjects=function() return {size=function() return 0 end} end}
function getCell()
    return {getGridSquare=function() return floor end,getVehicles=function()
        return {
            contains=function(_,v) return vehicles[v.id]==v end,
            iterator=function()
                local list,index={},0
                for _,v in pairs(vehicles) do list[#list+1]=v end
                return {hasNext=function() return index<#list end,next=function()
                    index=index+1
                    return list[index]
                end}
            end,
        }
    end}
end
function getScriptManager() return {getVehicle=function() return true end} end

local function vehicle()
    nextId=nextId+1
    local v={id=nextId,data={fuel=42}, x=12, y=17}
    function v:getScriptName() return "Base.F16" end
    function v:getSqlId() return self.id end
    function v:getZ() return 0 end
    function v:getX() return self.x end
    function v:getY() return self.y end
    function v:getModData() return self.data end
    function v:getCurrentSquare() return floor end
    function v:isRemovedFromWorld() return self.removed==true end
    function v:isStopped() return true end
    function v:getMaxPassengers() return 0 end
    function v:isEngineStarted() return false end
    function v:isEngineRunning() return false end
    function v:getVehicleTowing() end
    function v:getVehicleTowedBy() end
    function v:setPreviouslyEntered() end
    function v:setAngles() end
    function v:transmitModData() end
    function v:permanentlyRemove()
        self.removed=true
        vehicles[self.id],database[self.id]=nil,nil
    end
    vehicles[v.id]=v
    return v
end

local last
VSC={VehicleTransport={
    capture=function(v) return {portable={script=v:getScriptName()}, fuel=v.data.fuel} end,
    spawn=function(_,_,_,marker,stage)
        if refuse then return nil end
        spawned=spawned+1
        last=vehicle()
        last.data[marker]=stage
        if throwAfterSpawn then error("interruption inside placement") end
        if native then last.x,last.y=12.5,17.5 end
        return last,native
    end,
    restore=function(state,v)
        v.data.fuel=state.fuel
        return not failRestore
    end,
}}
function VSCSaveVehicleTransport(v)
    database[v.id]="present"
    return v.id
end
function VSCVehicleTransportSaved(id)
    return not laggingSave and database[id]~=nil
end

function testVehicleCargoRecovery()
    local service=VSC.VehicleCargo.new({records="Highway", journal="HighwayPlacements",
        marker="receipt", log="[test]", isAircraft=function() return true end})
    local function tick(elapsed) now=now+elapsed; service.tick(now) end
    local function restart() for _, callback in ipairs(startup) do callback() end end
    local function load(id)
        assert(service.load(id,0,vehicle(),0)=="busy")
        tick(600)
        local receipt=service.status(id,0)
        assert(#receipt==36)
        return receipt
    end
    local function unload(id,receipt) return service.unload(id,0,receipt,12,17,0,180,2,2) end

    local receipt=load(1)
    refuse=true
    assert(unload(1,receipt)=="error" and service.status(1,0)==receipt and spawned==0)
    restart()
    assert(service.status(1,0)==receipt and spawned==0)
    refuse=false
    failRestore=true
    assert(unload(1,receipt)=="error" and spawned==1)
    restart()
    VSCVehicleTransportRecord=function(id) return database[id] or "missing" end
    tick(1100)
    assert(service.status(1,0)==receipt and spawned==1)
    failRestore=false
    VSCVehicleTransportRecord=nil
    assert(unload(1,receipt)=="busy" and last.data.fuel==42 and last.data.receipt==receipt)
    local interrupted=save.Highway["1:0"]
    restart()
    tick(1100)
    assert(service.status(1,0)=="empty" and unload(1,receipt)=="empty" and spawned==2)
    save.Highway["1:0"]=interrupted -- Older ModData after a confirmed placement.
    vehicles[last.id]=nil
    restart()
    tick(1100)
    assert(service.status(1,0)=="empty" and unload(1,receipt)=="empty" and spawned==2)

    local loading=vehicle()
    loading.permanentlyRemove=function() end
    assert(service.load(2,0,loading,0)=="busy")
    restart()
    tick(1100)
    assert(service.status(2,0)=="empty" and vehicles[loading.id]==loading)

    receipt=load(3)
    native,laggingSave=true,true
    assert(unload(3,receipt)=="busy")
    tick(2000)
    tick(16000)
    assert(service.status(3,0)=="busy")
    laggingSave=false
    tick(1100)
    assert(service.status(3,0)=="empty" and spawned==3)

    receipt=load(4)
    assert(unload(4,receipt)=="busy")
    database[last.id]="marked"
    vehicles[last.id]=nil -- The restored aircraft is saved in an unloaded chunk.
    VSCVehicleTransportRecord=function(id) return database[id] or "missing" end
    restart()
    tick(1100)
    assert(service.status(4,0)=="empty" and unload(4,receipt)=="empty" and spawned==4)

    native,VSCVehicleTransportRecord=false,nil
    receipt=load(5)
    throwAfterSpawn=true
    assert(unload(5,receipt)=="error" and spawned==5)
    restart()
    tick(1100)
    tick(1100)
    assert(service.status(5,0)==receipt and vehicles[last.id]==nil)
    throwAfterSpawn=false
    assert(unload(5,receipt)=="busy")
    tick(1100)
    assert(service.status(5,0)=="empty" and unload(5,receipt)=="empty" and spawned==6)

    local original=vehicle()
    VSCCheckpointVehicleCargo=function() return false end
    assert(service.load(6,0,original,0)=="error")
    assert(vehicles[original.id]==original and service.status(6,0)=="empty")
    VSCCheckpointVehicleCargo=nil
    assert(service.load(6,0,original,0)=="busy")
    tick(600)
    receipt=service.status(6,0)
    failJournalOpen=true
    assert(unload(6,receipt)=="error" and service.status(6,0)==receipt and spawned==6)
    failJournalOpen=false
    assert(unload(6,receipt)=="busy" and unload(6,receipt)=="busy" and spawned==7)
    tick(1100)
    assert(service.status(6,0)=="empty" and unload(6,receipt)=="empty" and spawned==7)
    print("PASS vehicle cargo recovery, failed checkpoints and repeated unload")
end
