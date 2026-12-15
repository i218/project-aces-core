require "Vehicles/ISUI/ISUI3DScene"
require "VSC/AircraftSystems"
require "VSC/IsometricPose"
require "VSC/IsometricDepth"
require "VSC/IsometricScene"
require "VSC/IsometricOutline"
VSC.IsometricOverlay={}
local H,M,A,S,T,O,P=VSC.IsometricOverlay,VSC.Math,VSC.IsometricAssembly,VSC.IsometricScene,VSC.IsometricTerrain,VSC.IsometricOcclusion,VSC.IsometricPose
local Panel=ISUI3DScene:derive("VSCIsometricAircraft")
function Panel:onMouseDown()return false end
function Panel:onMouseUp()return false end
function Panel:onMouseMove()return false end
function Panel:onMouseWheel()return false end
function Panel:prerender()end
function Panel:render()
    if self.outlineOwner and H.active and H.terrain and H.profile then
        local index=H.index
        local drop=H.body.position.y-O.presentationHeight(H.body.position.y)
        VSC.IsometricOutline.draw(H.assembly,H.body,H.terrain,H.profile.contours,function(point)
            return isoToScreenX(index,point.x,point.z,(point.y-drop)/O.HEIGHT_SCALE)-self.x,
                isoToScreenY(index,point.x,point.z,(point.y-drop)/O.HEIGHT_SCALE)-self.y
        end,function(x0,y0,x1,y1,state)
            local r,g,b=.2,.85,1
            if state=="intersection" then r,g,b=1,.55,.16 end
            self:drawLine(nil,x0,y0,x1,y1,1,1,r,g,b)
        end)
    end
end
function H.isometric()
    if VSCIsIsometricView then return VSCIsIsometricView() end
    if Viewpoint then
        local api=Viewpoint.View
        if not api or not api.next then return false end
        local ok,nextView=pcall(api.next)
        return ok and nextView=="first"
    end
    return true
end
function H.restore()
    local held=H.held;H.held=nil
    if held then
        held.vehicle:setAlpha(held.index,held.alpha)
        held.vehicle:setTargetAlpha(held.index,held.target)
    end
end
function H.close()
    H.restore()
    for _,tile in ipairs(H.panels or {}) do
        S.release(tile.record)
        tile.panel:removeFromUIManager()
    end
    H.panels=nil;H.vehicle=nil;H.assembly=nil;H.syncedAssembly=nil;H.terrain=nil;H.resolver=nil;H.active=false
end
function H.layout(tile,body,index)
    local panel=tile.panel
    local h=O.presentationHeight(body.position.y)/O.HEIGHT_SCALE
    local x=isoToScreenX(index,body.position.x,body.position.z,h)
    local y=isoToScreenY(index,body.position.x,body.position.z,h)
    local dx=isoToScreenX(index,body.position.x+1,body.position.z,h)-x
    local scene=panel.javaObject
    local measured=scene:sceneToUIX(1,0,0)-scene:sceneToUIX(0,0,0)
    assert(M.finite(dx) and dx>0 and measured>0,"invalid isometric viewport")
    local width=math.floor(panel.width*dx/measured/2+.5)*2
    if math.abs(width-panel.width)>.01 then panel:setWidth(width);panel:setHeight(width) end
    local cx,cy=tile.column==0 and width or 0,tile.row==0 and width or 0
    scene:fromLua2("dragView",cx-scene:sceneToUIX(0,0,0),cy-scene:sceneToUIY(0,0,0))
    panel:setX(math.floor(x+.5)-cx);panel:setY(math.floor(y+.5)-cy)
end
function H.modelPose(component,assembly,body)
    local position,rotation,scale=P.component(component,assembly,body)
    -- UI-only shader restores Z before projection; it is a lighting channel,
    -- never an actual deformation or a write to the aircraft's model instance.
    scale.z=scale.z*(H.light or 1)
    return position,rotation,scale
end
function H.prepare()
    H.restore();H.active=false
    for _,tile in ipairs(H.panels or {}) do tile.panel:setVisible(false) end
    local player=getPlayer and getPlayer()
    local vehicle=player and player:getVehicle()
    local systems=VSC.AircraftSystems.get(vehicle)
    local profile=systems and systems.isometric
    -- Bridge owns a separate accurate world pass. This feature never needs it,
    -- and must not compete with it or with Viewpoint's first/third-person views.
    local luaMode=VSC.CockpitDebug and VSC.CockpitDebug.luaPresentation
    if not profile or (VSCRegisterAircraftRender and not luaMode) or not H.isometric()
        or (not luaMode and VSC.Settings and VSC.Settings.luaIsometric and not VSC.Settings.luaIsometric())
        or (getNumActivePlayers and getNumActivePlayers()>1) then
        if H.panels then H.close() end
        return
    end
    local body=P.read(vehicle,O.HEIGHT_SCALE,H.temp or Vector3f.new())
    if body.position.y<=O.displayHeight then if H.panels then H.close() end;return end
    if H.vehicle~=vehicle then
        H.close();H.vehicle=vehicle;H.temp=Vector3f.new()
        H.resolver=VSC.IsometricDepth.resolver()
        H.panels={};H.createdAt=getTimestampMs()
        -- Stock UI zoom cannot go below 1. Four adjacent viewports retain its
        -- native depth scale and cover the entire aircraft through a full roll.
        for row=0,1 do for column=0,1 do
            local panel=Panel:new(0,0,1800,1800);panel:initialise();panel:instantiate()
            panel.background=false;panel:addToUIManager();panel:setVisible(false)
            panel.javaObject:fromLua1("setZoom",1)
            H.panels[#H.panels+1]={panel=panel,record=S.new(panel.javaObject),row=row,column=column}
        end end
        -- World presentation belongs below maps, inventory and flight controls.
        -- Reverse insertion preserves the quarter/outline submission order.
        for i=#H.panels,1,-1 do H.panels[i].panel:backMost() end
    end
    if not H.assembly or A.changed(H.assembly) then
        local assembly,why=A.snapshot(vehicle,profile.models)
        if not assembly then H.reason=why;return end
        H.assembly=assembly
    end
    local now=getTimestampMs()
    local terrain=H.terrain
    if not terrain or now<terrain.at or now-terrain.at>=200 or M.length(M.sub(body.position,terrain.origin))>2 then
        local radius=profile.radius or 11;local distance=16
        local p=body.position
        terrain=T.collect(getCell(),{xmin=p.x-radius,xmax=p.x+radius+distance,
            zmin=p.z-radius,zmax=p.z+radius+distance,ymin=p.y-radius,ymax=p.y+radius+distance*O.direction.y},
            {maxSquares=16384,maxObjects=8192,structuralOnly=true},H.resolver)
        terrain.at=now;terrain.origin=p;terrain.distance=distance
        H.terrain=terrain
    end
    if not terrain.complete then H.reason=terrain.reason;return end
    if H.syncedAssembly~=H.assembly then
        for _,tile in ipairs(H.panels) do
            S.clearModels(tile.record)
            local okay,why=S.sync(tile.record,H.assembly,function(c,a)return H.modelPose(c,a,body)end)
            if not okay then H.reason=why;return end
        end
        H.syncedAssembly=H.assembly
    end
    -- Let the editor camera's initial view interpolation settle before replacing
    -- any native draw. Mesh loading is shared with the already spawned aircraft.
    if now-H.createdAt<500 then H.reason="warming";return end
    for _,tile in ipairs(H.panels) do tile.panel:setVisible(true) end
    local index=player:getPlayerNum()
    H.held={vehicle=vehicle,index=index,alpha=vehicle:getAlpha(index),target=vehicle:getTargetAlpha(index)}
    vehicle:setAlpha(index,0)
    H.panels[#H.panels].panel.outlineOwner=true
    H.active=true;H.body=body;H.profile=profile;H.index=index;H.reason=nil
end
function H.update()
    local ok,err=pcall(H.prepare)
    if not ok then
        H.restore()
        for _,tile in ipairs(H.panels or {}) do tile.panel:setVisible(false) end
        H.active=false;H.reason=tostring(err)
        if H.error~=H.reason then H.error=H.reason;print("[VSC] Lua isometric fallback: "..H.reason) end
    end
end
function H.refresh()
    if not H.active then return end
    -- OnRenderTick runs AFTER GameWindow.renderInternal in B42. It arms the
    -- next world pass; OnPreUIDraw refreshes the image against THIS camera frame.
    local ok,err=pcall(function()
        local player=getPlayer()
        if not player or player:getVehicle()~=H.vehicle or not H.isometric() then H.close();return end
        local body=P.read(H.vehicle,O.HEIGHT_SCALE,H.temp)
        local square=H.vehicle:getCurrentSquare()
        local light=square and square:getLightInfo(player:getPlayerNum())
        H.light=light and M.clamp(light:getR()*.2126+light:getG()*.7152+light:getB()*.0722,.04,1) or 1
        for _,tile in ipairs(H.panels) do
            assert(S.sync(tile.record,H.assembly,function(c,a)return H.modelPose(c,a,body)end))
            T.apply(tile.record,H.terrain,body.position)
            H.layout(tile,body,player:getPlayerNum())
        end
        H.body=body
    end)
    if not ok then
        H.close();H.reason=tostring(err)
        if H.error~=H.reason then H.error=H.reason;print("[VSC] Lua isometric frame: "..H.reason) end
    end
end
Events.OnRenderTick.Add(H.update)
Events.OnPostRender.Add(H.restore)
Events.OnPreUIDraw.Add(H.refresh)
Events.OnGameStart.Add(H.close)
return H
