-- Используем исходный обработчик клиента. Ввод — индексы видимых прямоугольников, без имён команд.
local fs,luau,process,json=require("@lune/fs"),require("@lune/luau"),require("@lune/process"),require("@lune/serde")
local D=require("../../src/ReplicatedStorage/DefenseDefs")
D.enabled=true
local G=require("../../src/ReplicatedStorage/GunDefs")
local B=require("../../src/ReplicatedStorage/AllyBoatDefs")
local E=require("../../src/ServerScriptService/DefenseEconomy")
local S=E.crew.defs
local deps={GunDefs=G,AllyBoatDefs=B,StarCrewDefs=S,ResourceNamesRu=require("../../src/ReplicatedStorage/ResourceNamesRu")}
local which,folder=process.args[1],process.args[2]
local layout=fs.readFile(which=="F" and "src/ReplicatedStorage/DefenseLayout.lua" or "tools/ab/"..which..".luau")
local client=fs.readFile(which=="F" and "src/StarterPlayerScripts/Defense.client.lua" or "tools/ab/"..which..".client.luau")
local UI=luau.load(layout,{environment={script={Parent=deps},require=function(m) return m end}})()
local click=client:sub(assert(client:find("local pages=",1,true)),assert(client:find("-- Сервер открывает",1,true))-1)
local run=luau.load([[
return function(state,view,send,press)
 local click
 local function render() end
 local function close() send("close") end
 local function refresh(...) send(...) end
 local fleet={FireServer=function(_,cmd,id) send(cmd,id) end}
]]..click.." click(press) end")()
local function fixture()
	local boats={Patrol={hp=330,stars=3,guns={GunMount="Cannon",GunMount2="Pulemet_lvl_1"}}}
	local s=E.read(nil,boats,{})
	local state={boats=boats,data=s,out={Patrol=true},day=23,owner=true,coords={},roster={},inv={},
		bounds={x1=-100,x2=100,z1=-100,z2=100}}
	for _,id in D.order do
		for k in D.guns[id].cost do state.inv[k]=80 end
		for k in D.guns[id].ammo do state.inv[k]=80 end
	end
	s.level=3
	E.unlock(s,23)
	for _,g in s.items do g.ammo=g.id=="Cannon" and 15 or 1 end
	for i,id in {"Cannon","IceCannon","Mortar","Ballista","MagmaCannon","Deffender","Pulemet_lvl_2"} do
		local uid=E.give(s,id)
		local g=s.items[uid]
		g.ammo,g.place,g.broken=D.guns[id].rounds,"raft/"..uid,i==2
		state.coords[uid]={x=i*4,z=i<=5 and -100 or 100}
		if i>1 then
			s.crew[g.place]="mate"..i
			state.roster["mate"..i]={level=1,name="Матрос "..i}
		end
	end
	for i,id in {"s5_1","s5_2","s4_2","s2_1","s1_1","s1_4"} do
		s.soldiers["soldier:"..i]={id=id,hp=i==2 and 0 or S.byId[id].health}
	end
	s.nextSoldier=6
	E.crew.roster(s,state.roster)
	s.crew["raft/g5"]="soldier:2"
	s.crew["raft/g6"]="soldier:1"
	s.crew["Patrol/driver"],s.crew["Patrol/gunner"]="soldier:5","soldier:6"
	state.roster.worker={level=2,name="Лео"}
	s.crew.master="worker"
	E.give(s,"MagmaCannon")
	return state
end

-- Последний шаг найма: настоящий ProximityPrompt из StarCrewWorld на подставном городском маркере.
local function city()
	local mock=fs.readFile("tests/star_world.luau")
	mock=mock:sub(1,assert(mock:find("tick()\nassert(#prompts",1,true))-1)
	local env={require=function(k)
		if k:find("StarCrewDefs") then return S elseif k:find("StarCrew") then return E.crew end
		return require(k)
	end}
	return luau.load(mock..[[day=9 tick()
		return prompts[1],function() prompts[1].Triggered.fire(p) return paid end]],{environment=env})()
end
local function play(line)
	local seq=string.split(line,":")
	local task=tonumber(seq[1])
	local state=fixture()
	local s=state.data
	local u={tab=task==3 and 2 or 1,kind="gun",id="Cannon",sel="Patrol"}
	local path,offset,closed={},0,false
	local root,zones,scroll,found,price,atCity,hire
	local function show()
		zones,scroll={},nil
		if closed then root=nil return end
		root=UI.build(state,u)
		local function walk(n,x,y,top,bottom)
			x,y=x+n.x,y+n.y
			if n.action and y+n.h>top and y<bottom then
				local t,b=math.max(y,top),math.min(y+n.h,bottom)
				table.insert(zones,{x,t,n.w,b-t,n.action})
			end
			if n.scroll then
				top,bottom=y,y+n.h
				scroll=n
				offset=math.min(offset,math.max(0,n.canvas-n.h))
				n.offset=offset
				y-=offset
			end
			if n.text=="без сознания" and u.view=="side" and u.arg==1 and y>=top and y+n.h<=bottom then found=true end
			if n.text and n.text:find("Шквал") and n.text:find("899") and y>=top and y+n.h<=bottom then price=true end
			for _,child in n.children do walk(child,x,y,top,bottom) end
		end
		walk(root,0,0,0,363)
	end
	local function send(k,a,b)
		if k=="close" then closed=true
		elseif k=="crew" then
			if b and (not state.roster[b] or state.roster[b].down) then return end
			E.assign(s,a,b)
		elseif k=="auto" then
			local free={}
			for uid in state.roster do
				local busy=false
				for _,v in s.crew do if v==uid then busy=true end end
				if not busy then free[uid]=true end
			end
			E.assign(s,"raft/g3",E.crew.best(free,state.roster,"raft/g3",G.byId.Cannon))
		elseif k=="command" then s.orders[a]=table.find(B.commands,b)
		elseif k=="order" then
			E.order(s,a,b,state.day,state.boats,function(cost)
				for key,n in cost do if (state.inv[key] or 0)<n then return false end end
				for key,n in cost do state.inv[key]-=n end
				return true
			end)
		end
		u.view=nil
	end
	show()
	for i=2,#seq do
		local tap=seq[i]
		if tap=="d" or tap=="u" then
			if not scroll then break end
			offset=math.clamp(offset+(tap=="d" and 1 or -1)*(scroll.h-40),0,math.max(0,scroll.canvas-scroll.h))
			table.insert(path,{act=tap})
		elseif closed and tap=="city" and task==5 then
			local prompt
			prompt,hire=city()
			atCity=true
			root={x=0,y=0,w=732,h=363,children={{x=190,y=149,w=352,h=65,style="navy",children={
				{x=0,y=0,w=352,h=30,text=prompt.ObjectText,size=16,color="FFFFFF",children={}},
				{x=0,y=30,w=352,h=35,text=prompt.ActionText,size=15,color="FFDF72",children={}}}}}}
			zones={{190,149,352,65,{"prompt"}}}
			table.insert(path,{act=tap})
			continue
		else
			local z=zones[tonumber(tap)]
			if not z then break end
			local a=z[5]
			local action=table.concat((function()
				local parts={}
				for _,v in a do table.insert(parts,tostring(v)) end
				return parts
			end)(),"/")
			local near={}
			for j,r in zones do if r~=z then table.insert(near,{r[1],r[2],r[3],r[4]}) end end
			table.insert(path,{act=action,box={z[1],z[2],z[3],z[4]},near=near})
			if atCity then
				atCity=hire()==S.price("s2_1",9) and "hired" or "declined"
				root,zones=nil,{}
				break
			end
			local last=scroll and scroll.scroll
			run(state,u,send,a)
			if not last or u.view~=last and u.kind~=last then offset=0 end
		end
		show()
	end
	local done={s.crew["raft/g3"]~=nil,found==true,s.queue[1] and s.queue[1].kind=="ammo" and s.queue[1].id=="Pulemet_lvl_1" or false,
		s.orders.Patrol==2,atCity=="hired",s.crew["Patrol/gunner"]=="soldier:3",price and closed or false,closed}
	return {root=root,zones=zones,path=path,done=done[task],closed=closed,more=scroll and offset+scroll.h<scroll.canvas,up=offset>0}
end
local out={}
for i=3,#process.args do
	local line=process.args[i]
	out[line]=play(line)
end
fs.writeFile(folder,json.encode("json",out))
