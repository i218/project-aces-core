require "VSC/AircraftTeleport"
require "VSC/CoreEvents"
require "VSC/PhysicsAdapter"
require "ISUI/Maps/ISWorldMap"
require "ISUI/ISInventoryPage"
local T=VSC.AircraftTeleport
function T.releaseLootSelection(vehicle)
    for i=0,3 do
        local player=getSpecificPlayer(i)
        local loot=player and player:getVehicle()==vehicle and getPlayerLoot and getPlayerLoot(i)
        local pane=loot and loot.inventoryPane
        local inventory=pane and pane.inventory
        local part=inventory and inventory:getVehiclePart()
        if part and (not part:getVehicle() or part:getVehicle()==vehicle) then
            local floor=ISInventoryPage.GetFloorContainer(i)
            if floor then
                pane.lastinventory=floor
                loot:setNewContainer(floor)
            end
        end
    end
end
function T.request(map,x,y)
    local player=map.character or getSpecificPlayer(0)
    local v=player and player:getVehicle()
    local cell=getCell()
    local args={vehicleId=v and v:getId(),x=x,y=y,nativeHold=VSCHoldAircraftTeleport~=nil,
        targetLoaded=cell and cell:getGridSquare(math.floor(x),math.floor(y),0)~=nil and true or false}
    local checked=T.validate(player,args);if not checked then return end
    if isClient() then sendClientCommand(player,"VSCAircraftTeleport","request",args)
    else T.apply(v,T.message(v,x,y)) end
end
local original=ISWorldMap.onRightMouseUp
function ISWorldMap:onRightMouseUp(x,y)
    local result=original(self,x,y)
    local player=self.character or getSpecificPlayer(0)
    if not T.allowed(player) then return result end
    local v=player:getVehicle();if not v or not VSC.Registry.get(v) then return result end
    local context=getPlayerContextMenu(0)
    local label=getText("IGUI_ZombiePopulation_TeleportHere")
    local wx,wy=self.mapAPI:uiToWorldX(x,y),self.mapAPI:uiToWorldY(x,y)
    local native=context and context:getOptionFromName(label)
    -- The native handler returns true for both symbol actions and real menus.
    -- Match its fresh teleport entry, rather than adding to an older context menu.
    if not native or native.target~=self or native.param1~=wx or native.param2~=wy
        or context:getOptionFromName(getText("UI_VSC_TeleportAircraft")) then return result end
    if T.destination(wx,wy) then
        context:insertOptionAfter(label,getText("UI_VSC_TeleportAircraft"),self,T.request,wx,wy)
    end
    return result
end
Events.OnServerCommand.Add(function(module,command,args)
    if module~="VSCAircraftTeleport" or type(args)~="table" then return end
    if command=="prepare" and T.destination(args.x,args.y) then
        local cell=getCell()
        for i=0,3 do
            local p=getSpecificPlayer(i);local v=p and p:getVehicle()
            if v and v:getId()==args.vehicleId then
                local loaded=cell and cell:getGridSquare(math.floor(args.x),math.floor(args.y),0)~=nil
                sendClientCommand(p,module,"prepared",{vehicleId=args.vehicleId,token=args.token,ready=VSCHoldAircraftTeleport~=nil or loaded==true})
            end
        end
    elseif command=="move" then
        local v=getVehicleById(args.vehicleId)
        if not v then for i=0,3 do
            local p=getSpecificPlayer(i);local seated=p and p:getVehicle()
            if seated and seated:getId()==args.vehicleId then v=seated;break end
        end end
        if v then T.apply(v,args) end
    elseif command=="result" and not args.ok then
        local known={denied=true,seat=true,towing=true,riders=true,busy=true,cancelled=true,
            destination_timeout=true,crew_changed=true,client_support_required=true,server_support_required=true}
        local reason=known[args.reason] and getText("UI_VSC_TeleportError_"..args.reason) or tostring(args.reason)
        print("[VSC] "..getText("UI_VSC_TeleportRejected",reason))
    end
end)
VSC.CoreEvents.add("OnTick","VSC/AircraftTeleport",function()
    for v in pairs(T.pending) do T.resume(v) end
end)
for _,name in ipairs({"OnMainMenuEnter","OnDisconnect","OnGameStart"}) do
    if Events[name] then Events[name].Add(T.clear) end
end
