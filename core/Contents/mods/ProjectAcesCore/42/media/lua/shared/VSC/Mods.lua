VSC=VSC or {}
-- Voluntary, session-local declarations. This is not loaded-mod verification or
-- aircraft registration, and it does not grant targeting/flight capabilities.
VSC.Mods=VSC.Mods or {}
local records={}
local function copy(record)return record and {id=record.id,name=record.name}or nil end
function VSC.Mods.register(id,info)
    assert(type(id)=='string'and id~='','mod registration needs an ID')
    assert(info==nil or type(info)=='table','mod information must be a table')
    local name=info and info.name or id
    assert(type(name)=='string'and name~='','mod display name must be a string')
    records[id]={id=id,name=name}
    return copy(records[id])
end
function VSC.Mods.get(id)return copy(records[id])end
function VSC.Mods.list()
    local result={}
    for _,record in pairs(records)do result[#result+1]=copy(record)end
    table.sort(result,function(a,b)return a.id<b.id end)
    return result
end
return VSC.Mods
