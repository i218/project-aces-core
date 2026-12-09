-- Load this fixture before Math, Protocol and Authority, then run testAircraftLease().
function require() end
function isServer() return true end
local clock, command, tick = 1000
function getTimestampMs() return clock end
Events={
    OnClientCommand={Add=function(fn) command=fn end},
    OnTick={Add=function(fn) tick=fn end},
}

local sent={}
function sendServerCommand(target, commandOrModule, payloadOrCommand, payload)
    sent[#sent+1]={command=payload and payloadOrCommand or commandOrModule, data=payload or payloadOrCommand}
end

VSC={
    Registry={get=function(v) return v.definition end},
    Motion={valid=function(t) return type(t)=="table" end},
    EnginePower={records={},accept=function(v,p)
        VSC.EnginePower.records[v]=p
    end},
    Parking={set=function(v,enabled) v.parking=enabled end,get=function(v) return v.parking end},
    FlightPersistence={reconnect=function() return "checkpoint" end,accept=function() end},
}

local function player()
    return {getVehicle=function(p) return p.vehicle end,isDead=function(p) return p.dead==true end}
end

local function board(p)
    local v={driver=p,id=42,definition={motion=true},data={}}
    function v:getDriver() return self.driver end
    function v:getId() return self.id end
    function v:getModData() return self.data end
    p.vehicle=v
    return v
end

function testAircraftLease()
    local pilot=player()
    local first=board(pilot)
    local function request(name,p,sequence,parking)
        command("VSC",name,p,{version=1,vehicleId=42,sequence=sequence,
            enabled=true,bench=false,parking=parking,targets={}})
    end

    request("lease",pilot,5)
    request("lease",pilot,6)
    request("motion",pilot,9)
    request("motion",pilot,8)
    assert(#sent==2 and sent[1].data.flight=="checkpoint" and sent[2].data.epoch==1)
    assert(VSC.EnginePower.records[first]==pilot)

    -- Native IDs are reused. The pilot can remain the same Lua object.
    local replacement=board(pilot)
    request("motion",pilot,10)
    request("parking",pilot,10,true)
    assert(#sent==2 and VSC.EnginePower.records[replacement]==nil and not replacement.parking)
    request("lease",pilot,0,true)
    assert(not replacement.parking and VSC.EnginePower.records[first]==nil)
    request("parking",pilot,1,true)
    request("parking",pilot,1,false)
    assert(replacement.parking and #sent==4)
    request("motion",pilot,0)
    assert(sent[5].data.epoch==2)

    pilot.dead=true
    clock=clock+200
    request("parking",pilot,1,false)
    request("motion",pilot,1)
    tick()
    assert(replacement.parking and #sent==5 and VSC.EnginePower.records[replacement]==nil)

    -- Reconnect uses a distinct player object. Cached requests from the old
    -- session still name the same short vehicle ID.
    local rejoined=player()
    rejoined.vehicle=replacement
    replacement.driver=rejoined
    request("lease",rejoined,0)
    assert(sent[6].data.flight=="checkpoint")
    pilot.dead=false
    request("motion",pilot,12)
    request("parking",pilot,4,false)
    assert(#sent==6)
    request("motion",rejoined,0)
    assert(sent[7].data.epoch==3)

    clock=clock+VSC.Protocol.leaseMs
    request("motion",rejoined,1)
    tick()
    assert(#sent==7 and VSC.EnginePower.records[replacement]==nil)
    request("lease",rejoined,2)
    request("motion",rejoined,0)
    rejoined.vehicle=nil
    tick()
    assert(#sent==9 and VSC.EnginePower.records[replacement]==nil)
    print("PASS aircraft lease lifecycle, ID reuse, duplicate and stale requests")
end
