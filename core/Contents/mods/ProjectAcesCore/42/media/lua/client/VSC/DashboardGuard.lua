-- Instance-local gate, applied after installed dashboard mods have loaded.
-- Ordinary cars/passengers delegate to their existing modded implementations.
require "VSC/Registry"
require "VSC/DetachedBodies"
VSC.DashboardGuard={instances=setmetatable({},{__mode='k'})}
local G=VSC.DashboardGuard
function G.owns(playerNum)
    local p=getSpecificPlayer and getSpecificPlayer(playerNum or 0)
    local v=p and p:getVehicle()
    return v and (VSC.DetachedBodies.profile(v) or VSC.Registry.get(v)) and true or false
end
function G.watch(panel,playerNum)
    if not panel then return end
    local record=G.instances[panel] or {};G.instances[panel]=record
    for _,name in ipairs({'setVisible','prerender','render','update'}) do
        local original=panel[name]
        if type(original)=='function' and (not record[name] or original~=record[name]) then
            local method=name
            local wrapper=function(self,...)
                if G.owns(playerNum) then
                    if method=='setVisible' then return original(self,false) end
                    if self.setVisible then self:setVisible(false) end
                    return
                end
                return original(self,...)
            end
            record[name]=wrapper;panel[name]=wrapper
        end
    end
    if G.owns(playerNum) and panel.setVisible then panel:setVisible(false) end
end
function G.step(playerNum)
    if getPlayerVehicleDashboard then G.watch(getPlayerVehicleDashboard(playerNum or 0),playerNum) end
end
return G
