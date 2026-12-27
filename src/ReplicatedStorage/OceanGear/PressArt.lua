-- Server pivots drive all six pieces. The UVs and four shared colour maps
-- come from the same Tripo export; no Studio-only texture paths.
local assets=game:GetService("AssetService")
local encoding=game:GetService("EncodingService")
local modules=script.Parent:WaitForChild("PressMeshes")
local maps=script.Parent:WaitForChild("PressMaps")
local function unpackData(package)
    return encoding:DecompressBuffer(encoding:Base64Decode(buffer.fromstring(package.data)),Enum.CompressionAlgorithm.Zstd)
end
local function readMap(name)
    local package=require(maps:WaitForChild(name))
    local size=Vector2.new(package.size,package.size)
    local pixels=unpackData(package)
    assert(buffer.len(pixels)==package.size*package.size*4,"bad press map")
    local image=assert(assets:CreateEditableImage({Size=size}),"image budget")
    image:WritePixelsBuffer(Vector2.zero,size,pixels)
    return Content.fromObject(image)
end
local function decode(name,textures)
    local package=require(modules:WaitForChild(name))
    local data=unpackData(package)
    local nv,nf=buffer.readu16(data,0),buffer.readu16(data,2)
    assert(buffer.len(data)==4+nv*16+nf*6,"bad press geometry")
    local mesh=assert(assets:CreateEditableMesh(),"editable budget")
    if textures[package.map]==nil then
        local ok,texture=pcall(readMap,package.map)
        if not ok then warn("[TideMill] Vertex colour fallback",package.map,texture) end
        textures[package.map]=ok and texture or false
    end
    local texture=textures[package.map]
    local ids,colors,normals,uv={},{},{},{}
    local neutral=mesh:AddColor(Color3.new(1,1,1),1)
    local zero=mesh:AddUV(Vector2.zero)
    local at=4
    local function pos(i) return buffer.readi16(data,i)/3000 end
    -- Weld positions only. Each face corner keeps its own UV and normal.
    local positions,axes,palette,coords={},{},{},{}
    for i=0,nv-1 do
        local v=Vector3.new(pos(at),pos(at+2),pos(at+4))
        local n=Vector3.new(buffer.readi8(data,at+6),buffer.readi8(data,at+7),buffer.readi8(data,at+8))
        if not positions[v] then positions[v]=mesh:AddVertex(v) end
        if not axes[n] then axes[n]=mesh:AddNormal(if n.Magnitude>.01 then n.Unit else Vector3.yAxis) end
        ids[i],normals[i]=positions[v],axes[n]
        if texture then
            local key=buffer.readu32(data,at+12)
            if not coords[key] then
                coords[key]=mesh:AddUV(Vector2.new(buffer.readu16(data,at+12)/65535,buffer.readu16(data,at+14)/65535))
            end
            uv[i],colors[i]=coords[key],neutral
        else
            local c=Vector3.new(buffer.readu8(data,at+9),buffer.readu8(data,at+10),buffer.readu8(data,at+11))
            if not palette[c] then palette[c]=mesh:AddColor(Color3.fromRGB(c.X,c.Y,c.Z),1) end
            uv[i],colors[i]=zero,palette[c]
        end
        at+=16
    end
    for i=1,nf do
        local a,b,c=buffer.readu16(data,at),buffer.readu16(data,at+2),buffer.readu16(data,at+4)
        if ids[a]==ids[b] or ids[b]==ids[c] or ids[a]==ids[c] then at+=6 continue end
        local id=mesh:AddTriangle(ids[a],ids[b],ids[c])
        mesh:SetFaceNormals(id,{normals[a],normals[b],normals[c]})
        mesh:SetFaceColors(id,{colors[a],colors[b],colors[c]})
        mesh:SetFaceUVs(id,{uv[a],uv[b],uv[c]})
        at+=6
    end
    mesh:RemoveUnused()
    local fixed=assets:CreateEditableMeshAsync(Content.fromObject(mesh),{FixedSize=true})
    if fixed then mesh:Destroy() mesh=fixed end
    local part=assets:CreateMeshPartAsync(Content.fromObject(mesh))
    part.Name=name.."Surface"
    part.Color=Color3.new(1,1,1)
    if texture then part.TextureContent=texture end
    return part
end
local function render(part,target,offset)
    part.Anchored=false
    part.Massless=true
    part.CanCollide,part.CanQuery,part.CanTouch=false,false,false
    part.EnableFluidForces=false
    part.Material=Enum.Material.SmoothPlastic
    part.CFrame=target.CFrame*offset
    local joint=Instance.new("Weld")
    joint.Part0,joint.Part1,joint.C0=target,part,offset
    joint.Parent=part
    part.Parent=target
    return part
end
local function fallback(rig)
    local parts={}
    local function draw(name,x,y,z,sx,sy,sz,color,round)
        local p=Instance.new("Part")
        p.Size=Vector3.new(sx,sy,sz)
        p.Color=Color3.fromHex(color)
        if round then p.Shape=Enum.PartType.Cylinder end
        table.insert(parts,render(p,rig[name],CFrame.new(x,y,z)))
    end
    for _,side in {-1,1} do
        draw("Chassis",1.94*side,0,0,.32,6.38,.42,"173653")
        draw("Chassis",1.94*side,-3,0,.53,.35,4,"285183")
        draw("Hopper",1.55*side,0,0,.27,2.85,3,"147183")
        draw("Drive",1.95*side,0,0,.5,1.79,1.79,"385474",true)
    end
    draw("Drive",0,0,0,4,.32,.32,"536073",true)
    draw("Motor",0,0,0,1.27,1.22,1.22,"27507A",true)
    draw("Chassis",0,2.93,0,4,.24,.24,"2C4E68",true)
    draw("Hopper",0,-.45,0,3.21,1.92,2.96,"105467")
    draw("Hopper",0,.89,-1.34,3.21,1.1,.22,"176C7D")
    draw("Hopper",0,.5,1.53,3.28,.13,.69,"30A5A8")
    draw("Shutter",0,0,0,1.13,.85,.25,"113547")
    for i=-1,1 do
        draw("Shutter",.31*i,0,.12,.1,.76,.12,"208E9A")
        draw("Ram",0,.65*i,0,3.43,.62,1.9,"51697B")
    end
    return parts
end
return function(rig)
    local simple=fallback(rig)
    local textures={}
    for _,name in {"Hopper","Chassis","Ram","Shutter","Motor","Drive"} do
        local ok,part=pcall(decode,name,textures)
        if not ok then
            warn("[TideMill] Using simple rig",name,part)
            continue
        end
        if not rig.Parent then part:Destroy() return end
        part.Size=rig[name].Size
        for _,p in simple do if p.Parent==rig[name] then p:Destroy() end end
        render(part,rig[name],CFrame.identity)
        task.wait()
    end
end
