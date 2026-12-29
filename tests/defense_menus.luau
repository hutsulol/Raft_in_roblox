-- Регрессия выбранных вариантов. Город остаётся в мире, в меню цен нет покупки.
local D=require("../src/ReplicatedStorage/DefenseDefs")
D.enabled=true
local G=require("../src/ReplicatedStorage/GunDefs")
local E=require("../src/ServerScriptService/DefenseEconomy")
local U=require("../src/ReplicatedStorage/DefenseLayout")
local s=E.read(nil,{},{})
local uid=E.give(s,"Cannon")
local post="raft/"..uid
s.items[uid].place=post
local state={data=s,boats={},roster={},coords={[uid]={x=0,z=-100}},out={},day=23,inv={},owner=true,
	bounds={x1=-100,x2=100,z1=-100,z2=100}}
for i,id in E.crew.defs.order do
	s.soldiers["soldier:"..i]={id=id,hp=i==15 and 0 or 100}
end
E.crew.roster(s,state.roster)
local function build(page)
	local root=U.build(state,{sel=uid,tab=1,kind="gun",view=page,arg=post})
	local texts,commands={},{}
	local function visit(n)
		if n.text then texts[n.text]=true end
		if n.action then
			assert(n.w>=44 and n.h>=44)
			local key=n.action[1]
			commands[key]=commands[key] or {}
			table.insert(commands[key],n)
		end
		for _,c in n.children do visit(c) end
	end
	visit(root)
	return commands,texts
end
local home=build()
assert(home.paid and #home.crewPick==2 and home.crewPick[1].action[2]==post)
local pick,info=build("crew")
assert(info["Бульдог"] and #pick.crew==15)
local top=pick.crew[1]
assert(top.action[3]=="soldier:16" and top.w>=220)
for _,n in pick.crew do assert(n.action[2]==post and n.action[3]~="soldier:15") end
assert(pick.crew[2].x>top.x and pick.crew[2].y==top.y)
local menu,text=build("paid")
for _,id in D.paid do
	local d=G.byId[id]
	assert(text[d.title.." · "..d.robux.." R$"] and d.productId==0)
end
assert(text["Пока не продаётся"] and menu.close and menu.back)
for key in menu do assert(key~="buy" and key~="purchase" and key~="order" and key~="level") end
E.assign(s,post,"soldier:16")
assert(#build().crewPick==1)
for _,size in {{732,367},{750,382},{1920,1080}} do
	local scale=U.scale(unpack(size))
	assert(home.paid[1].h*scale>=44 and home.close[1].w*scale>=44)
end
print("OK: прямой выбор поста, сетка, ранение, четыре цены, выход без покупки")
