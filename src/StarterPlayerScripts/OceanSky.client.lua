local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
if require(ReplicatedStorage:WaitForChild("BuildInfo")).isLobby() then return end
local assets = require(script.Parent:WaitForChild("OceanSkyAssets"))
local palette = require(ReplicatedStorage:WaitForChild("OceanSkyPalette"))

local sky = Lighting:FindFirstChildOfClass("Sky") or Instance.new("Sky")
sky.CelestialBodiesShown = true
sky.SkyboxOrientation = Vector3.zero
sky.StarCount = 1900
sky.SunAngularSize = 12
sky.MoonAngularSize = 11
sky.MoonTextureId = assets.Moon
local directions = {
    Ft = {-Vector3.zAxis, Vector3.yAxis}, Bk = {Vector3.zAxis, Vector3.yAxis},
    Lf = {Vector3.xAxis, Vector3.yAxis}, Rt = {-Vector3.xAxis, Vector3.yAxis},
    Up = {Vector3.yAxis, Vector3.xAxis}, Dn = {-Vector3.yAxis, -Vector3.xAxis},
}
for face in directions do sky["Skybox"..face] = assets["Air"..face] end
sky.Parent = Lighting
Lighting.GeographicLatitude = 37

local terrain = workspace.Terrain
-- Changing both the exposure and water reflections at sunset made the same
-- atmospheric density look like a moving fog bank. Keep the ocean calibration fixed.
terrain.WaterReflectance *= .60
Lighting.ExposureCompensation = math.min(Lighting.ExposureCompensation, -.45)
Lighting.GlobalShadows = true
local function disableClouds(child)
    if child:IsA("Clouds") then child.Enabled = false end
end
terrain.ChildAdded:Connect(disableClouds)
for _,child in terrain:GetChildren() do disableClouds(child) end
local radius = 980
-- Fade the sky artwork out above the horizon (y = .5) so the place's fog shows through.
local skyFade = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 0),
    NumberSequenceKeypoint.new(.12, 0),
    NumberSequenceKeypoint.new(.28, .55),
    NumberSequenceKeypoint.new(.40, 1),
    NumberSequenceKeypoint.new(1, 1),
})
local dome = Instance.new("Model")
dome.Name = "Ocean horizon"
local sheets = {}
for face, axes in directions do
    if face == "Dn" then continue end
    local panel = Instance.new("Part")
    panel.Name = face
    panel.Anchored = true
    panel.CanCollide = false
    panel.CanTouch = false
    panel.CanQuery = false
    panel.CastShadow = false
    panel.Transparency = 1
    panel.Size = Vector3.new(2*radius,2*radius,.05)
    panel.CFrame = CFrame.lookAt(axes[1]*(radius+.025),Vector3.zero,axes[2])
    panel.Parent = dome

    local surface = Instance.new("SurfaceGui")
    surface.Name = "Sky layers"
    surface.Face = Enum.NormalId.Front
    surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
    surface.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    surface.CanvasSize = Vector2.new(1024,1024)
    surface.LightInfluence = 0
    surface.Brightness = 1
    surface.MaxDistance = 4000
    surface.Active = false
    surface.Parent = panel

    local veil = Instance.new("Frame")
    veil.Name = "Airglow"
    veil.Size = UDim2.fromScale(1,1)
    veil.BorderSizePixel = 0
    veil.BackgroundTransparency = .80
    veil.BackgroundColor3 = Color3.new(1,1,1)
    veil.Parent = surface
    if face ~= "Up" then
        local gradient = Instance.new("UIGradient")
        gradient.Rotation = 90
        gradient.Transparency = skyFade
        gradient.Parent = veil
    end
    table.insert(sheets,veil)
end
dome.WorldPivot = CFrame.identity
dome.Parent = workspace

local lastTint
local function shade(hour)
    local a,b,t = palette.sample(hour)
    local upper = a.upper:Lerp(b.upper,t)
    local horizon = a.horizon:Lerp(b.horizon,t)
    palette.light(Lighting,a,b,t)
    palette.shadeDefaultFog(Lighting,hour)
    local tint = upper:Lerp(horizon,.18)
    if tint ~= lastTint then
        lastTint = tint
        for _,veil in sheets do veil.BackgroundColor3 = tint end
    end
end

local lastHour, lastPosition
RunService:BindToRenderStep("Ocean sky",Enum.RenderPriority.Camera.Value+2,function()
    local camera = workspace.CurrentCamera
    if not camera then return end
    local hour = Lighting.ClockTime
    if hour ~= lastHour then
        shade(hour)
        lastHour = hour
    end
    local position = camera.CFrame.Position
    if position ~= lastPosition then
        dome:PivotTo(CFrame.new(position))
        lastPosition = position
    end
end)
