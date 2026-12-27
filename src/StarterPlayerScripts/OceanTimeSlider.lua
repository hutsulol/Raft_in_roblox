local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Slider = {}

local function round(object, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0,radius)
    corner.Parent = object
end

local function label(parent,name,text,size,color)
    local item = Instance.new("TextLabel")
    item.Name = name
    item.BackgroundTransparency = 1
    item.Font = Enum.Font.GothamMedium
    item.TextSize = size
    item.TextColor3 = Color3.fromHex(color)
    item.Text = text
    item.Parent = parent
    return item
end

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local localMinute

function Slider.previewMinute()
    return localMinute
end

function Slider.mount(gui, timeRow, clockButton, remote)
    local player = Players.LocalPlayer
    clockButton.Selectable = true
    local chevron = Instance.new("Frame")
    chevron.Name = "Time control toggle"
    chevron.BackgroundTransparency = 1
    chevron.AnchorPoint = Vector2.new(.5,.5)
    chevron.Position = UDim2.new(1,-12,.5,0)
    chevron.Size = UDim2.fromOffset(12,8)
    chevron.Parent = clockButton
    for _,side in {-1,1} do
        local arm = Instance.new("Frame")
        arm.AnchorPoint = Vector2.new(.5,.5)
        arm.Position = UDim2.new(.5,side*2.5,.5,0)
        arm.Size = UDim2.fromOffset(8,2)
        arm.BackgroundColor3 = Color3.fromHex("e4edf2")
        arm.BorderSizePixel = 0
        arm.Rotation = -side*40
        arm.Parent = chevron
    end
    local card = Instance.new("Frame")
    card.Name = "Time panel"
    card.AnchorPoint = Vector2.new(.5,0)
    card.Position = UDim2.new(.5,0,0,timeRow.Position.Y.Offset + timeRow.Size.Y.Offset + 4)
    card.Visible = false
    card.ZIndex = 6
    card.Size = UDim2.new(.78,0,0,80)
    card.BackgroundColor3 = Color3.fromHex("162332")
    card.BackgroundTransparency = .09
    card.BorderSizePixel = 0
    card.Parent = gui
    round(card,13)
    local limit = Instance.new("UISizeConstraint")
    limit.MaxSize = Vector2.new(348,80)
    limit.Parent = card
    local outline = Instance.new("UIStroke")
    outline.Color = Color3.fromHex("bbd4df")
    outline.Transparency = .68
    outline.Parent = card

    local title = label(card,"Title","Время суток",14,"e4edf2")
    title.Position = UDim2.fromOffset(18,7)
    title.Size = UDim2.new(.6,0,0,25)
    title.TextXAlignment = Enum.TextXAlignment.Left
    local readout = label(card,"Time","",20,"fff0cc")
    readout.Font = Enum.Font.Code
    readout.AnchorPoint = Vector2.new(1,0)
    readout.Position = UDim2.new(1,-18,0,5)
    readout.Size = UDim2.fromOffset(76,27)
    readout.TextXAlignment = Enum.TextXAlignment.Right

    local rail = Instance.new("Frame")
    rail.Name = "Time scale"
    rail.Position = UDim2.new(0,18,0,43)
    rail.Size = UDim2.new(1,-36,0,6)
    rail.BackgroundColor3 = Color3.new(1,1,1)
    rail.BorderSizePixel = 0
    rail.Parent = card
    round(rail,3)
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0,Color3.fromHex("787fb5")),
        ColorSequenceKeypoint.new(.25,Color3.fromHex("e9af8c")),
        ColorSequenceKeypoint.new(.5,Color3.fromHex("a1d6e8")),
        ColorSequenceKeypoint.new(.75,Color3.fromHex("da98a5")),
        ColorSequenceKeypoint.new(1,Color3.fromHex("777ba9")),
    })
    gradient.Parent = rail
    local knob = Instance.new("Frame")
    knob.Name = "Thumb"
    knob.AnchorPoint = Vector2.new(.5,.5)
    knob.Size = UDim2.fromOffset(16,16)
    knob.BackgroundColor3 = Color3.fromHex("fff6db")
    knob.BorderSizePixel = 0
    knob.ZIndex = 2
    knob.Parent = rail
    round(knob,10)
    local ring = Instance.new("UIStroke")
    ring.Color = Color3.fromHex("394753")
    ring.Thickness = 2
    ring.Parent = knob
    for index, text in {"00","06","12","18","24"} do
        local mark = label(rail,"Hour "..text,text,11,"adbfce")
        mark.AnchorPoint = Vector2.new(.5,0)
        mark.Position = UDim2.fromScale((index-1)/4,0)+UDim2.fromOffset(0,15)
        mark.Size = UDim2.fromOffset(25,16)
    end
    local hit = Instance.new("TextButton")
    hit.Name = "Drag time"
    hit.BackgroundTransparency = 1
    hit.Text = ""
    hit.AutoButtonColor = false
    hit.Selectable = true
    hit.Position = UDim2.fromOffset(5,28)
    hit.Size = UDim2.new(1,-10,0,49)
    hit.ZIndex = 3
    hit.Parent = card

    local pointer, pendingSince, acknowledgedAt
    local selected, displayed, gesture = 0,-1,0
    local lastSent, lastSendAt = -1,0
    local occupied = false
    local function paint(minute)
        if minute == displayed then return end
        displayed = minute
        readout.Text = string.format("%02d:%02d",minute//60,minute%60)
        knob.Position = UDim2.new(minute/1439,0,.5,0)
    end
    local function minuteAt(x)
        local t = math.clamp((x-rail.AbsolutePosition.X)/math.max(1,rail.AbsoluteSize.X),0,1)
        return math.round(t*1439)
    end
    local function begin(input,minute)
        if not card.Visible or occupied or pointer then return false end
        gesture += 1
        pointer, pendingSince, selected = input,nil,minute
        localMinute, acknowledgedAt = minute,nil
        lastSent,lastSendAt = minute,workspace:GetServerTimeNow()
        knob.Size = UDim2.fromOffset(20,20)
        paint(minute)
        remote:FireServer("begin",gesture,minute)
        return true
    end
    local function finish()
        if not pointer then return end
        pointer,pendingSince = nil,workspace:GetServerTimeNow()
        localMinute = selected
        knob.Size = UDim2.fromOffset(16,16)
        remote:FireServer("end",gesture,selected)
    end
    hit.InputBegan:Connect(function(input)
        local kind = input.UserInputType
        if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
            begin(input,minuteAt(input.Position.X))
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if not pointer then return end
        if input==pointer or (pointer.UserInputType==Enum.UserInputType.MouseButton1
            and input.UserInputType==Enum.UserInputType.MouseMovement) then
            selected = minuteAt(input.Position.X)
            localMinute = selected
            paint(selected)
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if not pointer then return end
        local mouse = pointer.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseButton1
        if mouse or input==pointer then
            selected = minuteAt(if mouse then UserInputService:GetMouseLocation().X else input.Position.X)
            paint(selected)
            finish()
        end
    end)
    UserInputService.WindowFocusReleased:Connect(finish)
    UserInputService.InputBegan:Connect(function(input)
        if GuiService.SelectedObject ~= hit then return end
        local key = input.KeyCode
        local left = key==Enum.KeyCode.Left or key==Enum.KeyCode.DPadLeft
        local right = key==Enum.KeyCode.Right or key==Enum.KeyCode.DPadRight
        if (left or right) and begin(input,math.clamp(displayed+(if left then -1 else 1),0,1439)) then
            finish()
        end
    end)
    clockButton.Activated:Connect(function()
        card.Visible = not card.Visible
        chevron.Rotation = if card.Visible then 180 else 0
        if not card.Visible then finish() end
    end)
    remote.OnClientEvent:Connect(function(action,id,at)
        if id ~= gesture then return end
        if action == "finished" then
            acknowledgedAt = at
            pointer = nil
            pendingSince = workspace:GetServerTimeNow()
            knob.Size = UDim2.fromOffset(16,16)
        elseif action == "denied" then
            pointer,pendingSince,localMinute = nil,nil,nil
            knob.Size = UDim2.fromOffset(16,16)
        end
    end)

    RunService.RenderStepped:Connect(function()
        local now = workspace:GetServerTimeNow()
        local holder = Lighting:GetAttribute("ScrubHolder")
        local blocked = holder ~= nil and holder ~= player.UserId
        if blocked ~= occupied then
            occupied = blocked
            title.Text = if blocked then "Меняет другой игрок" else "Время суток"
        end
        if pointer then
            local elapsed = now-lastSendAt
            if (selected~=lastSent and elapsed>=.09) or elapsed>=1 then
                remote:FireServer("update",gesture,selected)
                lastSendAt,lastSent=now,selected
            end
        elseif pendingSince then
            local anchor = Lighting:GetAttribute("CycleAt") or 0
            if (acknowledgedAt and anchor >= acknowledgedAt and not holder) or now-pendingSince >= 2 then
                pendingSince,localMinute = nil,nil
            end
        end
        if card.Visible and not localMinute then
            paint(math.clamp(math.floor(Lighting.ClockTime*60+.00001),0,1439))
        end
    end)
end
return Slider
