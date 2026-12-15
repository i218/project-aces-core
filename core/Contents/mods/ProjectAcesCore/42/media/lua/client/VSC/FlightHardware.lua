require "VSC/Math"
VSC.FlightHardware={}
local P,M=VSC.FlightHardware,VSC.Math
local controls
local bindings={}
local capture
local pedals={"yaw","left","right"}
local axes={"pitch","roll","twist","throttle"}
local buttons={"gear","brake","view","level","afterburner"}
local configured
local buttonState={}
local leverSample,leverTarget

function P.reset()
    buttonState={}
    leverSample,leverTarget=nil,nil
end

local function parse(value)
    local guid,axis,rest,sign=tostring(value or ""):match("^([%x]+):(%d+):([%d%.%-]+):([%+%-])$")
    rest,axis=tonumber(rest),tonumber(axis)
    if not guid or #guid~=32 or not axis or axis<1 or axis>32
        or not M.finite(rest) or rest< -1 or rest>1 then return nil end
    return {guid=guid:lower(),axis=axis,rest=rest,sign=sign=="+" and 1 or -1}
end

local function parseButton(value)
    local guid,index=tostring(value or ""):match("^([%x]+):(%d+)$")
    index=tonumber(index)
    if not guid or #guid~=32 or not index or index<1 or index>128 then return end
    return {guid=guid:lower(),index=index}
end

local function value(axes,binding,signed)
    local device=binding and axes[binding.guid]
    local raw=device and device[binding.axis]
    if not M.finite(raw) then return nil end
    local delta=(M.clamp(raw,-1,1)-binding.rest)*binding.sign
    local range=delta<0 and 1+binding.rest*binding.sign or 1-binding.rest*binding.sign
    if range<.05 then return 0 end
    local normalized=M.clamp(delta/range,signed and -1 or 0,1)
    local dead= signed and .035 or .025
    local magnitude=math.max(0,math.abs(normalized)-dead)/(1-dead)
    return normalized<0 and -magnitude or magnitude
end

function P.refresh()
    if not controls then return end
    configured=false
    P.reset()
    for _,action in ipairs(pedals) do
        bindings[action]=parse(controls:getOption("pedals_"..action):getValue())
        configured=configured or bindings[action]~=nil
    end
    for _,action in ipairs(axes) do
        bindings[action]=parse(controls:getOption("stick_"..action):getValue())
        configured=configured or bindings[action]~=nil
    end
    for _,action in ipairs(buttons) do
        bindings[action]=parseButton(controls:getOption("stick_"..action):getValue())
        configured=configured or bindings[action]~=nil
    end
end

local function throttle(input,position,runtime)
    if position==nil or not runtime or runtime.parkingBrake or input.throttleHeld or input.zero or input.reverse then
        leverSample,leverTarget=nil,nil
        return
    end
    if VSC.Settings.orient("throttle",1)<0 then position=1-position end
    local current=M.clamp(runtime.throttle,0,1)
    if leverTarget==nil and (math.abs(position-current)<=.06
        or leverSample and (leverSample-current)*(position-current)<=0) then
        leverTarget=position
    end
    local moved=leverSample~=nil and (math.abs(position-leverSample)>=.015 or position~=leverSample and (position==0 or position==1))
    if moved or leverSample==nil then leverSample=position end
    if leverTarget~=nil and moved then leverTarget=position end
    if leverTarget~=nil and (not runtime.autopilot or moved) then
        input.throttleTarget=leverTarget
        input.reverse=false
    end
end

function P.merge(input,player,runtime)
    if not VSCReadFlightPedalAxes or not configured then return input end
    local gamepad=VSC.Gamepad
    if gamepad and gamepad.context then
        local _,_,_,data=gamepad.context()
        if data and data.focus then P.reset();return input end
    end
    local sample=VSCReadFlightPedalAxes()
    if not sample then P.reset();return input end
    local pitch=value(sample,bindings.pitch,true)
    local roll=value(sample,bindings.roll,true)
    local twist=value(sample,bindings.twist,true)
    local lever=value(sample,bindings.throttle,false)
    local pedalYaw=value(sample,bindings.yaw,true)
    if pitch~=nil then input.pitch=VSC.Settings.orient("pitch",pitch) end
    if roll~=nil then input.roll=VSC.Settings.orient("roll",roll) end
    local yaw=pedalYaw==nil and twist or pedalYaw
    if yaw~=nil then input.yaw=VSC.Settings.orient("yaw",yaw) end
    input.toeBrakeLeft=value(sample,bindings.left,false)
    input.toeBrakeRight=value(sample,bindings.right,false)
    input.pedals=pedalYaw~=nil or input.toeBrakeLeft~=nil or input.toeBrakeRight~=nil
    input.flightstick=pitch~=nil or roll~=nil or twist~=nil or lever~=nil
    throttle(input,lever,runtime)
    for _,action in ipairs(buttons) do
        local binding=bindings[action]
        local device=binding and sample[binding.guid]
        local states=device and device.buttons
        if states then
            input.flightstick=true
            local down=states[binding.index]==true
            local ready=buttonState[action]==false
            if action=="brake" then
                input.brake=input.brake or down and (ready or buttonState[action]=="held")
            elseif action=="afterburner" and down and (ready or buttonState[action]=="held") then
                if runtime and runtime.throttle>=1 and (input.throttleTarget==nil or input.throttleTarget>=1)
                    and not input.zero and input.throttleDelta==0 then input.throttleDelta=1 end
            elseif down and ready and player then
                gamepad.runAction(player,action)
            end
            if not down then buttonState[action]=false
            elseif ready or buttonState[action]=="held" then buttonState[action]="held" end
        else buttonState[action]=nil end
    end
    return input
end

local function finishCapture()
    if not capture then return end
    local button=controls:getOption(capture.id.."_capture").element
    if button then button:setTitle(getText(capture.label)) end
    capture=nil
end

local function captureInput(_,button,id,label,kind)
    if not VSCReadFlightPedalAxes then return end
    finishCapture()
    capture={id=id,label=label,kind=kind,deadline=getTimestampMs()+10000}
    if button then button:setTitle(getText("UI_VSC_FlightHardwareWaiting")) end
end

local function storeCapture(binding)
    local option=controls:getOption(capture.id)
    if option.element then option.element:setText(binding) else option:setValue(binding) end
    finishCapture()
end

local function tick()
    if not capture then return end
    local panel=MainOptions and MainOptions.instance
    if not panel or not panel:getIsVisible() or getTimestampMs()>capture.deadline then finishCapture();return end
    local sample=VSCReadFlightPedalAxes()
    if not sample then return end
    if not capture.baseline then capture.baseline=sample;return end
    if capture.kind=="button" then
        local binding
        for id,device in pairs(sample) do
            local initial=capture.baseline[id]
            for index in pairs(device.buttons or {}) do
                if initial and initial.buttons and not initial.buttons[index] then
                    if binding then return end
                    binding=id..":"..tostring(index)
                end
            end
        end
        if binding then storeCapture(binding) end
        return
    end
    local best,fallback=0,0
    local guid,axis,rest,sign
    for id,device in pairs(sample) do
        local initial=capture.baseline[id]
        if initial then
            for index,raw in ipairs(device) do
                local start=initial[index]
                if M.finite(raw) and M.finite(start) and (capture.kind~="throttle" or math.abs(start)>=.65) then
                    local delta=raw-start
                    local amount=math.abs(delta)
                    if amount>best then
                        fallback=best
                        best,guid,axis,rest,sign=amount,id,index,start,delta>0 and "+" or "-"
                    elseif amount>fallback then fallback=amount end
                end
            end
        end
    end
    if not guid or best<.25 or best-fallback<.08 then return end
    storeCapture(string.format("%s:%d:%.5f:%s",guid,axis,rest,sign))
end

local function addBinding(options,id,label,captureLabel,kind)
    options:addTextEntry(id,label,"",kind=="button" and "UI_VSC_FlightButtonTooltip" or "UI_VSC_PedalsBindingTooltip")
    options:addButton(id.."_capture",captureLabel,nil,captureInput,P,id,captureLabel,kind)
end

function P.addOptions(options)
    controls=options
    options:addTitle("UI_VSC_PedalsTitle")
    options:addDescription("UI_VSC_PedalsInstructions")
    for _,action in ipairs(pedals) do
        addBinding(options,"pedals_"..action,"UI_VSC_Pedals_"..action,"UI_VSC_PedalsCapture_"..action,"axis")
    end
    options:addTitle("UI_VSC_FlightstickTitle")
    options:addDescription("UI_VSC_FlightstickInstructions")
    for _,action in ipairs(axes) do
        addBinding(options,"stick_"..action,"UI_VSC_Stick_"..action,"UI_VSC_StickCapture_"..action,action)
    end
    for _,action in ipairs(buttons) do
        addBinding(options,"stick_"..action,"UI_VSC_Stick_"..action,"UI_VSC_StickCapture_"..action,"button")
    end
    if Events.OnFETick then Events.OnFETick.Add(tick) end
    if Events.OnTickEvenPaused then Events.OnTickEvenPaused.Add(tick) end
    Events.OnTick.Add(tick)
end
