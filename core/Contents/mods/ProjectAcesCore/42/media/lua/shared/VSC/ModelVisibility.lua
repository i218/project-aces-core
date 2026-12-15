VSC=VSC or {}
VSC.ModelVisibility={states=setmetatable({},{__mode="k"}),masks=setmetatable({},{__mode="k"}),profiles=setmetatable({},{__mode="k"})}
local V=VSC.ModelVisibility
local function hidden(part,id)
    local mask=V.masks[part]
    local profile=V.profiles[part]
    return mask and (mask.all or id and mask.models and mask.models[id])
        or profile and (profile.all or profile.models and profile.models[id]) or false
end
local function applyOne(part,mask)
    if mask then
        if mask.all then part:setAllModelsVisible(false)
        else for id in pairs(mask.models or {})do part:setModelVisible(id,false)end end
    end
end
local function applyMask(part)
    applyOne(part,V.masks[part]);applyOne(part,V.profiles[part])
end
local function writeAll(part,visible)
    if not visible or hidden(part,nil)then
        part:setAllModelsVisible(false)
        return
    end
    local profile=V.profiles[part]
    local source=profile and profile.models and part:getScriptPart()
    if source then
        for index=0,source:getModelCount()-1 do
            local id=source:getModel(index):getId()
            part:setModelVisible(id,not hidden(part,id))
        end
        return
    end
    part:setAllModelsVisible(true)
    applyMask(part)
end
local function restore(part,state)
    if state.all~=nil then writeAll(part,state.all)end
    for id,value in pairs(state.models)do part:setModelVisible(id,value and not hidden(part,id))end
    if state.all==nil then applyMask(part)end
    state.revision=state.revision+1
end
-- Local diagnostic masks preserve the systems' requested visibility underneath.
function V.mask(part,mask)
    local state=V.states[part];if not state then return false end
    V.masks[part]=mask
    restore(part,state)
    return true
end
function V.profile(part,mask)
    if V.profiles[part]==mask then return end
    local state=V.states[part]
    V.profiles[part]=mask
    if state then restore(part,state)else applyMask(part)end
end
-- Observe only our own native visibility calls; no replacement of Java methods.
function V.all(part,visible)
    writeAll(part,visible)
    local old=V.states[part]
    local value=visible==true
    local hasOverrides=false
    if old then for _ in pairs(old.models) do hasOverrides=true;break end end
    if old and old.all==value and not hasOverrides then return end
    V.states[part]={all=value,models={},revision=(old and old.revision or 0)+1}
end
function V.set(part,id,visible)
    local state=V.states[part]
    if not state then state={models={},revision=0};V.states[part]=state end
    part:setModelVisible(id,visible and not hidden(part,id))
    if state.models[id]==(visible==true) then return end
    state.models[id]=visible==true
    state.revision=state.revision+1
end
function V.revision(part)
    local state=V.states[part]
    return state and state.revision or 0
end
local function appendMask(values,mask)
    if not mask then return end
    values[#values+1]='mask='..tostring(mask.all==true)
    for id in pairs(mask.models or {})do values[#values+1]='mask:'..id end
end
function V.signature(part)
    local state=V.states[part]
    if not state then return "unknown" end
    local values={state.all==nil and "unknown" or tostring(state.all)}
    appendMask(values,V.masks[part])
    appendMask(values,V.profiles[part])
    for id,value in pairs(state.models) do values[#values+1]=id.."="..tostring(value) end
    table.sort(values)
    return table.concat(values,"|")
end
function V.visible(part,id)
    if hidden(part,id)then return false end
    local state=V.states[part]
    if state and state.models[id]~=nil then return state.models[id] end
    -- Native isSetAllModelsVisible() is the SCRIPT default, not current state.
    -- Unobserved visibility remains unknown; never silently omit a native part.
    if state then return state.all end
    return nil
end
return V
