require "VSC/PrivateContactScript"
VSC.ContactCatalog={}
local C=VSC.ContactCatalog
-- Filter only these UI choices, not ScriptManager or another aircraft's definition.
function C.filter(combo)
    local selected=combo.options[combo.selected];local selectedKey=selected and (selected.data or selected.text)
    local options,seen={},{}
    for _,option in ipairs(combo.options) do
        local key=option.data or option.text
        if not VSC.PrivateContactScript.isInternalName(key) and not seen[key] then
            seen[key]=true;options[#options+1]=option
        end
    end
    combo.options=options;combo.selected=1
    for i,option in ipairs(options) do if (option.data or option.text)==selectedKey then combo.selected=i;break end end
end
local function wrap(class,method,field)
    if not class or not class[method] then return end
    C.wrapped=C.wrapped or {}
    local key=tostring(class)..method
    if C.wrapped[key]==class[method] then return end
    local original=class[method]
    class[method]=function(self,...) original(self,...);C.filter(self[field]) end
    C.wrapped[key]=class[method]
end
function C.install()
    wrap(ISSpawnVehicleUI,"populateList","vehicleComboBox")
    wrap(EditAttachment,"fillVehicleCombo","comboVehicle")
end
-- Do not load debug editors on ordinary clients. Hook classes when the game loads them.
if Events.OnGameBoot then Events.OnGameBoot.Add(C.install) end
Events.OnTick.Add(C.install)
return C
