require "VSC/Math"
require "VSC/ModelVisibility"
VSC.IsometricAssembly={}
local A=VSC.IsometricAssembly
local M=VSC.Math
local function vec(v)return {x=M.number(v:x()),y=M.number(v:y()),z=M.number(v:z())}end
local function descriptor(model,part,id,catalog)
    local file=model:getFile()
    local entry=catalog[file] or catalog[string.gsub(file,"^Base%.","")]
    if not entry then return nil,"unmapped model "..tostring(file)end
    local parent,self=model:getAttachmentNameParent(),model:getAttachmentNameSelf()
    if (parent and parent~="") or (self and self~="") then return nil,"attachment transform not supported"end
    return {id=id,part=part,source=file,alias=entry.alias,model=model,contour=entry.contour,material=entry.material,
        offset=vec(model:getOffset()),rotation=vec(model:getRotate()),scale=model:getScale(),
        texture=entry.texture,invertX=entry.invertX,modelScale=entry.scale or 1}
end
-- Keep the instance's animated model reference; do not copy yesterday's pose.
function A.refresh(component)
    component.offset=vec(component.model:getOffset())
    component.rotation=vec(component.model:getRotate())
    component.scale=component.model:getScale()
    return component
end
function A.snapshot(vehicle,catalog)
    assert(vehicle and type(catalog)=="table","missing original aircraft assembly")
    local script=vehicle:getScript()
    local result={vehicle=vehicle,script=script,components={},parts={},scale=script:getModelScale()}
    -- Read the instance's current private script parts, including animated poses.
    local body,err=descriptor(script:getModel(),nil,"body",catalog)
    if not body then return nil,err end
    result.components[1]=body
    for i=0,vehicle:getPartCount()-1 do
        local part=vehicle:getPartByIndex(i)
        local source=part:getScriptPart()
        result.parts[#result.parts+1]={part=part,script=source,signature=VSC.ModelVisibility.signature(part)}
        if source then for j=0,source:getModelCount()-1 do
            local model=source:getModel(j)
            local visible=VSC.ModelVisibility.visible(part,model:getId())
            if visible==nil then return nil,"unobserved model visibility "..part:getId().."/"..model:getId() end
            if visible then
                local item,why=descriptor(model,part:getId(),part:getId().."/"..model:getId(),catalog)
                if not item then return nil,why end
                result.components[#result.components+1]=item
            end
        end end
    end
    local ranks={vsc_stencils=1,vsc_instruments=2,vsc_instruments_paged=2,vsc_glass=3,vsc_canopy_wear=4,vsc_exhaust=5,vsc_vortex=6}
    table.sort(result.components,function(a,b)
        if a.id=="body" then return b.id~="body" end
        if b.id=="body" then return false end
        local ra,rb=ranks[a.material] or 0,ranks[b.material] or 0
        if ra~=rb then return ra<rb end
        return a.id<b.id
    end)
    return result
end
function A.changed(snapshot)
    local vehicle=snapshot.vehicle
    if vehicle:getScript()~=snapshot.script or vehicle:getPartCount()~=#snapshot.parts
        or snapshot.script:getModelScale()~=snapshot.scale then return true end
    for i,entry in ipairs(snapshot.parts) do
        if vehicle:getPartByIndex(i-1)~=entry.part or entry.part:getScriptPart()~=entry.script
            or VSC.ModelVisibility.signature(entry.part)~=entry.signature then return true end
    end
    return false
end
return A
