-- Run after Breakers and OceanHaul update the visible surface and debris.
local Run = game:GetService("RunService")
local lighting = game:GetService("Lighting")
local assets = game:GetService("AssetService")
local wash = require(script.Parent:WaitForChild("Wash"))
local drift = workspace:WaitForChild("Flotsam")
local cargo = require(game:GetService("ReplicatedStorage"):WaitForChild("OceanGear"):WaitForChild("Cargo"))
local effects = {}
-- Peak opacity on the material. The lit area is clipped by the geometry.
local strength = {Log=.16, Barrel=.17, Compost=.155, Leaves=.17, Plastic=.21}
local pearl = Color3.fromRGB(255,255,231)
local tau = math.pi*2
local period = 3.8
local samples = 5
local x,y,z = Vector3.xAxis,Vector3.yAxis,Vector3.zAxis
-- Directions of increasing image U and V in part space.
local faces = {
    {Enum.NormalId.Front,-x,-y}, {Enum.NormalId.Back,x,-y},
    {Enum.NormalId.Left,z,-y},   {Enum.NormalId.Right,-z,-y},
    {Enum.NormalId.Top,-x,-z},     {Enum.NormalId.Bottom,x,-z},
}
local function ramp(lo,hi,n)
    local f = math.clamp((n-lo)/(hi-lo),0,1)
    return f*f*(3-2*f)
end

-- CylinderMesh ignores UV offsets. Bake a few overlapping gradients once
-- and move the wave by changing just their opacities, never the images.
local function centre(i)
    return (i-1)/(samples-1)-.5
end
local function masks()
    local function bake(vertical,position)
        local w,h = if vertical then 8 else 96, if vertical then 96 else 8
        local pixels = buffer.create(w*h*4)
        for j=0,h-1 do
            for i=0,w-1 do
                local u = if vertical then (j+.5)/h else (i+.5)/w
                local alpha = if position then math.exp(-18*(u-.5-position)^2) else 1
                buffer.writeu32(pixels,4*(j*w+i),0xffffff+math.round(255*alpha)*0x1000000)
            end
        end
        local image = assert(assets:CreateEditableImage({Size=Vector2.new(w,h)}))
        image:WritePixelsBuffer(Vector2.zero,image.Size,pixels)
        return Content.fromObject(image)
    end
    local result={u={},v={},solid=bake(false)}
    for i=1,samples do
        result.u[i]=bake(false,centre(i))
        result.v[i]=bake(true,centre(i))
    end
    return result
end
local ok,maps = pcall(masks)
if not ok then warn("[SalvageGlow] Wave texture unavailable",maps) end

local function phaseAt(p)
    return (p.X*.071+p.Z*.117)%1
end

-- Keep the original opaque geometry for depth testing. Only the original
-- textured silhouette can show through the water, with no external base.
local function addPart(fx,part)
    if not part:IsA("BasePart") or part.Transparency>=1 or fx.surfaces[part] then return end
    local surface={bands={},opacity={}}
    fx.surfaces[part]=surface
    local pass = part:Clone()
    if not pass then return end
    for _,child in pass:GetChildren() do
        if not child:IsA("CylinderMesh") then child:Destroy() end
    end
    pass.Name="WetReflection"
    pass.Archivable=false
    pass.Anchored,pass.CastShadow=true,false
    pass.CanCollide,pass.CanTouch,pass.CanQuery=false,false,false
    pass.Size=part.Size*1.001
    pass.Transparency=1
    surface.pass=pass
    if not ok then return end
    -- Choose the local mesh axis closest to the length of the resource.
    -- The log uses Y, barrel Z, leaves and cans X.
    local axis=part.CFrame:VectorToObjectSpace(fx.root.CFrame.RightVector)
    local major=if math.abs(axis.X)>.7 then x elseif math.abs(axis.Y)>.7 then y else z
    local direction=major*math.sign(major:Dot(axis))
    for i=1,samples do surface.bands[i]={} end
    for _,side in faces do
        local du,dv=side[2]:Dot(direction),side[3]:Dot(direction)
        local cap=Vector3.FromNormalId(side[1]):Dot(direction)
        for i=1,samples do
            if cap~=0 and centre(i)~=cap*.5 then continue end
            local index=if du+dv<0 then samples+1-i else i
            local film=Instance.new("Decal")
            film.Face=side[1]
            film.Name="SalvageGlaze"..i
            film.ZIndex=i
            film.ColorMapContent=if cap~=0 then maps.solid elseif dv~=0 then maps.v[index] else maps.u[index]
            film.Transparency=1
            film.Parent=pass
            table.insert(surface.bands[i],film)
        end
    end
end

local function restore(fx,part)
    local surface=fx.surfaces[part]
    if not surface then return end
    if surface.pass then surface.pass:Destroy() end
    fx.surfaces[part]=nil
end

local function attach(model,root)
    local kind = model.Name
    local spec=cargo.types[kind]
    local phase=model:GetAttribute("Phase")
    local fx = {root=root,surfaces={},strength=strength[kind],log=kind=="Log",
        halfHeight=math.max(.65,spec.height*.5),
        phase=if type(phase)=="number" then phase/tau else phaseAt(root.Position)}
    if not ok then
        -- A low-memory client can still show the pickup pulse.
        local fill=Instance.new("Highlight")
        fill.Name="SalvagePulse"
        fill.Adornee=model
        fill.DepthMode=Enum.HighlightDepthMode.Occluded
        fill.OutlineTransparency=1
        fill.FillColor=pearl
        fill.FillTransparency=1
        fill.Parent=model
        fx.fill=fill
    end
    effects[model] = fx
    for _,part in model:GetChildren() do addPart(fx,part) end
    fx.added = model.ChildAdded:Connect(function(part) addPart(fx,part) end)
    fx.removed = model.ChildRemoved:Connect(function(part) restore(fx,part) end)
    return fx
end

local function clear(model)
    local fx = effects[model]
    if not fx then return end
    effects[model] = nil
    fx.added:Disconnect()
    fx.removed:Disconnect()
    if fx.fill then fx.fill:Destroy() end
    for part in fx.surfaces do restore(fx,part) end
end

local function waterHeight(p,level)
    if wash.heightAt then return wash.heightAt(p) end
    local flat = workspace:FindFirstChild("SwellFallback")
    return if flat then flat.Position.Y+.03 else level
end

local function hide(fx)
    if fx.fill then fx.fill.Enabled=false end
    for _,surface in fx.surfaces do
        if surface.pass then surface.pass.Parent=nil end
    end
end

local function contact(model,fx,view,distance,day,level,clock)
    local cf=fx.root.CFrame
    local above=ramp(level-.65,level-.16,view.Y)
    local height=math.lerp(level,waterHeight(cf.Position,level),above)
    -- Thin leaf bundles ride above the interpolated wave at the centre
    -- while their tips still touch the water. Allow for that crest.
    local wet=1-ramp(-.05,.08,math.abs(cf.Y-height)-fx.halfHeight)
    local power=wet*(1-ramp(42,72,distance))
    if power<.005 or not next(fx.surfaces) then hide(fx) return end
    local quest=fx.log and model:FindFirstChild("OnboardingChopTreesHighlight")
    local phase=(clock+fx.phase)%1
    local position=(phase-.5)*2.1
    local pulse=math.sin(math.pi*phase)^2
    local light=fx.strength*day*(.56+.44*above)*(if quest then .25 else 1)*(.1+.9*pulse)
    if fx.fill then
        fx.fill.Enabled=true
        fx.fill.FillTransparency=1-.7*power*light*pulse
    end
    for part,surface in fx.surfaces do
        local pass=surface.pass
        if not pass then continue end
        local visible=power*(1-part.LocalTransparencyModifier)*(1-part.Transparency)
        pass.CFrame=part.CFrame
        pass.Transparency=1-.66*visible*above
        for i,band in surface.bands do
            local alpha=.85*light*visible*math.exp(-18*(position-centre(i))^2)
            local fade=if alpha<.002 then 1 else 1-alpha
            if surface.opacity[i]~=fade then
                surface.opacity[i]=fade
                for _,film in band do film.Transparency=fade end
            end
        end
        if not pass.Parent then pass.Parent=workspace end
    end
end

local function removeLight(record)
    if record.light then record.light:Destroy() record.light=nil end
end

-- CanopyKelp is a separate single whorl on each full-sized plant.
-- KelpStem and SparseKelp contain several tiers, including the stalk.
local reefParts = {}
local function remember(p)
    if p.Name=="CanopyKelp" and p:IsA("MeshPart") and p:FindFirstAncestor("Reef") then
        reefParts[p] = reefParts[p] or {phase=phaseAt(p.Position)}
    end
end
local function forget(p)
    local record = reefParts[p]
    if record then
        removeLight(record)
        reefParts[p] = nil
    end
end
workspace.DescendantAdded:Connect(remember)
workspace.DescendantRemoving:Connect(forget)
for _,island in workspace:GetChildren() do
    if island:IsA("Model") and (island.Name:find("Isle") or island.Name:find("Island")) then
        local reef = island:FindFirstChild("Reef",true)
        if reef then
            for _,p in reef:GetDescendants() do remember(p) end
        end
    end
end

-- Keep a pale pickup cue at the trough, even at night. Distance and
-- surfacing still fade the entire effect out.
local kelpMinOpacity,kelpMaxOpacity=.20,.45
local function lightPlant(p,record,power,clock)
    if not record.light then
        local light = Instance.new("Highlight")
        light.Name = "KelpGlow"
        light.Adornee = p
        light.DepthMode = Enum.HighlightDepthMode.Occluded
        light.OutlineTransparency = 1
        light.FillColor = pearl
        light.Parent = p
        record.light = light
    end
    local pulse=.5-.5*math.cos(tau*(clock+record.phase))
    record.light.FillTransparency = 1-power*math.lerp(kelpMinOpacity,kelpMaxOpacity,pulse*pulse)
end
local wasDiving = false
local function reefLight(cam,level,clock)
    local depth = ramp(.25,2.1,level-cam.Y)
    if depth==0 and not wasDiving then return end
    wasDiving = depth>0
    for p,record in reefParts do
        local delta = cam.Position-p.Position
        local distance = delta.Magnitude
        local power = depth*(1-ramp(14,44,distance))
        if power>.005 and delta:Dot(cam.LookVector)<7 and p.Transparency<1 and p.Position.Y<level then
            lightPlant(p,record,power*(1-p.LocalTransparencyModifier)*(1-p.Transparency),clock)
        else
            removeLight(record)
        end
    end
end

drift.ChildRemoved:Connect(clear)
Run:BindToRenderStep("SalvageGlow",Enum.RenderPriority.Camera.Value+24,function()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local level = workspace:GetAttribute("WaterY")
    if not level then return end
    local camera = cam.CFrame
    local day = 1-.64*ramp(5,7,math.abs(lighting.ClockTime-12))
    local clock = time()/period
    reefLight(camera,level,clock)
    for _,model in drift:GetChildren() do
        local root = model:IsA("Model") and model.PrimaryPart
        if not root or not strength[model.Name] or model:GetAttribute("NetSlot") or model:GetAttribute("Moored") then
            clear(model)
            continue
        end
        local fx = effects[model]
        if fx and fx.root ~= root then clear(model) fx = nil end
        local delta = root.Position-camera.Position
        local distance = delta.Magnitude
        if distance>78 then
            clear(model)
        elseif (fx or distance<72) and camera.LookVector:Dot(delta)>-5 then
            contact(model,fx or attach(model,root),camera,distance,day,level,clock)
        elseif fx then
            hide(fx)
        end
    end
end)
