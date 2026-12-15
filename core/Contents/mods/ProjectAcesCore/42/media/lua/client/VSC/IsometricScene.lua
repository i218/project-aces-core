require "VSC/Math"
VSC.IsometricScene={}
local S=VSC.IsometricScene
-- Own UI scene only. No writes to vehicles, players, physics or world squares.
-- Native depth textures are inserted BEFORE models, as in TileGeometryEditor.
function S.new(javaScene)
    assert(javaScene,"missing native UI scene")
    javaScene:fromLua1("setDrawGrid",false)
    javaScene:fromLua1("setDrawGridAxes",false)
    javaScene:fromLua1("setDrawGridPlane",false)
    javaScene:fromLua1("setDrawGeometry",false)
    javaScene:fromLua1("setView","UserDefined")
    javaScene:fromLua3("setViewRotation",30,-45,0)
    return {scene=javaScene,depth={},models={},complete=false}
end
function S.depth(record,id,texture,x,y,z)
    assert(type(id)=="string" and VSC.Math.finite(x) and VSC.Math.finite(y) and VSC.Math.finite(z))
    local key="depth_"..id
    if not record.depth[id] then
        record.scene:fromLua7("createDepthTexture",key,texture,0,0,64,128,0)
        record.depth[id]=key
    else record.scene:fromLua2("configDepthTexture",key,texture) end
    record.scene:fromLua4("setObjectPosition",key,x,y,z)
    record.scene:fromLua2("setObjectVisible",key,true)
end
function S.model(record,id,script)
    assert(type(id)=="string" and type(script)=="string")
    local key="model_"..id
    if record.models[id]~=script then
        if record.models[id] then record.scene:fromLua1("removeObject",key) end
        record.scene:fromLua2("createModel",key,script)
        record.models[id]=script
    end
    return key
end
function S.pose(record,key,position,rotation,scale)
    local scene=record.scene
    scene:fromLua1("getObjectTranslation",key):set(position.x,position.y,position.z)
    scene:fromLua1("getObjectRotation",key):set(rotation.x,rotation.y,rotation.z)
    scene:fromLua1("getObjectScale",key):set(scale.x,scale.y,scale.z)
end
function S.hideDepth(record)
    for _,key in pairs(record.depth) do record.scene:fromLua2("setObjectVisible",key,false) end
    record.complete=false
end
-- Caller supplies pack-reviewed transforms. Validate the entire replacement
-- before changing the scene; unknown attachments cannot produce half a plane.
function S.sync(record,assembly,poseFor)
    local poses={}
    for i,component in ipairs(assembly.components) do
        local position,rotation,scale=poseFor(component,assembly)
        if not VSC.Math.validVector(position) or not VSC.Math.validVector(rotation)
            or not VSC.Math.validVector(scale) then return false,"unsupported model pose" end
        poses[i]={position=position,rotation=rotation,scale=scale}
    end
    local live={}
    for i,component in ipairs(assembly.components) do
        local key=S.model(record,component.id,component.alias)
        local pose=poses[i]
        S.pose(record,key,pose.position,pose.rotation,pose.scale)
        record.scene:fromLua2("setObjectVisible",key,true)
        live[component.id]=true
    end
    local obsolete={}
    for id in pairs(record.models) do if not live[id] then obsolete[#obsolete+1]=id end end
    for _,id in ipairs(obsolete) do
        record.scene:fromLua1("removeObject","model_"..id)
        record.models[id]=nil
    end
    return true
end
function S.release(record)
    for id in pairs(record.models) do record.scene:fromLua1("removeObject","model_"..id) end
    for _,key in pairs(record.depth) do record.scene:fromLua1("removeObject",key) end
    record.models={};record.depth={};record.complete=false
end
function S.clearModels(record)
    for id in pairs(record.models) do record.scene:fromLua1("removeObject","model_"..id) end
    record.models={}
end
return S
