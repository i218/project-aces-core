-- Only simulation-sensitive callbacks bypass optional event shedding.
-- Keep one stable engine callback per key when a Lua file is reloaded.
VSC=VSC or {}
VSC.CoreEvents=VSC.CoreEvents or {entries={}}
local C=VSC.CoreEvents
function C.add(event,id,fn)
    assert(event=="OnTick" or event=="OnPlayerUpdate","unsupported critical event")
    assert(type(id)=="string" and id~="" and type(fn)=="function","invalid critical callback")
    local entries=C.entries[event] or {};C.entries[event]=entries
    local entry=entries[id]
    if entry then entry.fn=fn;return end
    entry={fn=fn}
    entry.dispatch=function(...) return entry.fn(...) end
    entries[id]=entry;entry.route="pending"
    local gate=LetMeDrive and LetMeDrive.Gate
    if gate and type(gate.addRaw)=="function" then
        -- Do not fall back after an uncertain registration failure: that could
        -- attach the same physical solver twice. Missing API uses vanilla below.
        gate.addRaw(event,entry.dispatch);entry.route="LetMeDrive"
    else
        assert(Events and Events[event] and type(Events[event].Add)=="function","event unavailable")
        Events[event].Add(entry.dispatch);entry.route="native"
    end
end
return C
