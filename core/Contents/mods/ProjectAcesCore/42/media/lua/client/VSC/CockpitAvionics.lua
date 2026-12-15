require "VSC/Navigation"
require "VSC/RadarWarning"
require "VSC/AvionicsAdapter"
require "VSC/CockpitView"
require "VSC/ModelVisibility"
require "VSC/AircraftSystems"

VSC.CockpitAvionics = {records = {}, readings = setmetatable({}, {__mode = "k"}), failed = {}}
local A, M, V = VSC.CockpitAvionics, VSC.Math, VSC.ModelVisibility

local function profile(vehicle)
    local systems = VSC.AircraftSystems.get(vehicle)
    return systems and systems.cockpitAvionics
end

function A.sample()
    if isGamePaused() then return end
    local player = getPlayer()
    local vehicle = player and player:getVehicle()
    if not profile(vehicle) or vehicle:getDriver() ~= player then return end
    local now = getTimestampMs()
    local previous = A.readings[vehicle]
    if previous and now >= previous.at and now - previous.at < 200 then return end
    local reading = VSC.AvionicsAdapter.get(vehicle)
    if not reading or now - reading.timestampMs > 1000 then
        A.readings[vehicle] = nil
        return
    end
    local navigation = VSC.Navigation.calculate(reading, previous and previous.navigation.reference)
    local warning = {contacts = {}, tracking = false}
    if navigation.ready then
        local observed = VSC.AvionicsAdapter.records[vehicle]
        warning = VSC.RadarWarning.read(vehicle, observed and observed.body, now)
    end
    A.readings[vehicle] = {at = now, navigation = navigation, warning = warning, mode = reading.lightingMode}
end

local function digits(value, count, angle)
    if not M.finite(value) then return {} end
    if angle then value = math.deg(value) % 360 end
    value = math.floor(math.abs(value) + .5)
    if angle then value = value % 360 end
    if value >= 10 ^ count then return {} end
    local result = {}
    for i = count, 1, -1 do
        result[i] = value % 10
        value = math.floor(value / 10)
    end
    return result
end

function A.models(reading, config)
    if not reading or not reading.navigation.ready then return {} end
    local nav, result = reading.navigation, {faceL = true, faceR = true}
    local values = {
        east = nav.east, north = nav.north, heading = nav.heading, track = nav.track,
        speed = nav.speed and nav.speed * 1.943844492, altitude = nav.altitude,
        referenceBearing = nav.referenceBearing,
        referenceDistance = nav.referenceDistance and nav.referenceDistance / 1000,
    }
    for _,field in ipairs(config.fields) do
        local cells = digits(values[field.name], field.count, field.angle)
        for index, digit in ipairs(cells) do result[field.name .. index .. "d" .. digit] = true end
    end
    if nav.east < 0 then result.eastMinus = true end
    if nav.north < 0 then result.northMinus = true end
    if nav.altitude < 0 then result.altitudeMinus = true end
    local status = reading.warning.tracking and "tracking" or (#reading.warning.contacts > 0 and "scanning" or "clear")
    result[status] = true
    for _,contact in ipairs(reading.warning.contacts) do
        local sector = math.floor((contact.bearing % (2 * math.pi)) / (2 * math.pi) * 12 + .5) % 12
        local search, track = "search" .. sector, "track" .. sector
        if contact.tracking then result[track] = true; result[search] = nil
        elseif not result[track] then result[search] = true end
    end
    return result
end

function A.install(vehicle, config)
    local record = {vehicle = vehicle, parts = {}}
    local text = {"vehicle VSCCockpitAvionicsPrivate {"}
    for _,mode in ipairs({"Day", "Night"}) do
        local id = config[mode]
        local part = vehicle:getPartById(id)
        if not part then return end
        record.parts[#record.parts + 1] = {part = part, original = part:getScriptPart(), mode = mode}
        text[#text + 1] = "part " .. id .. " { category = nodisplay,"
        for name,model in pairs(config.models) do
            text[#text + 1] = "model " .. name .. " { file = " .. model .. mode .. ", scale = 1, }"
        end
        text[#text + 1] = "}"
    end
    text[#text + 1] = "}"
    local script = VehicleScript.new()
    script:setModule(vehicle:getScript():getModule())
    script:InitLoadPP("VSCCockpitAvionicsPrivate")
    script:Load("VSCCockpitAvionicsPrivate", table.concat(text, "\n"))
    record.script = script
    for _,entry in ipairs(record.parts) do
        V.all(entry.part, false)
        entry.part:setScriptPart(script:getPartById(entry.part:getId()))
    end
    if VSCRegisterAircraftInstrument then
        for _,texture in ipairs(config.textures or {}) do VSCRegisterAircraftInstrument(texture) end
    end
    return record
end

function A.restore(record)
    for _,entry in ipairs(record.parts) do
        V.all(entry.part, false)
        entry.part:setScriptPart(entry.original)
    end
    if VSC.CockpitLighting then VSC.CockpitLighting.records[record.vehicle] = nil end
end

function A.frame()
    local player = getPlayer()
    local vehicle = player and player:getVehicle()
    local config = profile(vehicle)
    local active = config and vehicle:getDriver() == player and not vehicle:isRemovedFromWorld()
        and VSC.CockpitView.active(vehicle)
    for v,record in pairs(A.records) do
        if v ~= vehicle or not active then A.restore(record); A.records[v] = nil end
    end
    if not active or A.failed[vehicle] then return end
    local record = A.records[vehicle]
    if not record then
        record = A.install(vehicle, config)
        if not record then return end
        A.records[vehicle] = record
    end
    local reading = A.readings[vehicle]
    if reading and getTimestampMs() - reading.at > 1000 and not isGamePaused() then reading = nil end
    local models = A.models(reading, config)
    local names = {}
    for name in pairs(models) do names[#names + 1] = name end
    table.sort(names)
    local signature = table.concat(names, ":")
    for _,entry in ipairs(record.parts) do
        local show = reading and reading.mode == (entry.mode == "Day" and 1 or 2)
        local desired = show and signature or ""
        if entry.signature ~= desired or entry.revision ~= V.revision(entry.part) then
            V.all(entry.part, false)
            if show then for name in pairs(models) do V.set(entry.part, name, true) end end
            entry.signature = desired
            entry.revision = V.revision(entry.part)
        end
    end
end

function A.reset()
    for _,record in pairs(A.records) do A.restore(record) end
    A.records = {}
    A.failed = {}
    A.readings = setmetatable({}, {__mode = "k"})
end

Events.OnTick.Add(A.sample)
Events.OnPostRender.Add(function()
    local ok, error = pcall(A.frame)
    if not ok then
        local player = getPlayer()
        local vehicle = player and player:getVehicle()
        A.reset()
        if vehicle then A.failed[vehicle] = true end
        print("[VSC] cockpit avionics: " .. tostring(error))
    end
end)
Events.OnGameStart.Add(A.reset)
Events.OnMainMenuEnter.Add(A.reset)
Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "VSCRadar" or (command ~= "track" and command ~= "missile") or type(args) ~= "table" then return end
    local player = getPlayer()
    local vehicle = player and player:getVehicle()
    if vehicle and profile(vehicle) and vehicle:getDriver() == player and args.receiver == vehicle:getId()
        and type(args.source) == "number" then
        if command=='missile'then VSC.RadarWarning.receiveMissile(args.receiver,args.source,args.position,getTimestampMs())
        else VSC.RadarWarning.receive(args.receiver, args.source, getTimestampMs())end
    end
end)
return A
