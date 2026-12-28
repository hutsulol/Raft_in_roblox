-- Lune. Reuse the game's native part library and imported LowBay foliage.
local r,fs,serde=require("@lune/roblox"),require("@lune/fs"),require("@lune/serde")
local root=assert(require("@lune/process").args[1])
local planned=table.find(require("@lune/process").args,"--plans")
local ids=if planned then serde.decode("json",fs.readFile(root.."/plans.json")) else require("./catalog").ids
for _,key in ids do
    local args=require("@lune/process").args
    if planned and args[3] and not table.find(args,key) then continue end
    local dir=root.."/"..key
    local spec=serde.decode("json",fs.readFile(dir.."/spec.json"))
    local V,C=r.Vector3.new,r.CFrame.new
    local function new(kind,name,parent)
        local o=r.Instance.new(kind)
        o.Name,o.Parent=name,parent
        return o
    end
    local island=new("Model",spec.id,nil)
    for _,group in r.deserializeModel(fs.readFile(dir.."/landscape.rbxmx")) do group.Parent=island end
    island.PrimaryPart=island.Surfaces.Datum
    island.ModelStreamingMode=r.Enum.ModelStreamingMode.Persistent
    for attr,value in {
        AuthoredWaterY=0, BeachFacesRaft=true, MapSize=string.lower(spec.size), IslandSize=spec.size,
        MapName=spec.name, MapDefense=spec.defense or 0, Design="Tideglass – "..spec.name,
    } do island:SetAttribute(attr,value) end
    local marks=new("Folder","Markers",island)
    local bound=new("Part","island_terrain_Bounds",marks)
    bound.Size,bound.CFrame=V(spec.bounds[1],6,spec.bounds[2]),C()
    bound.Transparency,bound.Anchored=1,true
    bound.CanCollide,bound.CanQuery,bound.CanTouch,bound.CastShadow=false,false,false,false

    -- These are navigation markers only. IslandCrews supplies the actual NPCs on spawn.
    for name,pt in spec.markers or {} do
        local marker=new("Part",name,marks)
        local pos=V(unpack(pt))
        local landing=spec.route[1]
        marker.CFrame=r.CFrame.lookAt(pos,V(landing[1],pos.Y,landing[2]))
        marker.Size=V(.25,.25,.25)
        marker.Transparency,marker.Anchored=1,true
        marker.CanCollide,marker.CanQuery,marker.CanTouch,marker.CastShadow=false,false,false,false
    end

    -- Only non-interactive layout references. Keep these out of the enemy marker namespace.
    if spec.site then
        local x,y,z=unpack(spec.site)
        local site=new("Folder","BusinessSite",marks)
        site:SetAttribute("Industry",spec.business)
        site:SetAttribute("Product",spec.product)
        local function reference(parent,name,cf)
            local pin=new("Part",name,parent)
            pin.Size,pin.CFrame=V(.2,.2,.2),cf
            pin.Transparency,pin.Anchored=1,true
            pin.CanCollide,pin.CanQuery,pin.CanTouch,pin.CastShadow=false,false,false,false
            return pin
        end
        -- Floor-centre pivots. A Roblox model's front (-Z) will face the yard (+Z).
        local facing=r.CFrame.Angles(0,math.pi,0)
        local plot=reference(site,"PlotCenter",C(x,y,z))
        plot:SetAttribute("SizeXZ",r.Vector2.new(80,66))
        local building=reference(site,"BuildingOrigin",C(x,y,z-6)*facing)
        building:SetAttribute("SizeXZ",r.Vector2.new(46,32))
        for _,role in {"Intake","Dispatch","Work"} do
            local loop=new("Folder",role,site)
            for i,pt in spec.stations[role] do
                local nextPt=spec.stations[role][i % #spec.stations[role]+1]
                reference(loop,("Stop%02d"):format(i),r.CFrame.lookAt(V(unpack(pt)),V(unpack(nextPt))))
            end
        end
    end

    if planned then
        island:SetAttribute("IslandType",spec.kind)
        local function pin(parent,name,pt,size,turn)
            local p=new("Part",name,parent)
            p.Size,p.CFrame=V(.2,.2,.2),C(unpack(pt))
            if turn then p.CFrame*=r.CFrame.Angles(0,math.pi,0) end
            if size then p:SetAttribute("SizeXZ",r.Vector2.new(unpack(size))) end
            p.Transparency,p.Anchored=1,true
            p.CanCollide,p.CanQuery,p.CanTouch,p.CastShadow=false,false,false,false
        end
        for _,pad in spec.pads do
            if pad.role=="BusinessSite" and spec.site then continue end
            local site=new("Folder",pad.role,marks)
            pin(site,"PlotCenter",pad.center,pad.size)
            if pad.role~="Camp" then
                local x,y,z=unpack(pad.center)
                pin(site,"BuildingOrigin",{x,y,z+pad.offset},pad.building,true)
            end
        end
        local posts=new("Folder","Guards",marks)
        for group,points in spec.postPoints do
            local folder=new("Folder",group,posts)
            for i,pt in points do pin(folder,("Post%02d"):format(i),pt) end
        end
        local loot=new("Folder","Loot",marks)
        for i,pt in spec.loot do pin(loot,("Spot%02d"):format(i),pt) end
    end
    local solids={}
    for _,p in island:GetDescendants() do
        if p:IsA("BasePart") and p.CanCollide and not p:IsA("WedgePart") then
            local s=p.Size
            table.insert(solids,{p.Name,{p.CFrame:GetComponents()},{s.X,s.Y,s.Z}})
        end
    end
    fs.writeFile(dir.."/solids.json",serde.encode("json",solids))
    fs.writeFile("src/ReplicatedStorage/"..spec.id..".rbxm",r.serializeModel({island}))
    if planned then
        local atlas=new("Folder",key.."Atlas",nil)
        local path="src/ReplicatedStorage/"..atlas.Name
        for _,file in fs.readDir(path) do
            local label=file:match("^(%w+)%.lua$")
            if label then
                local m=new("ModuleScript",label,atlas)
                m.Source=fs.readFile(path.."/"..file):gsub("\r\n","\n")
                require("@lune/luau").compile(m.Source)
            end
        end
        local file=dir.."/"..spec.id..".rbxmx"
        fs.writeFile(file,r.serializeModel({island,atlas},true))
        local model,data=unpack(r.deserializeModel(fs.readFile(file)))
        assert(model.Name==spec.id and model.PrimaryPart==model.Surfaces.Datum)
        assert(data.Name==atlas.Name and data.Geometry.Source==atlas.Geometry.Source)
        assert(#model.Markers.Loot:GetChildren()==#spec.loot)
        for _,pad in spec.pads do
            local site=model.Markers[pad.role]
            assert(site.PlotCenter.CFrame.Position==V(unpack(pad.center)))
            assert(site.PlotCenter:GetAttribute("SizeXZ")==r.Vector2.new(unpack(pad.size)))
            if pad.role~="Camp" then
                assert(site.BuildingOrigin.CFrame.LookVector.Z>.99)
                assert(site.BuildingOrigin:GetAttribute("SizeXZ")==r.Vector2.new(unpack(pad.building)))
            end
        end
        local count=0
        for _,p in model:GetDescendants() do
            assert(not p:IsA("LuaSourceContainer") and not p:IsA("Humanoid"))
            if p:IsA("WedgePart") then count+=1 end
            if p:IsA("BasePart") then assert(p.Anchored) end
        end
        assert(count==2*#require("@lune/luau").load(data.Geometry.Source)().faces)
    end
    print(spec.name, #island:GetDescendants(), "instances")
end
