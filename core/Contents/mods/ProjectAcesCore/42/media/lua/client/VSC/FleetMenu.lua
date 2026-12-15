require "VSC/Fleet"
require "ISUI/ISContextMenu"
VSC.FleetMenu={}
local F=VSC.FleetMenu
function F.allowed(action)
    if action~='remove' and action~='recreate' and action~='anomalies' and action~='renewId' then return false end
    if isClient() then
        if not (isAdmin and isAdmin()) then return false end
        return action=="anomalies" or action=='renewId' or isDebugEnabled and isDebugEnabled()
    end
    return VSC.Fleet.allowed(getPlayer(),action)
end
function F.run(action)
    if not F.allowed(action) then return end
    if isClient() then sendClientCommand(getPlayer(),"VSCFleet","run",{action=action})
    else F.result=VSC.Fleet.submit(getPlayer(),action) end
end
function F.options(menu,debug)
    local actions=debug and {"remove","recreate"} or {"anomalies","renewId"}
    for _,action in ipairs(actions) do
        if F.allowed(action) then
            local label=getText("UI_VSC_Fleet_"..action)
            if action=='renewId' then
                local p=getPlayer and getPlayer();local v=p and p:getVehicle();local md=v and v:getModData()
                label=label..' #'..tostring(md and md.VSCFleetId or '?')
            end
            menu:addOption(label,action,F.run)
        end
    end
end
if not isClient() then VSC.Fleet.onReport=function(player,result)F.result=result end end
Events.OnServerCommand.Add(function(module,command,args)
    if module=="VSCFleet" and command=="result" then F.result=args;print("[VSC] fleet result done="..tostring(args.done).." queued="..tostring(args.queued).." skipped="..tostring(args.skipped).." failed="..tostring(args.failed).." fleetId="..tostring(args.fleetId)) end
end)
