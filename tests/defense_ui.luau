-- Прогон настоящей раскладки и обработчиков без рендера Studio.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local UI=require("../src/ReplicatedStorage/DefenseLayout")
local G=require("../src/ReplicatedStorage/GunDefs")
local B=require("../src/ReplicatedStorage/AllyBoatDefs")
local D=G.defense
D.enabled=true
local E=require("../src/ServerScriptService/DefenseEconomy")
local boats={Patrol={hp=330,stars=3,guns={GunMount="Cannon",GunMount2="Mortar"}}}
local s=E.read(nil,boats,{})
s.level=2
local data={data=s,revision=1,owner=true,built=true,day=15,boats=boats,roster={a={name="Ира",level=1}},coords={},inv={},grid={}}
for i=1,9 do
	local uid=E.give(s,"Cannon")
	s.items[uid].place="raft/"..uid
	data.coords[uid]={x=0,z=-10}
	data.grid[tostring(i)]={x=i*10,z=0,edge=true}
end
data.bounds={x1=-10,x2=10,z1=-10,z2=10}
local click,buttons,preview={}, {},0
local function signal()
	return {Connect=function(self,f) self.fire=f end}
end
local function new(kind,parent)
	local o={ClassName=kind,AbsoluteSize=r.Vector2.new(844,390),Activated=signal(),Destroy=function() end,
		GetPropertyChangedSignal=signal,FindFirstChildWhichIsA=function() end}
	if parent then parent[kind]=o end
	if kind=="TextButton" then table.insert(buttons,o) end
	return setmetatable(o,{__newindex=function(self,k,v)
		rawset(self,k,v)
		if k=="Parent" and kind=="UIStroke" then v.UIStroke=self end
	end})
end
local orders={AttributeChanged=signal(),GetAttribute=function(_,k) return k=="PatrolOut" end,
	FireServer=function(_,cmd) table.insert(click,cmd) end}
local remote={InvokeServer=function(_,cmd) table.insert(click,cmd) return data end}
local deps={DefenseLayout=UI,AllyBoatDefs=B,GunDefs=G,DefenseDefs=D,ResourceNamesRu=require("../src/ReplicatedStorage/ResourceNamesRu"),
	DefensePreview=function() preview+=1 end}
local rs={FindFirstChild=function() end,WaitForChild=function(_,name) return ({Defense=remote,AllyBoats=orders,OpenDefense={OnClientEvent=signal()}})[name] or name end}
local env={game={GetService=function(_,n) return n=="Players" and {LocalPlayer=rs} or rs end},script={Parent={DefensePreview="DefensePreview"}},
	require=function(k) return assert(deps[k]) end,Instance={new=new},Enum=r.Enum,UDim=r.UDim,UDim2=r.UDim2,Color3=r.Color3,Vector2=r.Vector2,ColorSequence=r.ColorSequence}
local src=fs.readFile("src/StarterPlayerScripts/Defense.client.lua")
local show,press=luau.load(src:sub(1,assert(src:find("while gui.Parent do",1,true))-1)..[[
return function(t,k,key,page,arg)
	session,view,state={},{tab=t,kind=k,id=key,view=page,arg=arg,sel="Patrol"},nil
	refresh("state")
	return scale.Scale
end,click]],{environment=env})()
local function check(...)
	table.clear(buttons)
	local scale=show(...)
	assert(732*scale<=844 and 363*scale<=390)
	for _,b in buttons do assert(b.Size.X.Offset*scale>=44 and b.Size.Y.Offset*scale>=44,b.Text) end
end
check(1,"gun","Cannon","orders")
buttons[#buttons].Activated.fire()
assert(click[#click]=="command")
check(1,"gun","Cannon","guns","Patrol/GunMount")
buttons[#buttons-1].Activated.fire()
assert(click[#click]=="move")
check(1,"gun","Cannon")
press({"side",1})
check(1,"gun","Cannon","crew","raft/g3")
check(2,"boat","Launch","upgradeInfo")
check(2,"ammo","Cannon")
check(2,"gun","Cannon")
assert(preview>30)
print("OK: 844×390, две вкладки, приказы, выбор, список стороны, зоны нажатия ≥44")
