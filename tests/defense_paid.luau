local fs,luau,process=require("@lune/fs"),require("@lune/luau"),require("@lune/process")
local D=require("../src/ReplicatedStorage/DefenseDefs")
D.enabled=true
local G=luau.load(fs.readFile("src/ReplicatedStorage/GunDefs.lua"),{environment={require=function() return D end}})()
local E=require("../src/ServerScriptService/DefenseEconomy")
local R=require("../src/ServerScriptService/DefenseReceipts")
local Logic=require("../src/ServerScriptService/AllyBoatLogic")
local p={UserId=77,SetAttribute=function(self,k,v) self[k]=v end}
local db={UpdateAsync=function(self,k,fn) self[k]=fn(self[k]) return self[k] end}
local s=E.read(nil,{}, {})
for i,id in D.paid do
	assert(G.byId[id].productId==0 and not E.give(s,id) and not E.claim(s,id,{[id]="fake"}))
	assert(not D.pedestal(id) and not D.recipe("gun",id))
	assert((not not D.fits(id,"Launch","GunMount"))==(id~="Battleship"))
	local receipt={PlayerId=77,ProductId=0,PurchaseId="test"..i}
	assert(not R.handler(db,id,0)(p,receipt))
	D.products[id]=100+i
	local pay=R.handler(db,id,100+i)
	assert(not pay(p,receipt))
	receipt.ProductId=100+i
	receipt.PlayerId=76
	assert(not pay(p,receipt))
	receipt.PlayerId=77
	assert(pay(p,receipt) and pay(p,receipt) and db.u77[id]==receipt.PurchaseId)
	assert(E.claim(s,id,db.u77) and not E.claim(s,id,db.u77))
end
assert(s.serial==4 and not next(E.read(s,{},{}).items))
s.items.g5=table.clone(s.items.g1)
local restored=E.read(s,{},{},db.u77)
local n=0
for _ in restored.items do n+=1 end
assert(n==4)
s.items.g1.place,s.items.g1.ammo="Launch/GunMount",8
s.items.g3.place,s.items.g3.ammo="raft/g3",0
s.stock.Pulemet_lvl_2=1
E.distribute(s,function(g) return g.place~=nil end)
assert(s.items.g1.ammo==8 and s.items.g3.ammo==8 and s.stock.Pulemet_lvl_2==0)
-- Одинаковое время видимости цели и два ящика перед боем. Считаем только выпущенные выстрелы.
local function output(id,intercepts,draft,progression)
	local d=table.clone(G.byId[id])
	if draft then d.damage=draft end
	local total,stock=0,0
	local supply=D.ammoKey(id)
	for day=1,30 do
		local current=id
		if progression and id=="Pulemet_lvl_2" and day<18 then current="Pulemet_lvl_1" end
		if progression and id=="Big_Magma_Cannon" and day<22 then current=day<10 and "Cannon" or "MagmaCannon" end
		if progression then d=G.byId[current] supply=D.ammoKey(current) end
		local item={id=current,ammo=0}
		local stash={stock={[supply]=2}}
		E.load(stash,item)
		local state,t={},0
		local length=30+(day*7)%13
		while t<length and E.fire(item) do
			assert(G.begin(state,d,t,0,0))
			for j=1,d.count do
				local when=t+d.charge+(j-1)*d.interval
				if when>=length then break end
				assert(G.nextRound(state,d,when+.00001)==j)
				if intercepts then total+=j<=(d.intercept or d.count) and 1 or 0
				else total+=(progression and G.power(d,day) or d.damage)+(d.burn or 0)*(d.ticks or 0) end
			end
			t=state.ready
		end
		stock+=length
	end
	return total/stock
end
for _,pair in {{"Bofors","Pulemet_lvl_2",26},{"Rockets","Big_Magma_Cannon",32},
	{"Phalanx","Pulemet_lvl_2",14},{"Battleship","Big_Magma_Cannon",190},{"Phalanx","Deffender"}} do
	local id,free,draft=unpack(pair)
	local base=output(free,not draft)
	local damage=output(id,not draft)
	local gain=damage/base-1
	print(id,free,("%.3f → %.3f, черновик %.3f, +%.2f%%"):format(base,damage,output(id,not draft,draft),gain*100))
	assert(gain>=.20 and gain<=.25,id)
	local ratio=output(id,not draft,nil,true)/output(free,not draft,nil,true)-1
	print(("по дням +%.2f%%"):format(100*ratio))
	assert(ratio>=.20 and ratio<=.25,id)
end
local watch={}
for day=1,30 do
	local total=0
	for i=1,100 do
		local x=Logic.damage(watch,day,day*100,1,.15,G.byId.Battleship.damage)
		total+=x
		watch.spent+=x
	end
	assert(total==day*25)
end
-- Штатная плановая кампания. Платных предметов в её инвентаре нет.
local result=process.exec("node",{"-e",[=[
const fs=require("fs"),path="gamedesign/plan30/",source=fs.readFileSync(path+"sim.js","utf8");
const run=new Function("D",source.slice(source.indexOf("const rng="),source.indexOf("const out={}"))+";return run")(JSON.parse(fs.readFileSync(path+"data.json")));
for(const players of [1,2,4])for(const profile of ["Новичок","Обычный"]){
 let last=0,clean=0;
 for(let i=1;i<=300;i++){
 const r=run(profile,i*7919,{players}), f=r.log[29].f;
 if(f.win && f.killed.length+f.km===f.total)last++;
 if(!r.lost && f.win && f.killed.length+f.km===f.total)clean++;
 }
 console.log(players,profile,last,clean);
}
]=]})
assert(result.ok,result.stderr)
local profiles=0
for players,mode,last,clean in result.stdout:gmatch("(%d) (%S+) (%d+) (%d+)") do
	profiles+=1
	assert(tonumber(last)>0 and (mode~="Обычный" or tonumber(clean)>0))
end
assert(profiles==6)
print(result.stdout)
print("OK: чеки, повторы, старые данные, снабжение и лимиты флота")
