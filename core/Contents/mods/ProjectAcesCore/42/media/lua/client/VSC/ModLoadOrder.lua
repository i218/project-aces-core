require "OptionScreens/ModSelector/ModLoadOrderPanel"
-- B42's order editor inserts absent optional predecessors into its active list.
-- Filter only optional hints owned by Core/dependent packs; retain every require.
local panel=ModSelector.ModLoadOrderPanel
if panel.vscOptionalOrder then return end
panel.vscOptionalOrder=true
local original=panel.getLoadAfterAndRequire
function panel:getLoadAfterAndRequire(info)
    local requires=info:getRequire()
    local required={};local owned=info:getId()=="ProjectAcesCore"
    if requires then
        for i=0,requires:size()-1 do
            local id=requires:get(i);required[id]=true
            if id=="ProjectAcesCore" then owned=true end
        end
    end
    local result=original(self,info)
    if not owned then return result end
    local active={}
    for _,row in ipairs(self.modList.items) do active[row.item.modId]=true end
    local filtered,seen={},{}
    for _,id in ipairs(result) do
        if (active[id] or required[id]) and not seen[id] then
            filtered[#filtered+1]=id;seen[id]=true
        end
    end
    return filtered
end
