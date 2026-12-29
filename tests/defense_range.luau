-- Place читаем с диска, тестовые выдачи изолированы от основной игры.
local fs,r,luau=require("@lune/fs"),require("@lune/roblox"),require("@lune/luau")
local dir="out/gun_range/"
local place=r.deserializePlace(fs.readFile(dir.."GunRange.rbxlx"))
local rs=place:GetService("ReplicatedStorage")
local server=place:GetService("ServerScriptService")
local client=place:GetService("StarterPlayer").StarterPlayerScripts
local modules={}
local folder=setmetatable({WaitForChild=function(_,key) return key end},{__index=function(_,k) return k end})
local env={game={GetService=function() return folder end},script={Parent=folder},require=function(k) return assert(modules[k],k) end}
for _,svc in {rs,server,client} do
	for _,m in svc:GetChildren() do
		if m:IsA("LuaSourceContainer") then assert(luau.compile(m.Source)) end
	end
end
for _,k in {"DefenseDefs","GunDefs","WeaponUpgradeConfig","RewardRollPool"} do
	modules[k]=luau.load(rs[k].Source,{environment=env,debugName=k})()
end
local guns=modules.GunDefs
assert(guns.defense.range and not guns.defense.enabled and #guns.order==15)
assert(client.Range.Source:find("Guns.defense.paid",1,true))
assert(server.Range.Source:find("Run:IsStudio()",1,true))
assert(server.CannonMountControl.Source:find("function Control.enter",1,true))
local function asset(uri)
	local path=uri:gsub("^rbxasset://RaftGunsLocal/","")
	assert(fs.isFile(dir.."content/RaftGunsLocal/"..path),path)
end
local count=0
for _,m in rs.RaftGuns:GetChildren() do
	for _,p in m:GetChildren() do
		if p:IsA("MeshPart") then asset(p.MeshContent.Uri) asset(p.TextureContent.Uri) count+=1 end
	end
end
assert(count==108)
for _,id in guns.defense.paid do
	local d=guns.byId[id]
	local m=rs.RaftGuns[id]
	assert(m.Main and m.carriage and rs.RaftGuns[d.shell] and d.productId==0 and d.receiptOnly)
	asset(d.icon)
	assert(not modules.RewardRollPool.byName(id))
end
assert(rs.RaftGuns.Phalanx.Barrels and rs.GunMount.Source:find("AnimateBarrels",1,true))
print("OK: плейс, 108 мешей, атлас, 11 основных и 4 испытательных орудия, рулетка")
