require "VSC/IsometricOcclusion"
require "VSC/IsometricScene"
VSC.IsometricTerrain={}
local T,O,M=VSC.IsometricTerrain,VSC.IsometricOcclusion,VSC.Math
-- Read loaded cells only. The caller owns the cache and supplies the native
-- depth lookup; this collector never requests chunks or changes world tiles.
function T.collect(cell,bounds,options,depthFor)
    local result={complete=true,boxes={},tiles={},work=0}
    local cap=options.maxSquares or 2048
    local objectCap=options.maxObjects or 4096
    local objectsRead=0
    local function box(x0,x1,y0,y1,z0,z1)
        result.boxes[#result.boxes+1]={xmin=x0,xmax=x1,ymin=y0,ymax=y1,zmin=z0,zmax=z1}
    end
    local lo=math.floor(bounds.ymin/O.HEIGHT_SCALE)
    local hi=math.floor(bounds.ymax/O.HEIGHT_SCALE)
    for x=math.floor(bounds.xmin),math.floor(bounds.xmax) do
        for z=math.floor(bounds.zmin),math.floor(bounds.zmax) do
            result.work=result.work+1
            if result.work>cap then result.complete=false;result.reason="budget";return result end
            local chunk=cell:getChunkForGridSquare(x,z,0)
            if not chunk then result.complete=false;result.reason="unloaded"
            else
                local bottom=M.number(chunk:getMinLevel())
                local top=M.number(chunk:getMaxLevel())
                if not bottom or not top or bottom>top then
                    result.complete=false;result.reason="metadata"
                else
                    for level=math.max(lo,bottom),math.min(hi,top) do
                        result.work=result.work+1
                        if result.work>cap then result.complete=false;result.reason="budget";return result end
                        local square=cell:getGridSquare(x,z,level)
                        -- An absent square in a loaded chunk is empty space.
                        if square then
                            local y=level*O.HEIGHT_SCALE
                            local objects=square:getObjects()
                            for i=0,objects:size()-1 do
                                objectsRead=objectsRead+1
                                if objectsRead>objectCap then result.complete=false;result.reason="objects";return result end
                                local object=objects:get(i)
                                local props=object:getProperties()
                                if props then
                                    if props:has(IsoFlagType.collideN) then box(x,x+1,y,y+O.HEIGHT_SCALE,z-.025,z+.025) end
                                    if props:has(IsoFlagType.collideW) then box(x-.025,x+.025,y,y+O.HEIGHT_SCALE,z,z+1) end
                                    if props:has(IsoFlagType.solidfloor) then box(x,x+1,y-.025,y+.025,z,z+1) end
                                    if props:has(IsoFlagType.solid) then box(x,x+1,y,y+O.HEIGHT_SCALE,z,z+1) end
                                end
                                local structural=props and (props:has(IsoFlagType.collideN) or props:has(IsoFlagType.collideW)
                                    or props:has(IsoFlagType.solidfloor) or props:has(IsoFlagType.solid))
                                local texture=(not options.structuralOnly or structural) and depthFor(object)
                                if texture then
                                    result.tiles[#result.tiles+1]={id=x..":"..z..":"..level..":"..i,texture=texture,x=x,y=y,z=z}
                                elseif structural then
                                    result.complete=false;result.reason="depth"
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    -- Native depth sprites use painter order (GL_ALWAYS), like world tiles.
    -- Far structural tiles precede near tiles; floors precede their upper storeys.
    table.sort(result.tiles,function(a,b)
        local da,db=a.x+a.z+a.y*O.direction.y,b.x+b.z+b.y*O.direction.y
        if da~=db then return da<db end
        return a.id<b.id
    end)
    return O.index(result)
end
function T.apply(scene,snapshot,origin)
    assert(snapshot.complete==true,"incomplete terrain must not replace native rendering")
    assert(M.validVector(origin),"invalid real aircraft origin")
    VSC.IsometricScene.hideDepth(scene)
    for i,tile in ipairs(snapshot.tiles) do
        -- Pool by slot, never by world coordinate: a long flight must not leave
        -- one native scene object behind for every tile it has passed.
        VSC.IsometricScene.depth(scene,tostring(i),tile.texture,tile.x-origin.x,tile.y-origin.y,tile.z-origin.z)
    end
    scene.complete=true
end
return T
