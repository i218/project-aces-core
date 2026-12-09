local lua="core/Contents/mods/ProjectAcesCore/42/media/lua/"

dofile("tests/AircraftLeaseTests.lua")
dofile(lua.."shared/VSC/Math.lua")
dofile(lua.."shared/VSC/Protocol.lua")
dofile(lua.."server/VSC/Authority.lua")
testAircraftLease()

dofile("tests/VehicleCargoRecovery.lua")
dofile(lua.."shared/VSC/VehicleCargo.lua")
testVehicleCargoRecovery()
