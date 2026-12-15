require "VSC/ModelVisibility"
require "VSC/AircraftSystems"
require "VSC/AircraftScan"
local cache=setmetatable({},{__mode="k"})
local nextPoll=0
-- Also covers failed/disabled animation adapters, without depending on Java.
Events.OnTick.Add(function()
    local at=getTimestampMs()
    if at<nextPoll and nextPoll-at<=250 then return end
    nextPoll=at+250
    local cell=getCell();if not cell then return end
    for _,vehicle in ipairs(VSC.AircraftScan.list())do
        local systems=VSC.AircraftSystems.get(vehicle);local config=systems and systems.gearVisuals
        if config then
            local S=config.state
            S.support(vehicle)
            local record=VSC and VSC.MotionAdapter and VSC.MotionAdapter.records[vehicle:getId()]
            if not record or record.failed then
                local states=cache[vehicle] or {};cache[vehicle]=states
                for _,group in ipairs(config.motion) do
                    if group.visibleParts or (group.retraction and group.retraction.hideWhenStowed) then
                        local part=vehicle:getPartById(group.part)
                        local visible=S.visible(vehicle,group)
                        if part and states[group.part]~=visible then
                            VSC.ModelVisibility.all(part,visible);states[group.part]=visible
                        end
                    end
                end
            else cache[vehicle]=nil end
        end
    end
end)
