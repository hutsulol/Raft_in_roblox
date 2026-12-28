-- Вызывается из общего прохода Breakers (и с сеткой, и с плоской водой).
local lighting = game:GetService("Lighting")
local input = game:GetService("UserInputService")
local gui = game:GetService("GuiService")
local settings = UserSettings():GetService("UserGameSettings")
local player = game:GetService("Players").LocalPlayer
local poison = require(game:GetService("ReplicatedStorage"):WaitForChild("PoisonWaterTint"))
local cfg = require(script.Parent:WaitForChild("UnderwaterConfig"))
local logic = require(script.Parent:WaitForChild("UnderwaterLogic"))
local View = {}
View.__index = View

local function part(name, parent)
    local p = Instance.new("Part")
    p.Name, p.Anchored, p.Transparency = name, true, 1
    p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
    p.Parent = parent
    return p
end

local function beam(anchor, name)
    local b = Instance.new("Beam")
    b.Name, b.FaceCamera, b.LightEmission, b.LightInfluence = name, true, 1, 0
    b.Texture, b.TextureMode, b.TextureSpeed = cfg.texture, Enum.TextureMode.Stretch, 0
    b.Color = ColorSequence.new(cfg.lightColor)
    b.Attachment0 = Instance.new("Attachment", anchor)
    b.Attachment1 = Instance.new("Attachment", anchor)
    b.Parent = anchor
    return b
end

local function draw(b, start, delta, width, spread, alpha)
    b.Enabled = alpha > 0
    if not b.Enabled then return end
    b.Attachment0.Position, b.Attachment1.Position = start, start + delta
    b.Width0, b.Width1 = width, width*spread
    b.Transparency = NumberSequence.new(1-alpha)
end

function View:clearDetails()
    if self.anchor then self.anchor:Destroy() end
    self.anchor, self.budget = nil, nil
    self.shafts, self.glints, self.halo, self.bubbles = nil, nil, nil, nil
end

function View:details(budget, cam, depth, light, dt)
    if budget ~= self.budget then
        self:clearDetails()
        self.budget, self.elapsed = budget, 1/budget.hz
        self.anchor = part("OceanDiveLight", workspace)
        self.shafts, self.glints, self.bubbles = {}, {}, {}
        self.halo = beam(self.anchor, "Glare")
        for i = 1, budget.shafts do self.shafts[i] = beam(self.anchor, "Shaft") end
        for i = 1, budget.glints do self.glints[i] = beam(self.anchor, "Glint") end
        for i = 1, budget.bubbles do
            local p = part("Bubble", self.anchor)
            p.Shape, p.Material, p.Color = Enum.PartType.Ball, Enum.Material.Neon, cfg.lightColor
            p.Size = Vector3.one * cfg.bubbleSize
            self.bubbles[i] = { part = p }
        end
    end
    self.anchor.Position = cam.CFrame.Position
    self.elapsed += dt
    if self.elapsed < 1/budget.hz then return end
    self.elapsed = self.elapsed % (1/budget.hz)
    local eye, t = cam.CFrame.Position, os.clock()
    local top = Vector3.yAxis * (depth-cfg.surfaceOffset)
    local sun = lighting:GetSunDirection()
    local toward = Vector3.new(sun.X, 0, sun.Z)
    if toward.Magnitude > 0 then toward = toward.Unit else toward = Vector3.zAxis end
    local across = toward:Cross(Vector3.yAxis)
    -- Лучи привязаны к солнцу, при повороте камеры не ездят по экрану.
    for i, b in self.shafts do
        local ray = cfg.rays[i]
        local drift = cfg.drift * math.sin(t*cfg.driftSpeed+i)
        local start = top + across*(ray[1]+drift) + toward*ray[2]
        draw(b, start, -Vector3.yAxis*cfg.rayLength - toward*ray[4],
            ray[3], cfg.spread, cfg.rayAlpha*light)
    end
    -- Короткие блики прямо под границей преломления, без второй поверхности.
    local reach = math.max(cfg.minReach, depth/math.max(cfg.sunSlope, sun.Y))
    local shimmer = math.sin(t*cfg.glintSpeed)
    local center = top + toward*reach + across*(reach*cfg.glintDrift*shimmer)
    draw(self.halo, center, -Vector3.yAxis*(reach*cfg.haloLength),
        reach*cfg.haloWidth, cfg.spread, cfg.haloAlpha*light)
    for i, b in self.glints do
        local phase = t*cfg.glintSpeed+i*math.pi
        local lane = i-(budget.glints+1)/2
        local center = top + toward*reach*(1+lane*cfg.glintSpacing)
            + across*(reach*cfg.glintDrift*math.sin(phase+lane))
        local span = across*(reach*cfg.glintSize)
        draw(b, center-span/2, span, reach*cfg.glintWidth, 1,
            cfg.glintAlpha*light*(1+math.cos(phase))/2)
    end
    -- Пузырёк рождается перед камерой и дальше всплывает в мировых координатах.
    for i, bubble in self.bubbles do
        local age = (t*cfg.bubbleRise/cfg.bubbleSpan + i/budget.bubbles)%1
        if not bubble.age or age < bubble.age then
            local z = math.lerp(cfg.bubbleNear, cfg.bubbleFar, i/budget.bubbles)
            local x = z*cfg.bubbleSpread*math.sin(i*math.pi*math.sqrt(2))
            bubble.origin = cam.CFrame * Vector3.new(x, 0, -z)
        end
        bubble.age = age
        local p = bubble.part
        local pos = bubble.origin + Vector3.xAxis*(cfg.bubbleDrift*math.sin(t+i))
            + Vector3.yAxis*((age-.5)*cfg.bubbleSpan)
        p.Position = pos
        p.Transparency = if pos.Y >= eye.Y+top.Y then 1 else 1-cfg.bubbleAlpha*math.sin(age*math.pi)
    end
end

function View:reset()
    logic.reset(self.state)
    self.previous = nil
    if self.death then self.death:Disconnect() end
    self.death = nil
    if self.grade then self.grade:Destroy() end
    if self.blur then self.blur:Destroy() end
    self.grade, self.blur = nil, nil
    self:clearDetails()
    self.release()
end

function View:step(cam, depth, wet, daylight, storm, dt)
    if not wet and not self.grade then return 0 end
    local eye = cam.CFrame.Position
    if self.previous and (eye-self.previous).Magnitude > cfg.jump then self:reset() end
    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local alive = hum and hum.Health > 0 and not self.teleporting
    local s = self.state
    local amount = logic.step(s, cfg, dt, wet, alive)
    if amount == 0 and s.pulse == 0 then
        if self.grade then self:reset() end
        return 0
    end
    self.previous = eye
    local budget = logic.budget(cfg, input.TouchEnabled, settings.SavedQualityLevel.Value, gui.ReducedMotionEnabled)
    local tint, fog, light = logic.palette(cfg, depth, daylight, storm, poison.strength())
    if not self.grade then
        self.death = hum.Died:Connect(function() self:reset() end)
        self.grade = Instance.new("ColorCorrectionEffect")
        self.grade.Name, self.grade.Parent = "OceanDiveColor", lighting
    end
    self.grade.TintColor = cfg.white:Lerp(tint, amount)
    self.grade.Saturation, self.grade.Contrast = cfg.saturation*amount, cfg.contrast*amount
    local pulse = if budget == cfg.reduced then 0 else s.pulse
    self.grade.Brightness = cfg.washLift*pulse
    if pulse > 0 then
        if not self.blur then
            self.blur = Instance.new("BlurEffect")
            self.blur.Name, self.blur.Parent = "OceanDiveWash", lighting
        end
        self.blur.Size = cfg.blur*pulse
    elseif self.blur then
        self.blur:Destroy()
        self.blur = nil
    end
    if wet and budget ~= cfg.reduced then
        self:details(budget, cam, depth, light*amount, dt)
    elseif self.anchor then
        self:clearDetails()
    end
    return amount, fog
end

function View.new(release)
    local self = setmetatable({ state = {}, release = release }, View)
    logic.reset(self.state)
    local function reset() self:reset() end
    self.connections = {
        player.CharacterRemoving:Connect(reset),
        player.CharacterAdded:Connect(reset),
        workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(reset),
        player.OnTeleport:Connect(function(state)
            self.teleporting = state ~= Enum.TeleportState.Failed
            reset()
        end),
    }
    return self
end

function View:Destroy()
    for _, connection in self.connections do connection:Disconnect() end
    self:reset()
end

return View
