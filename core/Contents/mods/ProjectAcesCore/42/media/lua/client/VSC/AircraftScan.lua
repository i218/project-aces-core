-- Preserve the established client require path; shared simulation also uses
-- this index on dedicated servers. No second scanner or event registration.
require "VSC/AircraftIndex"
return VSC.AircraftScan
