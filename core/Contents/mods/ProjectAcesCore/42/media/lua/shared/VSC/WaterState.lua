require "VSC/Math"
require "VSC/Registry"
VSC.WaterState=VSC.WaterState or {}
local S=VSC.WaterState
function S.part(v)
    if not VSC.Registry.get(v) then return end
    return v:getPartById("Engine")
end
function S.get(v)
    local p=S.part(v);return p and p:getModData().VSCWater
end
function S.mark(v,mode)
    local p=S.part(v);if not p then return end
    local old=p:getModData().VSCWater or {}
    old.wet=true;old.floating=old.floating or mode==1
    -- Old pre-impact checkpoints must not revive a downward flight after reload.
    if v.getModData then v:getModData().VSCFlightState=nil end
    if VSC.FlightPersistence then VSC.FlightPersistence.pending[v]=nil end
    if mode==1 then
        old.deckKey=old.deckKey or tostring(getTimestampMs())..":"..tostring(v:getId())
    end
    -- A running engine may finish its present run after an arcade bounce only.
    old.keepRunning=mode==2 and v:isEngineRunning() and not old.floating
    old.schema=1;p:getModData().VSCWater=old
    v:transmitPartModData(p)
    return old
end
function S.repaired(v,before,after)
    local p=S.part(v);local s=S.get(v)
    if p and s and s.wet and after>before then
        s.wet=false;s.keepRunning=false;v:transmitPartModData(p);return true
    end
    return false
end
function S.blocked(v) local s=S.get(v);return s and s.wet==true or false end
function S.guard(v)
    local s=S.get(v);if not s or not s.wet then return end
    if not v:isEngineRunning() then
        if s.keepRunning then s.keepRunning=false;v:transmitPartModData(S.part(v)) end
    elseif s.floating or not s.keepRunning then v:shutOff() end
end
return S
