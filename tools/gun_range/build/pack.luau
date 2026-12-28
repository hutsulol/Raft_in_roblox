-- Запуск из корня проекта после convert.py.
local R,fs,serde=require("@lune/roblox"),require("@lune/fs"),require("@lune/serde")
local out="out/gun_range/"
local base="rbxasset://RaftGunsLocal/"
local models=serde.decode("json",fs.readFile(out.."models.json"))
local V,CF=R.Vector3.new,R.CFrame.new
local function new(kind,name,parent)
	local obj=R.Instance.new(kind)
	obj.Name,obj.Parent=name,parent
	return obj
end
local function part(parent,name,pos,size,color,kind)
	local p=new(kind or "Part",name,parent)
	p.Anchored,p.Size,p.CFrame=true,size,CF(pos)
	p.Color=R.Color3.fromHex(color)
	p.Material=R.Enum.Material.SmoothPlastic
	return p
end
local game=R.Instance.new("DataModel")
local rs=game:GetService("ReplicatedStorage")
local server=game:GetService("ServerScriptService")
local client=new("StarterPlayerScripts","StarterPlayerScripts",game:GetService("StarterPlayer"))
game:GetService("StarterPlayer").LoadCharacterAppearance=false
local hammer=new("Tool","Hammer",game:GetService("StarterPack"))
hammer.RequiresHandle,hammer.CanBeDropped,hammer.ToolTip=false,false,"Подбор пушки"
local world=game:GetService("Workspace")
world.StreamingEnabled=false
world:SetAttribute("AutoTest",true)
local folder=new("Folder","RaftGuns",rs)
for name,parts in models do
	local m=new("Model",name,folder)
	for _,item in parts do
		local p=part(m,item.name,V(unpack(item.center)),V(unpack(item.size)),"ffffff","MeshPart")
		p.MeshId,p.TextureID=base..item.path,base.."textures/Fleet.png"
		p.InitialSize=p.Size
		p.CanCollide,p.CanTouch,p.Massless=false,false,true
		if p.Name=="Cover" or p.Name:match("^Join_") or p.Name:match("^Tier_") then
			p.Transparency,p.CanQuery=1,false
		end
		-- Pivot модели остаётся в нуле исходного файла даже при смещённом центре меша.
		if not m.PrimaryPart then
			p.PivotOffset=p.CFrame:Inverse()
			m.PrimaryPart=p
		end
	end
end
fs.writeFile(out.."RaftGuns.rbxmx",R.serializeModel({folder},true))
local icons=new("Folder","DefenseIcons")
for _,name in {"q_raft","r_hammer","q_person","q_cannoni","q_chest","q_cagei","q_tenti","q_patrol","q_spiti"} do
	local path="ui/"..name..".png"
	fs.writeFile(out.."content/RaftGunsLocal/"..path,fs.readFile("../../ref/defense_ui_v2/img/"..name..".png"))
	local icon=new("ImageLabel",name,icons)
	icon.BackgroundTransparency,icon.ScaleType,icon.Image=1,R.Enum.ScaleType.Fit,base..path
end
fs.writeFile(out.."DefenseIcons.rbxmx",R.serializeModel({icons},true))

local sea=part(world,"Море",V(0,-2,-50),V(1500,2,1500),"187ca1")
sea.CanCollide,sea.CanQuery=false,false
local raft=new("Model","Raft",world)
local root=part(raft,"Root",V(0,0,0),V(1,1,1),"ffffff")
root.CFrame=R.CFrame.Angles(0,0,math.pi/2)
root:SetAttribute("RestYaw",0)
root.Transparency,root.CanCollide,root.CanQuery=1,false,false
raft.PrimaryPart=root
for x=-2,2 do
	for z=-1,1 do
		local cell=new("Model","Raft_part",raft)
		for n=-2,2 do
			local p=part(cell,"Board",V(x*10+n*2,0,z*10),V(1.96,1,9.96),(x+n+z)%2==0 and "b47248" or "d79659")
			p.Material=R.Enum.Material.Wood
			if n==0 then cell.PrimaryPart=p end
		end
	end
end
for _,x in {-20,20} do
	local nest=folder.Nest_Base:Clone()
	nest.Name="Гнездо"
	for _,p in nest:GetChildren() do p.CFrame=CF(x,.5,-10)*p.CFrame end
	nest.Parent=raft
end
local spawn=part(world,"Spawn",V(0,.5,-3),V(3,.1,3),"ffffff","SpawnLocation")
spawn.Transparency,spawn.CanCollide,spawn.Duration,spawn.Neutral=1,false,0,true
local function target(name,x,z,tint)
	local m=new("Model",name,world)
	m:SetAttribute("BoatType","Range")
	local function piece(n,a,b,c,w,h,d,color)
		return part(m,n,V(x+a,b,z+c),V(w,h,d),color)
	end
	m.PrimaryPart=piece("Hull",0,2,0,17,6,12,"293b53")
	piece("Stripe",0,4.4,0,17.1,.65,12.1,tint)
	piece("Deck",0,5,0,16.9,.45,11.9,"cc945e")
	piece("Bridge",0,6.6,-1,8,3,6,"e9dfbc")
	piece("Windows",0,7,-1,8.1,1,6.1,"185073")
	piece("Roof",0,8.1,-1,8.6,.5,6.6,tint)
	for _,s in {-1,1} do
		piece("Float",s*8.4,1.3,0,1.4,1.4,12,"172236")
		piece("Post",s*6,5.7,4,.5,1.4,.5,"f0bf74")
	end
	return m
end
target("BoatA",0,-54,"d54126")
target("BoatB",29,-58,"ffc43c")
local pirate=new("Model","Pirate_Target",world)
pirate:SetAttribute("Hostile",true)
pirate.PrimaryPart=part(pirate,"HumanoidRootPart",V(27,3,-84),V(2,2,1.5),"a72a28")
part(pirate,"Head",V(27,4.7,-84),V(1.6,1.5,1.5),"ffb576")
part(pirate,"Hat",V(27,5.5,-84),V(2.3,.55,2),"1c2132")
for _,s in {-1,1} do
	part(pirate,"Arm",V(27+s*1.35,3,-84),V(.65,2,.8),"ffb576")
	part(pirate,"Leg",V(27+s*.55,1,-84),V(.85,2,1),"192d47")
end
part(pirate,"Float",V(27,-.45,-84),V(6,1,6),"ad6342")
local hum=new("Humanoid","Humanoid",pirate)
hum.RequiresNeck=false
hum.MaxHealth,hum.Health=100000,100000
local lighting=game:GetService("Lighting")
lighting.TimeOfDay="18:05:00"
lighting.Ambient=R.Color3.fromHex("99afca")
lighting.OutdoorAmbient=R.Color3.fromHex("becde0")
lighting.Brightness=2
for _,name in {"CupAction","RewardClaim","OpenWeaponCrate","RewardReveal","CannonControl","RangeCommand"} do
	new("RemoteEvent",name,rs)
end
new("IntValue","DayCount",rs).Value=2

-- Меняем только ссылки на оформление и звук, игровой код берём из src.
local art={
	["128165533748650"]="star",["104758515646132"]="half",["72482422954169"]="glow",
	["93617165412571"]="coin",["102629356027549"]="gray",["138465181653245"]="green",
	["77490699463857"]="blue",["110600259969843"]="epic",["124526617638001"]="legendary",
}
local function embed(parent,path,name)
	local short=name:match("^[^.]+")
	local kind=name:match("%.server$") and "Script" or name:match("%.client$") and "LocalScript" or "ModuleScript"
	local obj=new(kind,short,parent)
	-- Сценарий тира и его тестовые входы берём из отдельной копии без записи в неё.
	local shared={GunDefs=true,DefenseDefs=true,GunMount=true,GunShots=true,GunEffects=true}
	if path:sub(1,4)=="src/" and not shared[name] then path="../80-gun-range/"..path end
	local src=fs.readFile(path..name..".lua")
	if name=="DefenseDefs" then src=src:gsub("enabled = false,","enabled = false, range = true,") end
	if name=="GunDefs" then
		src=src:gsub("Guns.byId%[id%], Guns.icons", 'd.icon="rbxasset://RaftGunsLocal/icons/"..id..".png"\n\tGuns.byId[id], Guns.icons')
	end
	if name=="RewardRollPool" then src=src:gsub("if d.extra then","if d.extra and not d.receiptOnly then") end
	obj.Source=src:gsub("rbxassetid://(%d+)",function(id)
		return art[id] and base.."ui/"..art[id]..".png" or ""
	end)
	obj:SetAttribute("SourcePath",path..name..".lua")
	return obj
end
for _,name in {"DefenseDefs","GunDefs","GunMount","RewardRollPool","WeaponUpgradeConfig","WeaponCollectionCatalog",
	"PlaceCheck","AssetFind","RaftShake","ItemNamesRu","ResourceNamesRu","RaiderCombat","GamepadInput",
	"HudScale","UITheme","ModelIcon"} do embed(rs,"src/ReplicatedStorage/",name) end
new("ModuleScript","CombatSounds",rs).Source="return {play=function() end}"
for _,name in {"CanonSystem.server","RewardSystem.server","WeaponCollection.server","CannonMountControl",
	"RaftPermission","GunShots","GunShow"} do embed(server,"src/ServerScriptService/",name) end
for _,name in {"CannonMountView","GunEffects","CanonPlacer.client","RewardRoll.client","RewardReveal.client",
	"WeaponPickup.client","WeaponCollectionMenu.client"} do embed(client,"src/StarterPlayerScripts/",name) end
local path="tools/gun_range/"
embed(server,path,"RangeTest")
embed(server,path,"Range.server")
embed(client,path,"Range.client")
fs.writeFile(out.."GunRange.rbxlx",R.serializePlace(game,true))
print("OK",out.."GunRange.rbxlx")
