-- A soft, view-dependent light on the actual mesh. No beams or screen overlays.
local AssetService=game:GetService("AssetService")
local Collection=game:GetService("CollectionService")
local Run=game:GetService("RunService")
local V,up=Vector3.new,Vector3.yAxis
if require(game:GetService("ReplicatedStorage"):WaitForChild("BuildInfo")).isLobby() then return end
local records={}
local pearl=Color3.fromRGB(255,249,221)
local tag="ReefDeposit"

local function sculpt(kind,seed,mesh,vertices)
    local metal=kind=="Iron_Ore"
    local rng=Random.new(seed)
    local size=if kind=="Sand" then V(2.58,1.02,2.21) elseif metal then V(1.54,.56,2.52) else V(2.04,1.41,1.81)
    local function vertex(p,n,tint)
        local id=mesh:AddVertex(p)
        local colour=mesh:AddColor(tint,1)
        table.insert(vertices,{p=p,n=n,id=colour,vertex=id,tint=tint:Lerp(Color3.new(),.25)})
        return {id,colour}
    end
    local function face(a,b,c)
        local tri=mesh:AddTriangle(a[1],b[1],c[1])
        mesh:SetFaceColors(tri,{a[2],b[2],c[2]})
    end
    local function join(a,b)
        for i=1,#a do
            local j=i%#a+1
            face(a[i],b[i],b[j])
            face(a[i],b[j],a[j])
        end
    end
    if kind=="Sand" then
        -- Low, asymmetric mound. Keep the footing below the reef even on a slope.
        local base,crest=Color3.fromHex("765E48"),Color3.fromHex("C0AE95")
        local edge={}
        for i=1,13 do edge[i]=rng:NextNumber(.84,1.09) end
        local previous
        for _,profile in {{1,-.38,.05},{.99,-.08,.32},{.92,.1,.56},{.69,.55,.72},{.39,.87,.88},{.14,.99,.96}} do
            local ring={}
            local r,y,k=table.unpack(profile)
            for i=1,13 do
                local angle=i*math.pi*2/13
                local dir=V(math.cos(angle),0,math.sin(angle))
                local lift=y+rng:NextNumber(-.075,.075)
                local p=(dir*(r*edge[i])+V(.13*y,lift,-.07*y))*size*.5
                local normal=(dir*r+up*math.max(.04,k*1.52-.43)).Unit
                ring[i]=vertex(p,normal,base:Lerp(crest,k+rng:NextNumber(-.05,.05)))
            end
            if previous then join(previous,ring) end
            previous=ring
        end
        for i=2,#previous-1 do face(previous[1],previous[i+1],previous[i]) end
    elseif not metal then
        local tone=Color3.fromHex(if rng:NextNumber()<.5 then "686765" else "60676D")
        local edge={}
        for i=1,11 do edge[i]=rng:NextNumber(.85,1.11) end
        local previous
        for _,lat in {-1.49,-.79,-.23,.12,.43,.78,1.14,1.53} do
            local ring={}
            for i=1,11 do
                local angle=i*math.pi*2/11
                local dir=V(math.cos(angle),0,math.sin(angle))
                local r=math.cos(lat)*edge[i]*rng:NextNumber(.965,1.035)
                local y=math.sin(lat)
                local p=(dir*r+V(y*.11,y,0))*size*.5
                local n=((dir*math.cos(lat)+up*y)/size).Unit
                ring[i]=vertex(p,n,tone:Lerp(Color3.fromHex("B6ADA2"),.15+.12*y+rng:NextNumber(-.04,.04)))
            end
            if previous then join(previous,ring) end
            previous=ring
        end
        for i=2,#previous-1 do face(previous[1],previous[i+1],previous[i]) end
    else
        -- Two bent, weathered rails and their mounting strap.
        local steel,rust=Color3.fromHex("4B6577"),Color3.fromHex("AF633D")
        local function rod(points,rx,ry,base)
            local previous
            for index,centre in points do
                local axis=(points[math.min(index+1,#points)]-points[math.max(1,index-1)]).Unit
                local x=up:Cross(axis).Unit
                local z=x:Cross(axis).Unit
                local ring={}
                for j=1,10 do
                    local a=j*math.pi*.2
                    local ca,sa=math.cos(a),math.sin(a)
                    local n=(x*ca+z*sa).Unit
                    local p=(centre+x*(rx*ca)+z*(ry*sa))*(size.Z/2.52)
                    ring[j]=vertex(p,n,if rng:NextNumber()<.085 then rust else base)
                end
                if previous then join(previous,ring)
                else for j=2,9 do face(ring[1],ring[j],ring[j+1]) end end
                previous=ring
            end
            for j=2,9 do face(previous[1],previous[j+1],previous[j]) end
        end
        for _,s in {-1,1} do
            local x=.428*s
            rod({V(x,.018,-1.03),V(x,.013,-.6),V(x+.07,.11,-.22),
                V(x-.065,.18,.23),V(x-.1,.015,.78),V(x-.11,.044,1.17+s*.09)},.141,.135,steel)
        end
        rod({V(-.77,0,-1),V(-.65,0,-1),V(0,0,-1),V(.65,0,-1),V(.77,0,-1)},.205,.195,Color3.fromHex("796B5D"))
    end
    return size.Z
end

local function simpleMetal(node)
    local model=Instance.new("Model")
    model.Name="BentSteel"
    local scale=node.Size.Z/2.52
    local function segment(a,b,width,tint)
        local part=Instance.new("Part")
        part.Anchored,part.CanCollide,part.CanTouch,part.CanQuery=true,false,false,false
        part.Material=Enum.Material.Metal
        part.Color=tint
        part.Shape=Enum.PartType.Cylinder
        part.Size=V((b-a).Magnitude+.045,width,width)*scale
        part.CFrame=node.CFrame*CFrame.lookAt((a+b)*(.5*scale),b*scale)*CFrame.Angles(0,math.pi/2,0)
        part.Parent=model
    end
    for _,x in {-.42,.42} do
        local a,b=V(x,0,-.4),V(x-.1,.18,.32)
        segment(V(x,0,-1),a,.25,node.Color)
        segment(a,b,.25,node.Color)
        segment(b,V(x-.1,.02,1.19),.25,node.Color)
    end
    segment(V(-.74,0,-1),V(.74,0,-1),.37,Color3.fromHex("8B6142"))
    model.Parent=node
    node.LocalTransparencyModifier=1
    return model
end

-- Allocate one surface at startup. Creating a separate EditableMesh for every
-- rock can exhaust the same client budget that the ocean and the palms use.
local mesh,art,origin
local pools={Stone={},Iron_Ore={},Sand={}}
local function surface()
    mesh=assert(AssetService:CreateEditableMesh(),"mesh budget")
    -- Keep symmetric, fixed bounds for frustum culling as slots change hands.
    local blank=mesh:AddColor(Color3.new(),0)
    for _,sign in {-1,1} do
        local p=Vector3.one*(sign*68)
        local f=mesh:AddTriangle(mesh:AddVertex(p),mesh:AddVertex(p-Vector3.xAxis*sign),mesh:AddVertex(p-up*sign))
        mesh:SetFaceColors(f,{blank,blank,blank})
    end
    for kind,pool in pools do
        for i=1,(if kind=="Stone" then 16 elseif kind=="Sand" then 10 else 5) do
            local vertices={}
            local length=sculpt(kind,i*721,mesh,vertices)
            table.insert(pool,{vertices=vertices,length=length})
        end
    end
    local part=AssetService:CreateMeshPartAsync(Content.fromObject(mesh),{CollisionFidelity=Enum.CollisionFidelity.Box})
    part.Name="ReefSurface"
    part.Anchored,part.CanCollide,part.CanTouch,part.CanQuery=true,false,false,false
    part.CastShadow=false
    part.Material=Enum.Material.Neon
    part.Color=Color3.fromRGB(212,208,201)
    for _,pool in pools do
        for _,slot in pool do
            for _,v in slot.vertices do mesh:SetPosition(v.vertex,Vector3.zero) end
        end
    end
    art=part
end
task.spawn(function()
    if not pcall(surface) and mesh then mesh:Destroy() mesh=nil end
end)

local function release(rec)
    if rec.slot then
        for _,v in rec.slot.vertices do mesh:SetPosition(v.vertex,Vector3.zero) end
        table.insert(pools[rec.kind],rec.slot)
        rec.slot=nil
    end
    if rec.fallback then rec.fallback:Destroy() rec.fallback=nil end
    if rec.rails then rec.rails:Destroy() rec.rails=nil end
    rec.last=nil
    if rec.part.Parent then rec.part.LocalTransparencyModifier=0 end
end

local function position(rec)
    local cf=rec.part.CFrame-origin
    for _,v in rec.slot.vertices do mesh:SetPosition(v.vertex,cf*(v.p*rec.scale)) end
end
local function show(rec)
    local p=rec.part
    local pool=pools[rec.kind]
    if art and #pool>0 then
        if rec.fallback then release(rec) end
        local index=1+(p:GetAttribute("Variation") or 0)%#pool
        rec.slot=table.remove(pool,index)
        rec.scale=p.Size.Z/rec.slot.length
        position(rec)
        p.LocalTransparencyModifier=1
    elseif not rec.fallback then
        -- Low memory / mesh API unavailable. Keep the physical deposit usable.
        local h=Instance.new("Highlight")
        h.DepthMode=Enum.HighlightDepthMode.Occluded
        h.FillColor,h.OutlineColor=pearl,pearl
        if rec.kind=="Iron_Ore" then rec.rails=simpleMetal(p) end
        h.Adornee=rec.rails or p
        h.Parent=p
        rec.fallback=h
    end
end
local function tint(rec,eye,weight)
    local cf=rec.part.CFrame
    local offset=cf:PointToObjectSpace(eye)/(rec.scale or 1)
    if rec.last and (offset-rec.last).Magnitude<.025 and math.abs(weight-rec.weight)<.01 then return end
    rec.last,rec.weight=offset,weight
    if rec.fallback then
        local k=math.abs(offset.Unit.Y)
        rec.fallback.OutlineTransparency=1-weight*(.35+.44*k)
        rec.fallback.FillTransparency=1-weight*(.08+.14*(1-k))
        return
    end
    for _,v in rec.slot.vertices do
        local normal=v.n
        local cosine=math.abs((offset-v.p).Unit:Dot(normal))
        local rim=math.max(0,1-cosine*1.54)
        local intensity=weight*(.74*rim*rim+.11*rim+.02*(1-cosine))
        mesh:SetColor(v.id,v.tint:Lerp(pearl,intensity))
    end
end

local function add(p)
    local kind=p:GetAttribute("ReefYield")
    if pools[kind] and not records[p] then records[p]={part=p,kind=kind} end
end
Collection:GetInstanceAddedSignal(tag):Connect(add)
Collection:GetInstanceRemovedSignal(tag):Connect(function(p)
    if records[p] then release(records[p]) records[p]=nil end
end)
for _,p in Collection:GetTagged(tag) do add(p) end

local elapsed,scan=0,0
local close={}
Run.Heartbeat:Connect(function(dt)
    elapsed+=dt
    scan-=dt
    if elapsed<1/30 then return end
    elapsed=0
    local cam=workspace.CurrentCamera
    local water=workspace:GetAttribute("WaterY")
    if not cam or not water then return end
    local eye=cam.CFrame.Position
    local dive=math.clamp((water-eye.Y+1)*.52,0,1)
    if scan<=0 then
        scan=.2
        table.clear(close)
        local rebase=not origin or (eye-origin).Magnitude>18
        if rebase then origin=eye end
        for p,rec in records do
            rec.range=(p.Position-eye).Magnitude
            if rec.range<46 and p:IsDescendantOf(workspace) then
                table.insert(close,rec)
            elseif rec.slot or rec.fallback then
                release(rec)
            end
        end
        if art then
            art.CFrame=CFrame.new(origin)
            art.Parent=if #close>0 then workspace else nil
        end
        table.sort(close,function(a,b) return a.range<b.range end)
        for _,rec in close do
            if not rec.slot then show(rec)
            elseif rebase then position(rec) end
        end
    end
    for _,rec in close do
        if rec.slot or rec.fallback then tint(rec,eye,dive*math.clamp((46-rec.range)/14,0,1)) end
    end
end)
