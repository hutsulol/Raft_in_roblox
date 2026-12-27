-- Blender exports the hooks and coil. Decode each once per client and
-- share its geometry between all characters, the viewmodel and backpack.
local assets=game:GetService("AssetService")
local encoding=game:GetService("EncodingService")
local V=Vector3.new
local C=CFrame.new
local art={eye=V(.054,-.51,0),tip=V(-.836,.604,0)}
local function meshPart(name,pack,steel)
    local data=encoding:Base64Decode(buffer.fromstring(pack.data))
    local function read(i) return buffer.readu16(data,i) end
    local nv,nn,nf=read(0),read(2),read(4)
    local offset=6
    local function nextVector()
        local i=offset
        offset+=6
        return V(buffer.readi16(data,i),buffer.readi16(data,i+2),buffer.readi16(data,i+4))/16000
    end
    local verts,normals,colors=table.create(nv),table.create(nn),{}
    local lo,hi=V(2,2,2),V(-2,-2,-2)
    for i=1,nv do
        local v=nextVector()
        lo,hi=lo:Min(v),hi:Max(v)
        verts[i]=v
    end
    local center=(lo+hi)*.5
    local mesh=assert(assets:CreateEditableMesh(),"No mesh memory for "..name)
    for i=1,nv do verts[i]=mesh:AddVertex(verts[i]-center) end
    for i=1,nn do normals[i]=mesh:AddNormal(nextVector().Unit) end
    for i,col in pack.palette do colors[i]=mesh:AddColor(Color3.fromHex(col),1) end
    local uv=mesh:AddUV(Vector2.zero)
    for _=1,nf do
        local i=offset
        local id=mesh:AddTriangle(verts[read(i)],verts[read(i+2)],verts[read(i+4)])
        mesh:SetFaceNormals(id,{normals[read(i+6)],normals[read(i+8)],normals[read(i+10)]})
        local color=colors[buffer.readu8(data,i+12)]
        if steel then
            mesh:SetFaceColors(id,{color,colors[buffer.readu8(data,i+13)],colors[buffer.readu8(data,i+14)]})
        else
            mesh:SetFaceColors(id,{color,color,color})
        end
        mesh:SetFaceUVs(id,{uv,uv,uv})
        offset+=if steel then 15 else 13
    end
    -- Discard the topology editing buffers before the shoreline is allocated.
    mesh:RemoveUnused()
    local ok,fixed=pcall(function()
        return assets:CreateEditableMeshAsync(Content.fromObject(mesh),{FixedSize=true})
    end)
    if ok and fixed then
        mesh:Destroy()
        mesh=fixed
    end
    local part=assets:CreateMeshPartAsync(Content.fromObject(mesh))
    part.Name=name.."Mesh"
    part.Anchored=true
    part.CanCollide,part.CanTouch,part.CanQuery,part.CastShadow=false,false,false,false
    part.Color=Color3.new(1,1,1)
    part.Material=if steel then Enum.Material.Metal else Enum.Material.SmoothPlastic
    if steel then part.Reflectance=.18 end
    part.CFrame=C(center)
    part.PivotOffset=C(-center)
    return part
end
local function build(name,pack)
    local part=meshPart(name,pack,false)
    local m=Instance.new("Model")
    m.Name=name
    part.Parent=m
    m.PrimaryPart=part
    if pack.steel then
        -- Both pieces are expressed relative to the same hand grip and scale together.
        local head=meshPart("SteelHead",pack.steel,true)
        head.Parent=m
    end
    if name=="RopeCoil" then
        for _,sign in {-1,1} do
            local turn=part:Clone()
            turn.Name="Turn"..sign
            turn.CFrame=C(0,0,.067*sign)*CFrame.Angles(0,0,.063*sign)*part.CFrame
            turn.Parent=m
        end
    end
    return m
end
-- Regular Parts keep the tool and both rope ends visible without Mesh APIs.
local function simple(name,pack)
    local result=Instance.new("Model")
    result.Name=name
    local function segment(a,b,r,color,steel)
        local part=Instance.new("Part")
        part.Shape=Enum.PartType.Cylinder
        part.Size=V((b-a).Magnitude+.018,r,r)
        part.Color=Color3.fromHex(color)
        part.Material=if steel then Enum.Material.Metal else Enum.Material.SmoothPlastic
        if steel then part.Reflectance=.18 end
        part.Anchored=true
        part.CastShadow=false
        part.CanCollide,part.CanQuery,part.CanTouch=false,false,false
        part.CFrame=CFrame.lookAt((b+a)*.5,b)*CFrame.Angles(0,math.pi/2,0)
        part.Parent=result
    end
    local function ring(at,r,count,color)
        local function pt(i)
            local a=math.pi*2*i/count
            return at+V(math.sin(a)*r,math.cos(a)*r,0)
        end
        for i=1,count do segment(pt(i-1),pt(i),.053,color or "9F693F") end
    end
    if name=="RopeCoil" then
        for i=-1,1 do ring(V(0,-.344,.062*i),.344,16) end
    elseif name=="MetalSalvageHook" then
        local loop=V(0,-.578,0)
        ring(loop,.07,10,"DE4223")
        segment(loop,pack.eye,.09,"C78744")
        segment(V(0,-.49,0),V(0,.51,0),.14,"CD3820")
        segment(V(0,-.46,0),V(0,.41,0),.19,"899C42")
        segment(V(-.125,.51,0),V(.18,.51,0),.14,"DD4923")
        local path={V(.16,.51,0),V(.417,.51,0),V(.417,1.12,0),V(.32,1.24,0),
            V(.16,1.32,0),V(-.06,1.32,0),V(-.27,1.2,0),V(-.32,1.15,0)}
        for i=2,#path do segment(path[i-1],path[i],if i<4 then .15 else .109,"516579",true) end
        segment(path[#path],pack.tip,.064,"667785",true)
        segment(path[#path],V(-.4,.974,0),.064,"667785",true)
        for _,y in {.72,.785,.85} do segment(V(.417,y,0),V(.417,y+.018,0),.154,"EA7623") end
    else
        local stem=V(.025,.355,0)
        segment(art.eye,stem,.13,"AC6C2F")
        ring(art.eye,.08,9)
        segment(stem,V(-.18,.88,0),.161,"EEDDA4")
        segment(V(-.18,.88,0),V(-.5,.995,0),.175,"AC3221")
        segment(V(-.5,.995,0),art.tip,.145,"E24B27")
    end
    result.WorldPivot=CFrame.identity
    return result
end
local function model(name,source)
    local pack=require(script.Parent:WaitForChild(source))
    local ok,result=pcall(build,name,pack)
    if not ok then
        warn("[TideMill] "..name..": "..tostring(result))
        result=simple(name,pack)
    end
    return function() return result:Clone() end
end
art.hook=model("SalvageHook","HookPick")
art.coil=model("RopeCoil","HookCoil")
art.metal=model("MetalSalvageHook","MetalPick")
local metal=require(script.Parent.MetalPick)
art.MetalHook={hook=art.metal,eye=metal.eye,tip=metal.tip}
return art
