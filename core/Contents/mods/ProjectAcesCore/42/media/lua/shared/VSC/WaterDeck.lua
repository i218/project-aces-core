require "VSC/WaterState"
VSC.WaterDeck=VSC.WaterDeck or {live={}}
local D,M=VSC.WaterDeck,VSC.Math
D.spriteName="VSCWaterDeck";D.spriteId=1980164001
function D.sprite()
    local manager=getSpriteManager("")
    local sprite=manager:getNamedMap():get(D.spriteName)
    if not sprite then
        -- AddSprite loads a texture but does not assign IsoSprite.name. The old
        -- second call mistook our own nameless sprite for another mod's sprite.
        -- Never overwrite a genuinely occupied numeric ID.
        for id=D.spriteId,D.spriteId+255 do
            local existing=manager:getSprite(id)
            if not existing then sprite=manager:AddSprite(D.spriteName,id);break end
            if existing:getName()==D.spriteName then sprite=existing;break end
        end
        if not sprite then error("No free aircraft water-deck sprite ID") end
        if not isServer() then sprite:LoadFrameExplicit("media/textures/VSCWaterDeck.png") end
    end
    sprite:setName(D.spriteName)
    sprite:getProperties():set(IsoFlagType.solidfloor)
    return sprite
end
function D.points(v,d)
    local cells={};local temp=Vector3f.new()
    for _,b in ipairs(d.water.deck) do
        for x=b.xmin,b.xmax,.5 do for z=b.zmin,b.zmax,.5 do
            local p=v:getWorldPos(x,0,z,temp);local px,py=math.floor(p:x()),math.floor(p:y())
            cells[px..":"..py]={x=px,y=py,z=d.water.deckFloor}
        end end
    end
    -- Integer fallback floors must not make a movable NO STEP surface walkable.
    -- Conservatively omit every tile touched by a projected no-step triangle.
    local excluded=d.walkSurfaces and d.walkSurfaces.noStep or {}
    for i=1,#excluded,9 do
        local minx,miny,maxx,maxy=math.huge,math.huge,-math.huge,-math.huge
        for j=0,2 do
            local p=v:getWorldPos(excluded[i+j*3],excluded[i+j*3+1],excluded[i+j*3+2],temp)
            minx=math.min(minx,p:x());maxx=math.max(maxx,p:x());miny=math.min(miny,p:y());maxy=math.max(maxy,p:y())
        end
        for x=math.floor(minx),math.floor(maxx) do for y=math.floor(miny),math.floor(maxy) do cells[x..":"..y]=nil end end
    end
    return cells
end
-- Batch removal must also protect people standing on a wing/rescue deck,
-- not just passengers recorded in native seats. Conservative near-top check.
function D.hasRiders(v,d)
    local o=v:getWorldPos(0,0,0,Vector3f.new())
    local function near(p)
        if not p or p:isDead() or p:getVehicle() then return false end
        local h=p:getZ()*d.physics.heightScale-o:z()*d.physics.heightScale
        return h>=-.2 and h<=2 and (p:getX()-o:x())^2+(p:getY()-o:y())^2<81
    end
    if isServer() and getOnlinePlayers then
        local players=getOnlinePlayers();for i=0,players:size()-1 do if near(players:get(i)) then return true end end
    elseif getNumActivePlayers and getSpecificPlayer then
        for i=0,getNumActivePlayers()-1 do if near(getSpecificPlayer(i)) then return true end end
    end
    return false
end
function D.clear(v)
    local state=VSC.WaterState.get(v);local key=state and state.deckKey or tostring(v:getId());local list=D.live[key]
    if not list then return end
    for _,o in ipairs(list) do local sq=o:getSquare();if sq then sq:transmitRemoveItemFromSquare(o);sq:setSolidFloorCached(false);sq:RecalcProperties() end end
    D.live[key]=nil
end
function D.ensure(v,d)
    if not d.water or not d.water.deck then return end
    local state=VSC.WaterState.get(v);if not state or not state.floating then return end
    local cell=getCell();local sprite=D.sprite();local key=state.deckKey or tostring(v:getId());local list={}
    local points=D.points(v,d)
    for _,o in ipairs(D.live[key] or {}) do
        local sq=o:getSquare()
        if sq and not points[sq:getX()..":"..sq:getY()] then sq:transmitRemoveItemFromSquare(o);sq:setSolidFloorCached(false);sq:RecalcProperties() end
    end
    for _,p in pairs(points) do
        -- Never create chunks or overwrite a real floor/building.
        local ground=cell:getGridSquare(p.x,p.y,0)
        if ground and ground:isWaterSquare() then
            local sq=cell:getOrCreateGridSquare(p.x,p.y,p.z)
            local objects=sq:getObjects();local found
            for i=0,objects:size()-1 do
                local obj=objects:get(i)
                if obj:getModData().VSCWaterDeck==key then found=obj;break end
            end
            if not found and not sq:TreatAsSolidFloor() then
                found=IsoObject.new(cell,sq,sprite);found:getModData().VSCWaterDeck=key
                sq:AddTileObject(found);sq:setSolidFloorCached(false);sq:RecalcAllWithNeighbours(true)
                found:transmitCompleteItemToClients()
            end
            if found then list[#list+1]=found end
        end
    end
    D.live[key]=list
end
-- Preserve only our own tagged floor objects. No vanilla water/bridge properties change.
function D.tick()
    if isClient() then return end
    local cell=getCell();if not cell then return end
    local it=cell:getVehicles():iterator()
    while it:hasNext() do local v=it:next();local d=VSC.Registry.get(v)
        if d then
            local ok,err=pcall(D.ensure,v,d)
            if not ok and D.error~=tostring(err) then D.error=tostring(err);print("[VSC] water deck: "..D.error) end
            VSC.WaterState.guard(v)
        end
    end
end
function D.rebind(square)
    local objects=square:getObjects();local changed=false
    for i=0,objects:size()-1 do local o=objects:get(i)
        if o:hasModData() and type(o:getModData().VSCWaterDeck)=="string" then o:setSprite(D.sprite());changed=true end
    end
    if changed then square:setSolidFloorCached(false);square:RecalcProperties() end
end
if not D.hooked then
    D.hooked=true
    if Events.LoadGridsquare then Events.LoadGridsquare.Add(D.rebind) end
    if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(D.sprite) end
    if Events.OnGameStart then Events.OnGameStart.Add(D.sprite) end
end
return D
