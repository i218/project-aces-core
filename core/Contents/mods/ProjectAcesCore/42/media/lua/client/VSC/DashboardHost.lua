require "VSC/Dashboard"
VSC.DashboardHost={}
local function bindPZVR(panel)
    local ui,api=PZVRHandUI,VrApi
    if not ui or type(ui.source)~="function" or not api or not api.status
        or not api.vehicleWindow or not api.interiorVehicleWindow or api.status()~="VR_ACTIVE" then return end
    if ui.source==panel.vscVRSource then return end
    local original=ui.source
    local function source(window,...)
        local anchor
        if window==panel then anchor="dashboard"
        elseif window and (window==panel.conditionPanel or window==panel.menuPanel) then anchor="interior" end
        if anchor and VrApi==api and api.status()=="VR_ACTIVE" then
            local player=getPlayer and getPlayer()
            local vehicle=panel.vscVehicle
            if vehicle and player and not player:isDead() and player:getVehicle()==vehicle and vehicle:getDriver()==player then
                return nil,vehicle,anchor
            end
        end
        return original(window,...)
    end
    panel.vscVRSource=source
    ui.source=source
end

function VSC.DashboardHost.bind(HUD)
    local D=VSC.Dashboard
    HUD.createChildren=D.createChildren
    HUD.onGainJoypadFocus=function(self,data)self.joypadData=data;D.padSelect(self,self.padIndex or 7)end
    HUD.onLoseJoypadFocus=function(self,data)self.joypadData=nil;for _,b in pairs(self.buttons)do b.joypadFocused=false end end
    HUD.onJoypadDown=D.padDown
    HUD.onJoypadDirLeft=function(self)D.padMove(self,-1)end
    HUD.onJoypadDirRight=function(self)D.padMove(self,1)end
    HUD.onJoypadDirUp=function(self)D.padMove(self,-1)end
    HUD.onJoypadDirDown=function(self)D.padMove(self,1)end
    -- Native UIElement draws children between prerender and render. Paint the
    -- opaque panel before its buttons, including their current labels/state.
    HUD.prerender=D.render
    HUD.render=function()end
    -- Bottom anchoring replaces free vertical dragging. Data continue updating
    -- while folded; only the presentation changes.
    HUD.onMouseDown=function()return false end
    local panel
    local function update()
        local player=getPlayer and getPlayer();local vehicle=player and player:getVehicle()
        for n=0,(getNumActivePlayers and getNumActivePlayers() or 1)-1 do VSC.DashboardGuard.step(n) end
        local active=vehicle and not player:isDead() and not VSC.DetachedBodies.profile(vehicle) and vehicle:getDriver()==player and VSC.Registry.get(vehicle) and VSC.Runtime.vehicleId==vehicle:getId()
        if active and not panel then
            panel=HUD:new(0,0,552,121);panel:initialise();panel:addToUIManager();D.panel=panel
        end
        if panel then
            panel.vscVehicle=active and vehicle or nil
            panel:setVisible(active~=nil and active~=false)
            if active then
                bindPZVR(panel)
                D.step(panel)
            else
                if panel.joypadData and setJoypadFocus then setJoypadFocus(panel.playerNum,nil)end
                if panel.conditionPanel then panel.conditionPanel:setVisible(false) end
                if panel.menuPanel then panel.menuPanel:setVisible(false)end
                D.data=nil;D.vehicle=nil;D.nextSnapshot=nil
            end
        end
    end
    Events.OnTick.Add(update)
    D.update=update
end
return VSC.DashboardHost
