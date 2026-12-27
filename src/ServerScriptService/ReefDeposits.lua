-- Work in world coordinates after WorldEventSpawner has settled the island.
-- Only cast against the actual rock / sand, never the large artificial seabed.
local V, up = Vector3.new, Vector3.yAxis
local small = {SmallIsle_SCENE=true, RockIsle_SCENE=true, TropicIsland_SCENE=true, BambooCove_SCENE=true}
local function land(island)
    local reef = island:FindFirstChild("Reef",true)
    local parts, anchors = {}, {}
    local low,high = V(1e6,1e6,1e6), V(-1e6,-1e6,-1e6)
    if reef then
        for _,p in reef:GetChildren() do
            if p:IsA("BasePart") and p.Name~="CanopyKelp" then
                table.insert(anchors,{pos=p.Position,cf=p.CFrame,half=p.Size*.5})
            end
        end
    end
    for _,p in island:GetDescendants() do
        if not p:IsA("BasePart") or not p.CanQuery or not p.CanCollide then continue end
        local name=p.Name:lower()
        if not (name:find("^coveface") or name:find("^island_terrain")
            or name=="sand_main" or (p.Size.X>48 and p.Size.Z>45 and not name:find("seabed")
            and not name:find("water") and p.Size.Y>5)) then continue end
        table.insert(parts,p)
        local cf,h=p.CFrame,p.Size*.5
        local ext=cf.RightVector:Abs()*h.X+cf.UpVector:Abs()*h.Y+cf.LookVector:Abs()*h.Z
        low,high=low:Min(p.Position-ext),high:Max(p.Position+ext)
    end
    return parts,anchors,low,high
end

local function findSites(island,water,rng)
    local parts,anchors,lo,hi=land(island)
    local sites={}
    if #parts==0 then return sites end
    local floor=RaycastParams.new()
    floor.FilterType=Enum.RaycastFilterType.Include
    floor.FilterDescendantsInstances=parts
    floor.IgnoreWater=true
    local function sample(x,z)
        local ray=workspace:Raycast(V(x,water+64,z),V(0,-110,0),floor)
        if not ray or ray.Normal.Y<.29 then return end
        local depth=water-ray.Position.Y
        if depth<3 or depth>(if #anchors>0 then 26 else 35) then return end
        -- A clear approach from the water side. Avoid enclosed cracks.
        if workspace:Raycast(ray.Position+up*.17,ray.Normal*3.4,floor) then return end
        local point=ray.Position
        local near=0
        for _,a in anchors do
            local d=(a.pos-point).Magnitude
            if d<9 then
                local clearance=a.cf:PointToObjectSpace(point+ray.Normal*.36):Abs()-a.half
                if math.max(clearance.X,clearance.Y,clearance.Z)<.94 then return end
            end
            if d<8 then near+=1 end
        end
        if #anchors>0 and near==0 then return end
        local slope=1-ray.Normal.Y
        local cover=math.min(near/8,1)
        table.insert(sites,{pos=point,normal=ray.Normal,
            iron=depth*.065+slope*1.6+cover*.6+rng:NextNumber(0,.68),
            sand=ray.Normal.Y*3-depth*.037-cover*.28,
            stone=cover*.35-slope-depth*.025+rng:NextNumber(0,1.15)})
    end
    -- Start in the coral gardens, with variation around rather than on the plants.
    if #anchors>0 then
        for i=1,700 do
            if #sites>=110 then break end
            if i%80==0 then task.wait() end
            local a=anchors[rng:NextInteger(1,#anchors)].pos
            sample(a.X+rng:NextNumber(-7,7),a.Z+rng:NextNumber(-7,7))
        end
    end
    -- Older terrain tiles have no Reef folder. Probe from the exterior towards
    -- land until we find a submerged ledge, then sample a small group there.
    if #sites<70 and #anchors==0 then
        local mid=(lo+hi)*.5
        local radii=(hi-lo)*.5
        local phase=rng:NextNumber(0,2*math.pi)
        for i=1,64 do
            local angle=phase+(i+rng:NextNumber())*math.pi/32
            local dir=V(math.cos(angle)*radii.X,0,math.sin(angle)*radii.Z)
            for k=0,21 do
                local point=mid+dir*(1.22-(k+rng:NextNumber())*.048)
                local n=#sites
                sample(point.X,point.Z)
                if #sites>n then
                    for _=1,3 do sample(point.X+rng:NextNumber(-6,6),point.Z+rng:NextNumber(-6,6)) end
                    break
                end
            end
            if i%16==0 then task.wait() end
            if not island.Parent then break end
        end
    end
    -- Some first-generation islands end right below the water plane. Give
    -- their outer lip submerged outcrops only where there is no usable slope.
    if #sites<45 and island.Name:match("^Island_%d+$") then
        local mid=(lo+hi)*.5
        local phase=rng:NextNumber(0,2*math.pi)
        local coast=RaycastParams.new()
        coast.FilterType=Enum.RaycastFilterType.Include
        coast.FilterDescendantsInstances=parts
        coast.IgnoreWater=true
        local shelves={}
        local function boulder(pos,radius)
            -- The decorative Stone mesh has box collision. A native round
            -- surface keeps the ray hit and the visible slope coincident.
            local p=Instance.new("Part")
            p.Name="SubmergedLedge"
            p.Shape=Enum.PartType.Ball
            p.Anchored,p.CanTouch=true,false
            p.Material=Enum.Material.Limestone
            p.Color=Color3.fromRGB(142,140,126)
            p.Size=Vector3.one*(radius*2)
            p.Position=pos
            p.Parent=island
            table.insert(parts,p)
            table.insert(shelves,p)
        end
        for i=1,7 do
            local angle=phase+(i+rng:NextNumber(0,.52))*math.pi*2/7
            local dir=V(math.cos(angle),0,math.sin(angle))
            local landPoint
            for radius=math.max((hi-lo).X,(hi-lo).Z)*.62,10,-4 do
                local pos=V(mid.X,water+110,mid.Z)+dir*radius
                local hit=workspace:Raycast(pos,-up*121,coast)
                if hit then landPoint=hit.Position break end
            end
            if not landPoint then continue end
            local radius=rng:NextNumber(16,21)
            local centre=V(landPoint.X,water-radius-.65,landPoint.Z)-dir*6
            boulder(centre,radius)
            boulder(centre+dir*(radius*.72)-up*9,radius*.81)
            boulder(centre+dir:Cross(up)*radius*.73-up*6,radius*.67)
        end
        floor.FilterDescendantsInstances=parts
        task.wait()
        for _,p in shelves do
            for _=1,60 do sample(p.Position.X+rng:NextNumber(-16,16),p.Position.Z+rng:NextNumber(-16,16)) end
        end
    end
    return sites
end

local deposits={
    iron={name="ReefMetal",yield="Iron_Ore",size=V(1.54,.56,2.52),lift=.21,material=Enum.Material.Metal,color="6E868F"},
    stone={name="ReefStone",yield="Stone",size=V(2.04,1.41,1.81),lift=.15,material=Enum.Material.Slate,color="898681"},
    sand={name="ReefSand",yield="Sand",size=V(2.58,1.02,2.21),lift=.09,material=Enum.Material.Sand,color="E6BF83"},
}
local function makeNode(folder,site,kind,rng)
    local spec=deposits[kind]
    local p=Instance.new("Part")
    p.Name=spec.name
    p.Anchored=true
    p.CanCollide,p.CanTouch,p.CastShadow=false,false,false
    p.Shape=if kind=="iron" then Enum.PartType.Block else Enum.PartType.Ball
    local scale=rng:NextNumber(.85,1.14)
    p.Size=spec.size*scale
    p.Material=spec.material
    p.Color=Color3.fromHex(spec.color)
    local y=site.normal
    local x=y:Cross(Vector3.zAxis).Unit
    local point=site.pos+y*spec.lift*scale
    p.CFrame=CFrame.fromMatrix(point,x,y)*CFrame.Angles(0,rng:NextNumber(0,2*math.pi),0)
    p:SetAttribute("ReefYield",spec.yield)
    p:SetAttribute("Variation",rng:NextInteger(1,100000))
    p:AddTag("ReefDeposit")
    p.Parent=folder
end

return function(island,water,rng)
    if island:FindFirstChild("ReefDeposits") then return end
    local size=island:GetAttribute("IslandSize")
    local little=if size then size=="Small" else small[island.Name]
    local stones=if little then rng:NextInteger(5,15) else rng:NextInteger(8,20)
    local metals=rng:NextInteger(2,5)
    local sites=findSites(island,water,rng)
    if island.Parent~=workspace or #sites==0 then return end
    local folder=Instance.new("Folder")
    folder.Name="ReefDeposits"
    local used={}
    local function place(kind,count,spacing)
        table.sort(sites,function(a,b) return a[kind]>b[kind] end)
        for _,gap in {spacing,5,3} do
            for _,site in sites do
                if kind=="sand" and site.normal.Y<(if gap==3 then .36 else .58) then continue end
                local clear=true
                for _,pos in used do
                    if (site.pos-pos).Magnitude<gap then clear=false break end
                end
                if clear then
                    makeNode(folder,site,kind,rng)
                    table.insert(used,site.pos)
                    count-=1
                    if count==0 then return end
                end
            end
        end
    end
    place("iron",metals,19)
    place("stone",stones,6)
    place("sand",if little then rng:NextInteger(6,9) else rng:NextInteger(8,13),8)
    folder.Parent=island
end
