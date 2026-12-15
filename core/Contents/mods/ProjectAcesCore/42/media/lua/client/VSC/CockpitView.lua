VSC=VSC or {};VSC.CockpitView={}
-- Installed Viewpoint.View.next() reports the NEXT view: "third" means first-person now.
-- Unknown/absent APIs conservatively freeze cockpit animation; they never stop instruments.
function VSC.CockpitView.active(vehicle)
    local player=getPlayer and getPlayer()
    if not player or player:getVehicle()~=vehicle then return false end
    local api=Viewpoint and Viewpoint.View
    if not api or not api.next then return false end
    local ok,nextView=pcall(api.next)
    return ok and nextView=="third"
end
return VSC.CockpitView
