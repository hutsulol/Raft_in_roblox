-- Весь RaftSaveSystem. Меняем только сборку мешей, положение и имена проверяем после второго входа.
local R=require("@lune/roblox")
local F=require("./raft_mock")
local Guns=require("../src/ReplicatedStorage/GunDefs")
local Upgrade=require("../src/ReplicatedStorage/WeaponUpgradeConfig")
local db,e=F.seeded()
local owner=e:join(1)
e.task.step(6)
local function make(d,level)
	local m=F.node("Model",d.model)
	m.attrs={GunId=d.model,GunLevel=level}
	-- Первая по обходу деталь поворачивается, сохранять её нельзя.
	F.node("Part","Main",m).CFrame=R.CFrame.new(80,100,120)
	m.PrimaryPart=F.node("Part","GunRoot",m)
	for _,part in m:GetDescendants() do function part:GetFullName() return m.Name.."."..self.Name end end
	return m
end
local expected={}
for i,id in Guns.order do
	local m=make(Guns.byId[id],3)
	if id=="Deffender" then m.Name="Deffender_placed18" end
	local cf=R.CFrame.new(i*10,3,-10)*R.CFrame.Angles(0,i*math.pi/2,0)
	expected[m.Name]=cf
	m.PrimaryPart.CFrame=cf
	m.Parent=e.raft
end
F.node("Tool","Mortar",owner.bp)
local demo=make(Guns.byId.StormBeacon,4)
demo.attrs.NoSave=true
demo.Parent=e.raft
e:manual(owner)
local data=db.values[F.key]
assert(owner.reply and #data.raft.placed==12 and data.tools[1]=="Mortar",table.concat(e.warnings))
for _,record in data.raft.placed do
	if expected[record.name] then
		assert(record.rp=="GunRoot" and record.ri==-1 and record.attrs.GunLevel==3)
	end
end
local other=F.server(db,nil,nil,nil,{
	GunDefs=Guns, WeaponUpgradeConfig=Upgrade,
	GunMount={make=make, attach=function(m,raft,world)
		m.PrimaryPart.CFrame=world
		m.Parent=raft
	end},
})
local player=other:join(1)
other.task.step(8)
assert(player.attrs.RaftSaveApplied,table.concat(other.warnings))
assert(player.bp:FindFirstChild("Mortar"):IsA("Tool"))
for name,cf in expected do
	local m=assert(other.raft:FindFirstChild(name),name)
	assert(m.attrs.GunLevel==3 and (m.PrimaryPart.Position-cf.Position).Magnitude<.001)
	assert((m.PrimaryPart.CFrame.LookVector-cf.LookVector).Magnitude<.001)
end
print("OK RaftSaveSystem, 11 гнёзд, повороты, уровень, ПВО, инструмент и исключение GunShow")
