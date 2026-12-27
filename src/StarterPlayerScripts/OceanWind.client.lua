local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local BuildInfo = require(game:GetService("ReplicatedStorage"):WaitForChild("BuildInfo"))
if BuildInfo.isLobby() then return end
local rng = Random.new()

-- The brightest part of a passing streak has 30 percent opacity.
local maxOpacity = 0.30
local wind = Vector3.new(1, 0, -0.21).Unit
local crosswind = Vector3.new(-wind.Z, 0, wind.X)
local anchor = Instance.new("Part")
anchor.Name = "Wind ribbons"
anchor.Size = Vector3.one
anchor.Anchored = true
anchor.CanCollide = false
anchor.CanQuery = false
anchor.CanTouch = false
anchor.CastShadow = false
anchor.Transparency = 1
anchor.Parent = workspace

local tail = Instance.new("Attachment")
tail.Parent = anchor
local nose = Instance.new("Attachment")
nose.Parent = anchor
local beam = Instance.new("Beam")
beam.Name = "Breeze"
beam.Attachment0 = tail
beam.Attachment1 = nose
beam.Segments = 18
beam.FaceCamera = true
beam.LightInfluence = 0
beam.LightEmission = 0.12
beam.Color = ColorSequence.new(Color3.fromRGB(224, 246, 255), Color3.fromRGB(251, 252, 246))
beam.Enabled = false
beam.Parent = anchor

-- Two light whistling winds and one lower passing gust, from Pro Sound Effects.
-- The field recordings are about 23 dB quieter than the passing gust.
local whistleVolumes = {
    ["rbxassetid://9114057104"] = 3.2,
    ["rbxassetid://9114057128"] = 3.6,
    ["rbxassetid://9120697984"] = .25,
}
local whistles = {}
for soundId in whistleVolumes do
    local sound = Instance.new("Sound")
    sound.Name = "Wind whistle"
    sound.SoundId = soundId
    sound.RollOffMode = Enum.RollOffMode.LinearSquare
    sound.RollOffMinDistance = 24
    sound.RollOffMaxDistance = 275
    sound.Volume = 0
    sound.Parent = nose
    table.insert(whistles, sound)
end
task.spawn(function()
    ContentProvider:PreloadAsync(whistles)
end)
local lastWhistle
local function chooseWhistle()
    local candidates = {}
    for _,sound in whistles do
        if sound.IsLoaded and sound ~= lastWhistle then
            table.insert(candidates, sound)
        end
    end
    if #candidates == 0 then return lastWhistle end
    lastWhistle = candidates[rng:NextInteger(1, #candidates)]
    return lastWhistle
end

-- Reuse both the geometry and the transparency envelopes.
local fades = {}
for i = 0, 64 do
    local alpha = maxOpacity * i / 64
    fades[i] = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(0.14, 1-alpha*0.50),
        NumberSequenceKeypoint.new(0.45, 1-alpha),
        NumberSequenceKeypoint.new(0.76, 1-alpha*0.90),
        NumberSequenceKeypoint.new(1, 1),
    })
end

local function smooth(t)
    t = math.clamp(t, 0, 1)
    return t*t*(3-2*t)
end

local groundFilter = RaycastParams.new()
groundFilter.RespectCanCollide = true
groundFilter.IgnoreWater = false

local gust = {}
local function launch(camera)
    if camera.CFrame.LookVector.Y > .65 then return end
    local view = camera.ViewportSize
    if view.X < 1 or view.Y < 1 then return end
    local ray = camera:ViewportPointToRay(view.X*rng:NextNumber(.06,.95), view.Y*.55)
    local direction = Vector3.new(ray.Direction.X, 0, ray.Direction.Z)
    if direction.Magnitude < .001 then return end
    local distance = rng:NextNumber(32, 190)
    local ahead = camera.CFrame.Position + direction.Unit*distance
    local hit = workspace:Raycast(ahead + Vector3.yAxis*18, -Vector3.yAxis*180, groundFilter)
    local surface = if hit then hit.Position.Y else (workspace:GetAttribute("WaterY") or ahead.Y - 4)
    local middle = Vector3.new(ahead.X, surface+rng:NextNumber(3.4,7.0), ahead.Z)
    anchor.Position = middle
    local r = gust
    r.speed = rng:NextNumber(10, 16)
    -- Local signal for vegetation, independent of which client script starts first.
    workspace:SetAttribute("OceanGustSpeed", r.speed)
    r.length = rng:NextNumber(12, 22)
    r.duration = rng:NextNumber(3.4, 5.2)
    r.age = 0
    r.origin = middle - wind*(r.speed*r.duration*0.5 - r.length*0.45)
    r.ampY = rng:NextNumber(1.05, 2.55)
    r.ampZ = rng:NextNumber(1.5, 3.1)
    r.k = rng:NextNumber(.083,.14)
    r.phase = rng:NextNumber(0,math.pi*2)
    r.bank = rng:NextNumber(-1.0,1.0)
    local width = math.clamp(distance*.0028, .075, .34)*rng:NextNumber(.85,1.15)
    beam.Width0 = width*.42
    beam.Width1 = width
    beam.Transparency = fades[0]
    r.fade = 0
    beam.Enabled = true

    r.sound = chooseWhistle()
    if r.sound then
        local sound = r.sound
        sound.PlaybackSpeed = rng:NextNumber(.92, 1.08)
        -- Listen to a different passage of the longer field recordings on each pass.
        local spareTime = math.max(0, sound.TimeLength - r.duration * sound.PlaybackSpeed)
        sound.TimePosition = rng:NextNumber() * spareTime
        sound.Volume = 0
        r.peakVolume = whistleVolumes[sound.SoundId] * rng:NextNumber(.88, 1.12)
        sound:Play()
    end
end

local function sample(r, s)
    local p = s*r.k+r.phase
    local q = s*r.k*.76+r.bank+r.phase
    local pos = r.origin + wind*s + Vector3.yAxis*(math.sin(p)*r.ampY)
        + crosswind*(math.sin(q)*r.ampZ)
    local tangent = wind + Vector3.yAxis*(math.cos(p)*r.ampY*r.k)
        + crosswind*(math.cos(q)*r.ampZ*r.k*.76)
    return pos, tangent
end

local function pointAttachment(attachment, position, tangent)
    local axis = tangent.Unit
    local back = axis:Cross(Vector3.yAxis).Unit
    attachment.WorldCFrame = CFrame.fromMatrix(position, axis, back:Cross(axis), back)
end

local spawnClock = rng:NextNumber(3, 6)
RunService:BindToRenderStep("Ocean wind", Enum.RenderPriority.Camera.Value+1, function(dt)
    local camera = workspace.CurrentCamera
    if not camera then return end
    spawnClock -= dt
    if spawnClock <= 0 and not beam.Enabled then
        launch(camera)
        spawnClock = rng:NextNumber(6, 11)
    end
    if not beam.Enabled then return end
    local r = gust
    r.age += dt
    if r.age >= r.duration then
        beam.Enabled = false
        workspace:SetAttribute("OceanGustSpeed", nil)
        if r.sound then
            r.sound.Volume = 0
            r.sound:Stop()
        end
        return
    end
    local s = r.age*r.speed
    local a, ta = sample(r, s-r.length)
    local b, tb = sample(r, s)
    pointAttachment(tail, a, ta)
    pointAttachment(nose, b, tb)
    -- Endpoint derivatives give the correct cubic controls throughout the curve.
    beam.CurveSize0 = ta.Magnitude*r.length/3
    beam.CurveSize1 = tb.Magnitude*r.length/3
    local exposure = smooth(r.age/.75)*smooth((r.duration-r.age)/.95)
    if r.sound then
        r.sound.Volume = r.peakVolume * exposure * (_G.OceanVolumeScale or 1)
    end
    local landscapeVisibility = 1-smooth((camera.CFrame.LookVector.Y-.26)/.36)
    local index = math.round(64*exposure*landscapeVisibility)
    if index ~= r.fade then
        r.fade = index
        beam.Transparency = fades[index]
    end
end)
