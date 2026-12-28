-- Build a separate, local copy from the matching Ocean base. Never write to the source place.
local fs, r, luau = require("@lune/fs"), require("@lune/roblox"), require("@lune/luau")
local args = require("@lune/process").args
local input, dir = assert(args[1]), assert(args[2])
local set = require("./catalog")
local output = dir.."/"..set.file
assert(input ~= output and not fs.isFile(output), "Use a new local destination")
local game = r.deserializePlace(fs.readFile(input))
local server, client, rs = game.ServerScriptService, game.StarterPlayer.StarterPlayerScripts, game.ReplicatedStorage
local expected = {}
local function install(folder, name, class, src)
	local old = folder:FindFirstChild(name)
	if not old and class ~= "ModuleScript" then error("Missing "..name) end
	local item = old or r.Instance.new(class)
	assert(item.ClassName == class, name)
	local source = fs.readFile("src/"..src)
	luau.compile(source)
	item.Name, item.Source, item.Parent = name, source, folder
	if item:IsA("BaseScript") then assert(not item.Disabled, name.." disabled") end
	expected[item:GetFullName()] = source
end
install(server,"WorldEventSpawner","Script","ServerScriptService/WorldEventSpawner.server.lua")
if set.pirate then
	install(server,"IslandCrews","Script","ServerScriptService/IslandCrews.server.lua")
end
install(client,"CoveSurface","LocalScript","StarterPlayerScripts/CoveSurface.client.lua")
install(client,"CoveShore","ModuleScript","StarterPlayerScripts/CoveShore.lua")
for _,id in set.ids do
	local model, atlas = id.."Isle_SCENE",id.."Atlas"
	assert(not rs:FindFirstChild(model) and not rs:FindFirstChild(atlas), "Use the unpatched Ocean base")
	local island = r.deserializeModel(fs.readFile("src/ReplicatedStorage/"..model..".rbxm"))[1]
	assert(island.Name == model)
	island.Parent = rs
	local folder = r.Instance.new("Folder")
	folder.Name,folder.Parent = atlas,rs
	for _,file in fs.readDir("src/ReplicatedStorage/"..atlas) do
		local key = file:match("^(%w+)%.lua$")
		if key then install(folder,key,"ModuleScript","ReplicatedStorage/"..atlas.."/"..file) end
	end
end
local bytes = r.serializePlace(game)
local check = r.deserializePlace(bytes)
local total = 0
for _,item in check:GetDescendants() do
	local key=item:GetFullName()
	if expected[key] then
		assert(item.Source == expected[key],key)
		total += 1
		expected[key] = nil
	end
end
assert(next(expected) == nil,"missing source")
local assets = check.ReplicatedStorage
for _,id in set.ids do
	local m=assets[id.."Isle_SCENE"]
	assert(m.PrimaryPart==m.Surfaces.Datum and m:GetAttribute("BeachFacesRaft"))
	local recipe=set.islands[id]
	assert(m:GetAttribute("MapDefense")== (recipe.defense or 0) and not m:FindFirstChild("Enemies"))
	assert(m:GetAttribute("IslandSize")==recipe.size and m:GetAttribute("MapName")==recipe.name)
	assert(check.ServerScriptService.WorldEventSpawner.Source:find('name = "'..m.Name..'"',1,true))
	local hasWatch=check.ServerScriptService.IslandCrews.Source:find(m.Name,1,true)~=nil
	assert(hasWatch==set.pirate)
	if recipe.site then
		local x,y,z=unpack(recipe.site)
		local site=m.Markers.BusinessSite
		assert(site:GetAttribute("Industry")==recipe.business and site:GetAttribute("Product")==recipe.product)
		assert(site.PlotCenter.CFrame.Position==r.Vector3.new(x,y,z))
		assert(site.PlotCenter:GetAttribute("SizeXZ")==r.Vector2.new(80,66))
		assert(site.BuildingOrigin.CFrame.Position==r.Vector3.new(x,y,z-6))
		assert(site.BuildingOrigin.CFrame.LookVector.Z>.99 and site.BuildingOrigin:GetAttribute("SizeXZ")==r.Vector2.new(46,32))
		for _,role in {"Intake","Dispatch","Work"} do
			local stops=site[role]:GetChildren()
			assert(#stops>=4)
			for _,pin in stops do
				local p=pin.CFrame.Position
				assert(p.Y==y and math.abs(p.X-x)<40 and math.abs(p.Z-z)<33)
				assert(not pin.CanCollide and not pin.CanTouch and not pin.CanQuery)
			end
		end
	end
	if hasWatch then
		for post,path in recipe.posts do
			for i,pt in path do
				local label = "Pt_"..post..(if i==1 then "" else "_Way"..(i-1))
				local marker = m.Markers[label]
				local v=marker.CFrame.Position
				assert(v.X==pt[1] and v.Z==pt[2] and v.Y>3.5 and marker.Anchored and not marker.CanCollide)
			end
		end
		for _,crew in recipe.crew do
			local npc=assert(assets:FindFirstChild("Pirate_"..crew,true),crew)
			assert(npc:FindFirstChildWhichIsA("Humanoid",true),crew)
		end
	end
	assert(check.StarterPlayer.StarterPlayerScripts.CoveShore.Source:find(m.Name..' = "'..id..'Atlas"',1,true))
	assert(check.StarterPlayer.StarterPlayerScripts.CoveSurface.Source:find(m.Name..' = "'..id..'Atlas"',1,true))
	local geo=luau.load(assets[id.."Atlas"].Geometry.Source)()
	local ground,foliage = 0,0
	for _,p in m:GetDescendants() do
		assert(not p:IsA("Humanoid") and not p:IsA("LuaSourceContainer") and not p:IsA("ProximityPrompt"))
		if p:IsA("BasePart") then
			assert(p.Anchored)
			if not p:IsA("MeshPart") and not p:IsA("WedgePart") then assert(p.Transparency==1) end
		end
		if p:IsA("WedgePart") then
			assert(p.CanCollide and p.CanQuery and p.Name:sub(1,8)=="CoveFace")
			ground+=1
		elseif p:IsA("MeshPart") then
			assert(p.GroundAnchor and p.MeshContent.Uri:match("^rbxassetid://%d+$"),p:GetFullName())
			foliage+=1
		end
	end
	assert(ground==2*#geo.faces and #assets[id.."Atlas"]:GetChildren()==geo.bands+1)
	print(id,ground,"ground pieces",foliage,"anchored meshes",geo.bands,"bands")
end
assert(assets.LightkeepIsle_SCENE.Lighthouse and assets.SmugglerIsle_SCENE.Markers.Pt_Shore)
assert(not check.ServerScriptService:FindFirstChild("WildIslesPreview"))
if set.pirate then
    for _,id in {"Sisters","Breach","Highwater"} do
        assert(assets[id.."Isle_SCENE"].PrimaryPart and assets[id.."Atlas"].Geometry)
    end
end
fs.writeFile(output,bytes)
print("Local build OK",total,"scripts & modules",#bytes,"bytes")
