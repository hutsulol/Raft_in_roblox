-- Transient visuals are local. Only the reserved deposit and its clock replicate.
local run=game:GetService("RunService")
local rs=game:GetService("ReplicatedStorage")
local press=require(script.Parent:WaitForChild("ClayPress"))
local surf=require(rs:WaitForChild("Surf"))
local V,C,A=Vector3.new,CFrame.new,CFrame.Angles
local up=Vector3.yAxis
local function part(parent,name,hex,round)
    local p=Instance.new("Part")
    p.Name=name
    p.Anchored=true
    p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=false,false,false,false
    p.Color=Color3.fromHex(hex)
    p.Material=Enum.Material.SmoothPlastic
    if round then
        local mesh=Instance.new("SpecialMesh")
        mesh.MeshType=Enum.MeshType.Sphere
        mesh.Parent=p
    end
    p.Parent=parent
    return p
end

-- Breakwater Niagara Entry/Stroke profiles in deck space. Split the cone
-- into two side jets, with large mulch flakes tumbling among the grains.
local palette={"63432B","8C502A","834321","C58741","888633","62682B","513328"}
local function eject(parent,seed)
    local rng=Random.new(seed)
    local pieces={}
    for _,d in {surf.Entry,surf.Stroke} do
        local n=math.round(d.rate*.085)
        for i=1,n do
            local flake=d==surf.Stroke
            local side=if i%2==0 then -1 else 1
            local p=part(parent,"Pulp",palette[rng:NextInteger(1,#palette)],not flake)
            local size=d.size*rng:NextNumber(.71,1.42)
            local speed=rng:NextNumber(.48,.94)
            local v=V(side*d.high.X*speed*1.12,rng:NextNumber(d.low.Y,d.high.Y)*.78,rng:NextNumber(-.24,.55)*d.high.Z)
            table.insert(pieces,{part=p,pos=V(side*(1.34+rng:NextNumber()*d.radius),3.11,rng:NextNumber(.62,1.57)),
                velocity=v,acc=d.force,life=rng:NextNumber(d.life.Min,d.life.Max),
                delay=rng:NextNumber(-.057,.042),spin=rng:NextNumber(5,19)*side,
                size=(if flake then V(2,.43,1) else V(1,.79,1.19))*size})
        end
    end
    return function(frame,age,hit)
        local mass=1-.058*(hit-1)
        for _,e in pieces do
            local t=age-e.delay
            if t<0 or t>e.life then e.part.Transparency=1 continue end
            local pos=e.pos+e.velocity*t*mass+e.acc*(.5*t*t)+V(.21*math.sin(hit+e.spin),0,.31*math.sin(hit*e.spin))
            if pos.Y<.07 then pos=V(pos.X,.07+(.07-pos.Y)*.12,pos.Z) end
            local fade=math.clamp((t/e.life-.66)/.34,0,1)
            e.part.Size=e.size*(1-.82*fade)*mass
            e.part.CFrame=frame*C(pos)*A(e.spin*t,hit+e.spin*t*.6,t*8)
            e.part.Transparency=fade
        end
    end
end

-- The shutter releases one compact plug per impact. Once it clears the lip
-- it travels freely, lands on the previous layer and spreads into the mould.
local function clayShot(parent,template)
    local plug=if template then template:Clone() else part(parent,"Shot","C55532",true)
    plug.Name="ClayShot"
    plug.CastShadow=false
    plug.Parent=parent
    local flecks={}
    for i=1,5 do
        flecks[i]=part(parent,"ClayFleck",if i%2==0 then "D66A39" else "BB4728",true)
    end
    local port=V(-.013,1.49,1.22)
    return function(frame,foot,age,hit)
        local contact=age-press.flight
        if age<0 or contact>.22 then
            plug.Transparency=1
            for _,p in flecks do p.Transparency=1 end
            return
        end
        local u=math.clamp(age/press.flight,0,1)
        local landing=foot+up*((hit-1)*press.height/press.hits)
        local flat=V(landing.X-port.X,0,landing.Z-port.Z)
        -- Travel level through the opening, clearing the lowered shutter.
        -- A higher landing needs less lift to follow the same exit path.
        local arc=.31*(port.Y-landing.Y-.19)
        local lip=.62/math.max(flat.Z,1)
        local side=math.clamp((u-lip)/(1-lip),0,1)
        local pos=port+V(flat.X*side*(1.55-.55*side),
            (landing.Y+.19-port.Y)*u+4*arc*u*(1-u),flat.Z*u)
        local squash=math.clamp(contact/.073,0,1)
        local merge=math.clamp(contact/press.pack,0,1)
        local z=math.sin(u*math.pi)
        local width=.73-.11*z+.55*squash
        local depth=.78+.22*z+.25*squash
        local height=.51-.045*z-.35*squash
        plug.Size=V(width,height,depth)
        local tilt=(1-squash)*(.69*u*u-.035)
        plug.CFrame=frame*C(pos-up*(.088*squash))*A(0,math.atan2(flat.X,flat.Z)*side,0)
            *A(tilt,0,.12*math.sin(3*u+hit)*(1-squash))
        plug.Transparency=math.clamp((merge-.45)/.55,0,1)

        -- A few crumbs of wet clay squeeze sideways on contact and fall back.
        for i,p in flecks do
            local progress=contact/(.126+.018*i)
            if progress<=0 or progress>=1 then p.Transparency=1 continue end
            local angle=i*2.4+hit*.72
            local r=(.27+progress*(.34+.048*i))
            local lift=.09+progress*.05+(.55+.16*(i%3))*progress*(1-progress)
            local length=(.113+.017*(i%3))*(1-progress^2)
            p.Size=V(length*.9,length*.81,length*1.35)
            p.CFrame=frame*C(landing+V(math.sin(angle)*r,lift,math.cos(angle)*r))*A(0,angle,0)
            p.Transparency=progress^3
        end
    end
end

-- One low, asymmetrical slab for the fresh clay, its guide and the flying plug.
-- Shift the shoulder sideways and leave a broad, pressed top.
local function claySkin()
    local assets=game:GetService("AssetService")
    local mesh=assert(assets:CreateEditableMesh())
    local profile={
        {0,.81,0,0,"8E321E"},{.075,.97,0,0,"B84124"},{.189,1,0,0,"CC4D2B"},
        {.325,.96,.019,0,"D85832"},{.444,.90,.048,.016,"CC4827"},
        {.57,.855,.075,.025,"DC5530"},{.678,.81,.087,.028,"EC6D41"},
        {.74,.704,.082,.021,"F08255"},{.752,.49,.075,0,"E76D41"},
        {.747,.26,.055,-.015,"EA7046"},
    }
    local last
    local function face(a,b,c)
        local f=mesh:AddTriangle(a[1],b[1],c[1])
        mesh:SetFaceColors(f,{a[2],b[2],c[2]})
        mesh:SetFaceNormals(f,{a[3],b[3],c[3]})
    end
    for i,d in profile do
        local ring={}
        local color=mesh:AddColor(Color3.fromHex(d[5]),1)
        local before,after=profile[math.max(i-1,1)],profile[math.min(i+1,#profile)]
        local dy,dr=after[1]-before[1],(after[2]-before[2])*.7
        for j=1,28 do
            local a=j*math.pi/14
            local c,s=math.cos(a),math.sin(a)
            local w=d[2]*(1+.085*math.sin(3*a+i*.16)+.049*math.sin(5*a-i*.15)-.06*math.cos(4*a))
            local ridge=math.sin(2*a-.65)+.45*math.cos(3*a+.26*i)
            local y=d[1]+(if i==1 then 0 else math.min(1,d[1]*3)*d[2]*(.067*ridge+.055*s))
            local pt=V(.755*c*w+d[3],y,.619*s*w+d[4])
            local n=V(c*dy,-dr,s*dy).Unit
            ring[j]={mesh:AddVertex(pt),color,mesh:AddNormal(n)}
        end
        if last then
            for j=1,28 do
                local k=j%28+1
                face(last[j],ring[j],ring[k])
                face(last[j],ring[k],last[k])
            end
        end
        if i==1 or i==#profile then
            local top=i>1
            local tip={mesh:AddVertex(if top then V(.055,.736,-.015) else V(0,0,0)),color,mesh:AddNormal(if top then up else -up)}
            for j=1,28 do
                local k=j%28+1
                if top then face(tip,ring[k],ring[j]) else face(tip,ring[j],ring[k]) end
            end
        end
        last=ring
    end
    mesh:RemoveUnused()
    -- The profile starts at the sole. Both the growing mould and the welded
    -- output place the mesh origin half a height above the deck.
    local center=mesh:GetCenter()
    for _,id in mesh:GetVertices() do
        mesh:SetPosition(id,mesh:GetPosition(id)-center)
    end
    local p=assets:CreateMeshPartAsync(Content.fromObject(mesh))
    p.Name="ClaySurface"
    p.Anchored,p.Massless,p.CanCollide,p.CanTouch,p.CanQuery=true,true,false,false,false
    p.Material=Enum.Material.SmoothPlastic
    p.Color=Color3.new(1,1,1)
    p.Size=V(1.59,press.height,1.32)
    return p
end
local skin
local function decorate(m,root,template)
    if not m.Parent or not root.Parent then return end
    local part=template:Clone()
    part.CFrame=root.CFrame*C(0,press.height*.5-.225,0)
    local weld=Instance.new("WeldConstraint")
    weld.Part0,weld.Part1,weld.Parent=root,part,part
    part.Anchored=false
    for _,v in m:GetChildren() do
        if v:IsA("BasePart") then v.LocalTransparencyModifier=1 end
    end
    part.Parent=root
end

local function animate(mill,model,score)
    local start=model:GetAttribute("PourStart")
    local root=model:WaitForChild("Clay",3)
    if not root or not root.Parent then return end
    if skin then
        if root.Transparency==0 then
            decorate(model,root,skin)
        else
            root:GetPropertyChangedSignal("Transparency"):Once(function()
                decorate(model,root,skin)
            end)
        end
    end
    if not start or workspace:GetServerTimeNow()-start>=press.duration then return end
    local fx=Instance.new("Folder")
    fx.Name="ClayPour"
    local cast=if skin then Instance.new("Model") else press.model()
    if skin then
        local surface=skin:Clone()
        surface.CFrame=C(0,press.height*.5,0)
        surface.Parent=cast
    end
    local shapes={}
    local outline
    local localFrame=if skin then C() else C(0,.225,0)*cast.PrimaryPart.CFrame:Inverse()
    for _,p in cast:GetChildren() do
        local cf=localFrame*p.CFrame
        p.CanQuery,p.CastShadow=false,false
        local ghost=p:Clone()
        ghost.Color=Color3.fromHex("FFE9C9")
        ghost.Name="Mould"
        if skin then
            outline=Instance.new("Highlight")
            outline.Adornee=ghost
            outline.DepthMode=Enum.HighlightDepthMode.Occluded
            outline.OutlineColor=Color3.fromHex("FFEBC8")
            outline.FillColor=Color3.fromHex("FFE1BC")
            outline.Parent=ghost
        end
        ghost.Parent=fx
        table.insert(shapes,{p=p,ghost=ghost,offset=cf,size=p.Size})
    end
    cast.Parent=fx
    local shot=clayShot(fx,skin)
    local scatter=eject(fx,math.floor(start*100)%1000000)
    local audio=score({},false,"Compost")
    local step
    step=run.RenderStepped:Connect(function()
        local t=workspace:GetServerTimeNow()-start
        if not model.Parent or not root.Parent or not mill.Parent or root.Transparency==0 or t>press.duration+.6 then
            step:Disconnect()
            fx:Destroy()
            return
        end
        audio(t)
        if t<press.first-.095 then return end
        local base=mill.PrimaryPart.CFrame
        local foot=base:PointToObjectSpace(root.Position)-up*.225
        local hit=math.clamp(1+math.floor((t-press.first+.10)/press.spacing),1,press.hits)
        local age=t-press.impact(hit)
        local fill=press.level(t)
        local spread=press.spread(age)
        scatter(base,age,hit)
        shot(base,foot,age,hit)
        local visible=math.clamp((t-press.first)/.14,0,1)*math.clamp((1-fill)*4,0,1)
        if outline then
            outline.OutlineTransparency=1-.78*visible
            outline.FillTransparency=1-.19*visible
        end
        for _,s in shapes do
            local cf=s.offset
            s.ghost.CFrame=base*C(foot)*cf
            s.ghost.Transparency=1-(if skin then .27 else .165)*visible
            local h=math.max(fill,.012)*(1-.12*spread)
            s.p.CFrame=base*C(foot)*(cf+up*cf.Y*(h-1))
            s.p.Size=s.size*V(1+.074*spread,h,1+.083*spread)
            s.p.Transparency=1-math.min(1,fill*32)
        end
        if not fx.Parent then fx.Parent=workspace end
    end)
end

return function(mill,score)
    local raft=mill.Parent
    local ok,result=pcall(claySkin)
    if ok then skin=result end
    local function watch(m)
        if m.Name=="PressedClay" then task.spawn(animate,mill,m,score) end
    end
    raft.ChildAdded:Connect(watch)
    for _,m in raft:GetChildren() do watch(m) end
end
