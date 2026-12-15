require "VSC/IsometricTerrain"
VSC.IsometricDepth={}
local D=VSC.IsometricDepth
-- Resolve assignments in the same base/mod precedence as the active game.
-- Never register or edit a tile, and never retain mutable game-owned pixels.
function D.resolver()
    local manager=TileDepthTextureManager.getInstance()
    local assignments=TileDepthTextureAssignmentManager.getInstance()
    local mods=getActivatedMods()
    local ids={}
    -- Native manager registers only mods which provide this file. Asking it
    -- about any other active mod dereferences null instead of returning nil.
    for i=0,mods:size()-1 do
        local id=mods:get(i)
        local reader=getModFileReader(id,"media/tileDepthTextureAssignments.txt",false)
        if reader then reader:close();ids[#ids+1]=id end
    end
    ids[#ids+1]="game"
    local cache={}
    return function(object)
        local sprite=object:getSprite()
        local name=sprite and sprite:getName()
        if not name or name=="" then return nil end
        local cached=cache[name]
        if cached~=nil then return cached~=false and cached or nil end
        local assigned
        for _,id in ipairs(ids) do
            local candidate=assignments:getAssignedTileName(id,name)
            if candidate and candidate~="" then assigned=candidate;break end
        end
        local tile=manager:getTextureFromTileName(assigned or name)
        local texture=tile and tile:getTexture()
        cache[name]=texture or false
        return texture
    end
end
return D
