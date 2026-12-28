-- Use the same triangles as CoveSurface and its physical shoreline. Static work
-- happens once per spawn. Only the waterline crossings move with the waves.
local rs = game:GetService("ReplicatedStorage")
local foam = Color3.fromRGB(224, 252, 248)
local Shore = {}
local atlases = {
    StartIsle_SCENE = "CoveAtlas",
    BastionIsle_SCENE = "BastionAtlas",
    LightkeepIsle_SCENE = "LightkeepAtlas",
    SmugglerIsle_SCENE = "SmugglerAtlas",
    SistersIsle_SCENE = "SistersAtlas",
    BreachIsle_SCENE = "BreachAtlas",
    HighwaterIsle_SCENE = "HighwaterAtlas",
    FangsIsle_SCENE = "FangsAtlas",
    NeckIsle_SCENE = "NeckAtlas",
    JawsIsle_SCENE = "JawsAtlas",
    MangoBowlIsle_SCENE = "MangoBowlAtlas",
    EbbIsle_SCENE = "EbbAtlas",
    SailIsle_SCENE = "SailAtlas",
    PincerIsle_SCENE = "PincerAtlas",
    NeedleIsle_SCENE = "NeedleAtlas",
    RibbonIsle_SCENE = "RibbonAtlas",
    CrownIsle_SCENE = "CrownAtlas",
}
local coasts = {}
local active
local function smooth(a, b, x)
    local f = math.clamp((x-a)/(b-a), 0, 1)
    return f*f*(3-2*f)
end

-- Cache depth on a 3-stud grid. Barycentric sampling follows the reef ledges,
-- including the deep channel in the middle of the approach.
local function field(geo, home)
    local values = table.create(97*97, 0)
    local points, faces = {}, {}
    for i, v in geo.vertices do
        points[i] = home * Vector3.new(v[1],v[2],v[3])
    end
    for _, f in geo.faces do
        local a,b,c = geo.vertices[f[1]],geo.vertices[f[2]],geo.vertices[f[3]]
        local lo,hi = math.min(a[2],b[2],c[2]),math.max(a[2],b[2],c[2])
        if lo < 1 and hi > -2 then table.insert(faces, f) end
        if hi < -40 then continue end
        local bx,bz = b[1]-a[1],b[3]-a[3]
        local cx,cz = c[1]-a[1],c[3]-a[3]
        local det = bx*cz-bz*cx
        if math.abs(det)<.00001 then continue end
        local x0,x1 = math.ceil(math.min(a[1],b[1],c[1])/3),math.floor(math.max(a[1],b[1],c[1])/3)
        for z = math.ceil(math.min(a[3],b[3],c[3])/3),math.floor(math.max(a[3],b[3],c[3])/3) do
            for x=x0,x1 do
                local dx,dz = 3*x-a[1],3*z-a[3]
                local u,v = (dx*cz-dz*cx)/det,(dz*bx-dx*bz)/det
                if u>=0 and v>=0 and u+v<=1 then
                    local y = a[2]+(b[2]-a[2])*u+(c[2]-a[2])*v
                    values[(z+44)*97+x+49] = math.exp(math.min(0,y)/15)*smooth(-40,-20,y)
                end
            end
        end
    end
    local function light(x,z)
        if math.abs(x-home.X)>220 or math.abs(z-home.Z)>220 then return 0 end
        local p = home:PointToObjectSpace(Vector3.new(x,home.Y,z))
        local u,v = p.X/3+48,p.Z/3+44
        if u<0 or v<0 or u>=96 or v>=96 then return 0 end
        local i,j = math.floor(u),math.floor(v)
        local k = i+97*j+1
        return math.lerp(math.lerp(values[k],values[k+1],u-i),
            math.lerp(values[k+97],values[k+98],u-i),v-j)
    end
    return light, points, faces
end

-- A feathered crest strip per crossing triangle, as on the LowBay coast.
-- Extend Whitecaps once on demand. A second EditableMesh can exceed the
-- client's memory budget after the terrain texture and models have loaded.
local strips,used,clear = {},0,nil
local function reserve(mesh,count)
    if count<=#strips then return end
    clear = clear or mesh:AddColor(foam,0)
    local function face(a,b,c)
        local f = mesh:AddTriangle(a[1],b[1],c[1])
        mesh:SetFaceColors(f,{a[2],b[2],c[2]})
        mesh:SetFaceUVs(f,{a[3],b[3],c[3]})
    end
    for j=#strips+1,count do
        local strip = {}
        for i=1,6 do
            local tint = if i==2 or i==5 then mesh:AddColor(foam,0) else clear
            strip[i] = {mesh:AddVertex(Vector3.new((i-1)%3,0,if i>3 then 1 else 0)),tint,mesh:AddUV(Vector2.zero)}
        end
        for i=1,2 do
            face(strip[i],strip[i+3],strip[i+1])
            face(strip[i+1],strip[i+3],strip[i+4])
        end
        strips[j] = strip
    end
end

local function setup(island)
    if not atlases[island.Name] or not island:IsA("Model") then return end
    local surfaces = island:WaitForChild("Surfaces",30)
    local datum = surfaces and surfaces:WaitForChild("Datum",10)
    if not datum then return end
    local geo = require(rs:WaitForChild(atlases[island.Name]):WaitForChild("Geometry"))
    if island.Parent~=workspace then return end
    local light,points,faces = field(geo,datum.CFrame)
    local state = {home=datum.CFrame,light=light,points=points,faces=faces,dist={},edges={},first={},last={}}
    state.hasOutlets = island.Name == "StartIsle_SCENE"
    coasts[island] = state
    island.AncestryChanged:Once(function()
        coasts[island] = nil
        if active==state then active=nil end
    end)
end

function Shore.current(eye)
    local nearest, best = nil, math.huge
    for _, coast in pairs(coasts) do
        local distance = (coast.home.Position-eye).Magnitude
        if distance < best then nearest, best = coast, distance end
    end
    active = nearest
    return active
end

local function put(mesh,strip,offset,v)
    for i=1,3 do
        local node = strip[offset+i]
        mesh:SetPosition(node[1],v[i])
        mesh:SetUV(node[3],v[i+3])
    end
    mesh:SetColorAlpha(strip[offset+2][2],v.strength)
end

local offsets = {-.45,.43,2.1}
local function trim(mesh,count)
    for i=count+1,used do
        mesh:SetColorAlpha(strips[i][2][2],0)
        mesh:SetColorAlpha(strips[i][5][2],0)
    end
    used=count
end

function Shore.draw(mesh,pivot,t,storm,opacity,eye,heightAt)
    local s = active
    local fade = if s then 1-smooth(285,430,(eye-s.home.Position).Magnitude) else 0
    if opacity*fade<=0 then
        trim(mesh,0)
        return
    end
    local points = s.points
    local dist,edges,first,last = s.dist,s.edges,s.first,s.last
    table.clear(dist)
    table.clear(edges)
    local function cross(i,j)
        if i>j then i,j=j,i end
        local key = i*65536+j
        if not edges[key] then
            local p = points[i]:Lerp(points[j],dist[i]/(dist[i]-dist[j]))
            edges[key] = {p=p,dir=Vector3.zero}
        end
        return edges[key]
    end
    local count = 0
    for _,f in s.faces do
        for _,id in f do
            if not dist[id] then dist[id]=points[id].Y-heightAt(points[id]) end
        end
        local a,b,c = f[1],f[2],f[3]
        local da,db,dc = dist[a]>0,dist[b]>0,dist[c]>0
        if da==db and db==dc then continue end
        if da==db then a,b,c=c,a,b elseif da==dc then a,b,c=b,c,a end
        local p,q = cross(a,b),cross(a,c)
        local d = q.p-p.p
        local normal = Vector3.new(-d.Z,0,d.X)
        if normal.Magnitude<.00001 then continue end
        if normal:Dot(points[a]-points[b])*dist[a]>0 then normal=-normal end
        normal=normal.Unit
        p.dir+=normal
        q.dir+=normal
        count+=1
        first[count],last[count] = p,q
    end
    reserve(mesh,count)
    local driftU,driftV = (t*.047)%1,(t*.096)%1
    for _,v in edges do
        local p = v.p
        local n = if v.dir.Magnitude>.01 then v.dir.Unit else Vector3.zero
        local variation = math.noise(p.X*.26,p.Z*.26,t*.56)
        local width = math.clamp(1+.25*math.sin(1.7*t+p.X*.21+p.Z*.11)+variation*.6,.55,1.48)*(1+.3*storm)
        for i,offset in offsets do
            local q = p+n*(offset*width)
            local lip = if i==2 then .15 else .045
            v[i] = Vector3.new(q.X,heightAt(q)+lip,q.Z)-pivot
            v[i+3] = Vector2.new(q.X/6.1+driftU,q.Z/6.1-driftV)
        end
        -- Leave the two runoff pools readable inside the foam.
        local localP = s.home:PointToObjectSpace(p)
        local pool = math.min((localP.X+65)^2+(localP.Z-51)^2,(localP.X-42)^2+(localP.Z-75)^2)
        v.strength = fade*math.clamp(1+variation*.35,.7,1)*(s.hasOutlets and smooth(30,165,pool) or 1)
    end
    for i=1,count do
        put(mesh,strips[i],0,first[i])
        put(mesh,strips[i],3,last[i])
    end
    trim(mesh,count)
end

workspace.ChildAdded:Connect(setup)
for _,island in workspace:GetChildren() do
    if atlases[island.Name] then task.spawn(setup,island) end
end
return Shore
