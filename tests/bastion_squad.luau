-- Захваты Пиратской базы вне Studio: lune run tests/bastion_squad [захватов на бота] [old] [trace бот]
-- Проверяет РЕШЕНИЯ отряда (роли, разброс, охрана, огонь). Физику и анимации проверяет только Studio.
local fs,luau=require("@lune/fs"),require("@lune/luau")
local args=require("@lune/process").args
local World=require("./bastion_world")
local Squad=luau.load(fs.readFile("src/ServerScriptService/BastionSquad.lua"),{debugName="BastionSquad"})()
local RUNS=tonumber(args[1]) or 12
local OLD=table.find(args,"old")~=nil
local TRACE=table.find(args,"trace") and args[table.find(args,"trace")+1]
local GOD=table.find(args,"god")~=nil -- игрок не гибнет: захват всегда идёт до конца
local DT=.12
local rng=Random and Random.new(7)
local seed=0
local function random(a,b) if not a then return math.random() elseif b then return math.random(a,b) end return math.random(a) end
local env={ground=World.ground,obstacle=World.obstacle,los=World.los,random=random}
local proto=Squad.new(env) local t0=os.clock() assert(proto:build(),"сетка не построилась")
print(("сетка: достижимо %d клеток, %.0f мс"):format(#proto.cells,(os.clock()-t0)*1000))
for name,plan in Squad.DUTIES do for k,s in plan.stops do
 local c=proto:nearestWalk(s[1],s[2],true) assert(c,name..k) local x,z=Squad.pos(c)
 local d=math.sqrt((x-s[1])^2+(z-s[2])^2) if d>4.5 then print("пост сдвинут",name,k,math.round(d)) end end end
local POST={{"Captain",.3,true},{"Gate",.9},{"Lookout",.6},{"West",.7},{"East",1.1},{"Beach",0}}
local OLDPOS={Captain={0,7},Gate={-11,14},Lookout={12,17},West={-27,1},East={29,-2},Beach={0,26}}
local function dist(a,b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end

-- поведение игрока: start, цели по времени
local BOTS={
 frontal={0,46,mode="hunt"}, sniper={4,64,mode="stay",y=3.5}, kiter={-6,42,mode="kite"},
 westflank={-45,63,mode="hunt",via={{-54,30},{-54,0}}}, eastflank={45,48,mode="hunt",via={{54,20},{50,-3}}},
 camper={-3,38,mode="stay",via={{-15,15}}}, coward={6,46,mode="coward"},
 high={-39,38,mode="stay",via={{-33,-24}}}, rear={57,6,mode="hunt",via={{42,-9},{15,-24}}}, ghost={-20,42,mode="ghost"},
}
local LAP={{-30,30},{-33,0},{-24,-18},{0,-24},{24,-20},{33,0},{36,30},{6,34}}
local function run(kind,n)
 math.randomseed(1000*n+#kind*77+string.byte(kind))
 local bot=BOTS[kind]
 local sq=Squad.new(env)
 for _,k in {"y","top","walk","reach","cells","ready"} do sq[k]=proto[k] end
 local all={}
 for i,p in POST do
  local st=Squad.DUTIES[p[1]].stops[math.random(#Squad.DUTIES[p[1]].stops)]
  if OLD then st=OLDPOS[p[1]] end
  local x,z=Squad.pos(sq:nearestWalk(st[1],st[2],true))
  all[i]={id=i,post=p[1],react=p[2],boss=p[3],x=x,z=z,y=World.ground(x,z)+3,lx=0,lz=1,hp=100,track=0,home={x=x,z=z}}
 end
 local P={id=1,x=bot[1],z=bot[2],vx=0,vz=0,hp=100,y=0} P.y=math.max(World.ground(P.x,P.z),bot.y and bot.y-3 or -1.5)+3
 local m={fight=0,clump=0,conga=0,guard=0,arc=0,arcN=0,stuck=0,shots=0,maxSim=0,firstHit=nil,minCalm=math.huge,roles={},search=0,behind=0,moved=0,idle=0,dmg=0}
 local ammo,nextShot,via,lap=6,0,1,1
 local pp,pat,pgoal=nil,1,nil
 local shared,engaged=nil,nil
 local t=0
 while t<240 do
  t+=DT
  local live={} for _,s in all do if s.hp>0 then table.insert(live,s) end end
  if #live==0 then break end
  if P.hp<=0 then break end
  -- игрок
  local tgt,td for _,s in live do local d=dist(s,P) if d<90 and (not td or d<td) and World.los(P.x,P.y+1.5,P.z,s.x,s.y,s.z) then tgt,td=s,d end end
  local nearest,nd for _,s in live do local d=dist(s,P) if not nd or d<nd then nearest,nd=s,d end end
  local gx,gz
  if bot.via and bot.via[via] then gx,gz=bot.via[via][1],bot.via[via][2] if dist(P,{x=gx,z=gz})<5 then via+=1 end
  elseif bot.mode=="hunt" then if not tgt or td>30 then gx,gz=nearest.x,nearest.z end
  elseif bot.mode=="kite" then gx,gz=LAP[lap][1],LAP[lap][2] if dist(P,{x=gx,z=gz})<6 then lap=lap%#LAP+1 end
  elseif bot.mode=="coward" then if P.hp<55 or P.flee then P.flee=P.hp<95 gx,gz=6,48 elseif not tgt or td>34 then gx,gz=nearest.x,nearest.z end
  elseif bot.mode=="ghost" then engaged=engaged or (tgt and t) if engaged and t-engaged>5 then gx,gz=-60,9 P.quiet=t-engaged<40 elseif not tgt then gx,gz=nearest.x,nearest.z end end
  local ox,oz=P.x,P.z
  if gx then
   local goal=sq:nearestWalk(gx,gz,true)
   if goal~=pgoal or not pp then pgoal=goal pp=sq:path(sq:nearestWalk(P.x,P.z,true) or goal,goal,nil) pat=1 end
   if pp then
    while pat<#pp do local x,z=Squad.pos(pp[pat]) if dist(P,{x=x,z=z})<1.8 then pat+=1 else break end end
    local x,z=Squad.pos(pp[pat]) local d=dist(P,{x=x,z=z}) local st=math.min(d,16*DT)
    if d>.1 then P.x+=(x-P.x)/d*st P.z+=(z-P.z)/d*st end
   end
   P.y=math.max(World.ground(P.x,P.z),-1.5)+3
  end
  P.vx,P.vz=(P.x-ox)/DT,(P.z-oz)/DT
  if tgt and t>=nextShot and not P.quiet then
   ammo-=1 nextShot=t+.5 if ammo<=0 then ammo=6 nextShot=t+2 end
   local moving=math.abs(P.vx)+math.abs(P.vz)>4
   if math.random()<math.clamp(.8-td/110-(moving and .2 or 0),.12,.8) then
    tgt.hp-=20 tgt.hurtFrom=P tgt.detected=true
   end
   if not OLD then sq:suspicion(P.x,P.z,55) end
  end
  P.hp=math.min(100,P.hp+.5*DT)
  -- шкала обнаружения (как в IslandClearSystem)
  for _,s in live do if not s.detected then
   local d=dist(s,P) local gain=-.05
   if d<70 and ((P.x-s.x)*s.lx+(P.z-s.z)*s.lz)/math.max(d,.1)>.35 and World.los(s.x,s.y,s.z,P.x,P.y,P.z) then gain=DT/2.5*(1-d/70*.6) end
   s.track=math.clamp(s.track+gain,0,1) if s.track>=1 then s.detected=true end
  end end
  local sim=0
  local function hit(s,p) m.shots+=1 sim+=1 if World.los(s.x,s.y+1.5,s.z,p.x,p.y,p.z) then local h=0 local sp=math.sqrt(p.vx^2+p.vz^2)
   if OLD then h=8 else for _=1,4 do if math.random()<Squad.hitChance(dist(s,p),sp) then h+=2 end end end
   m.dmg+=h if not GOD then p.hp-=h end m.firstHit=m.firstHit or t end end
  if OLD then
   -- прежний ИИ: общая последняя точка, стрельба каждого по своей перезарядке
   for _,s in live do s.order={} if s.detected then
    local d=dist(s,P) local see=d<126 and World.los(s.x,s.y+1.5,s.z,P.x,P.y,P.z)
    if see then if not shared then for _,o in live do o.detected=true end end shared={x=P.x,z=P.z} if d<=60 then if t>=(s.nextShot or 0) then s.nextShot=t+1.3 hit(s,P) end else s.order.x,s.order.z,s.order.speed=P.x,P.z,16 end
    elseif shared then s.order.x,s.order.z,s.order.speed=shared.x,shared.z,16 end end end
   sq.phase="fight"
  else
   sq:step(t,live,{P})
   for _,s in live do
    if s.order.fire then hit(s,P) end
    if s.order.jump and table.find(args,"stuck") then print(("застрял %s n%d t%.0f %s %s (%.1f,%.1f)→(%.1f,%.1f)"):format(kind,n,t,s.post,s.role or "-",s.x,s.z,s.order.x,s.order.z)) end
    if s.order.standDown then s.detected=false s.track=.4 end
    if TRACE==kind and s.order.say and n==1 then print(("%5.1f %-8s %-9s %s"):format(t,s.post,s.role or "-",s.order.say)) end
   end
  end
  m.maxSim=math.max(m.maxSim,sim)
  for _,s in live do
   local o=s.order local mx,mz=0,0
   if o.x then local d=dist(s,o) local st=math.min(d,o.speed*DT) if d>.05 then
     local nx,nz=s.x+(o.x-s.x)/d*st,s.z+(o.z-s.z)/d*st
     local c=Squad.cellAt(nx,nz) if World.ground(nx,nz)>.8 and (OLD or sq.walk[c]) then mx,mz=nx-s.x,nz-s.z s.x,s.z=nx,nz s.y=World.ground(nx,nz)+3 else m.stuck+=1 end end end
   s.mx,s.mz=mx,mz
   local fx,fz=o.fx and o.fx-s.x or mx,o.fz and o.fz-s.z or mz local L=math.sqrt(fx*fx+fz*fz) if L>.05 then s.lx,s.lz=fx/L,fz/L end
   if P.hp<=0 then break end
  end
  -- замеры
  if sq.phase=="calm" then for a=1,#live do for b=a+1,#live do m.minCalm=math.min(m.minCalm,dist(live[a],live[b])) end end end
  if sq.phase=="search" then m.search+=DT end
  local aware={} for _,s in live do if (OLD and s.detected) or s.aware then table.insert(aware,s) end end
  if #aware>=3 and (OLD or sq.phase=="fight") then
   m.fight+=DT
   local cl,cg=0,false
   for _,a in aware do local k=0 for _,b in aware do if dist(a,b)<8 then k+=1 end
     if a~=b and dist(a,b)<11 and a.mx*b.mx+a.mz*b.mz>.9*math.sqrt((a.mx^2+a.mz^2)*(b.mx^2+b.mz^2)) and a.mx^2+a.mz^2>.5 and b.mx^2+b.mz^2>.5 then cg=true end end cl=math.max(cl,k) end
   if cl>=3 then m.clump+=DT end if cg then m.conga+=DT end
   local home=false for _,s in live do if math.sqrt(s.x^2+(s.z+4)^2)<27 then home=true end end if home then m.guard+=DT end
   local ang={} for _,s in aware do table.insert(ang,math.atan2(s.z-P.z,s.x-P.x)) end table.sort(ang)
   local gap=ang[1]+2*math.pi-ang[#ang] for i=2,#ang do gap=math.max(gap,ang[i]-ang[i-1]) end m.arc+=math.deg(2*math.pi-gap) m.arcN+=1
   for _,s in live do if s.role then m.roles[s.role]=(m.roles[s.role] or 0)+DT end end
   if TRACE==kind and n==1 and math.floor(t/3)~=math.floor((t-DT)/3) then local q={} for _,s in live do table.insert(q,("%s:%s(%.0f,%.0f)%s"):format(s.post,s.role or "?",s.x,s.z,s.path and ">" or s.stance or "")) end print(("%5.1f P(%.0f,%.0f) hp%.0f "):format(t,P.x,P.z,P.hp)..table.concat(q," ")) end
  end
 end
 local left=0 for _,s in all do if s.hp>0 then left+=1 end m.stucks=(m.stucks or 0)+(s.stucks or 0) m.swaps=(m.swaps or 0)+(s.swaps or 0) end
 m.time,m.win,m.left,m.dead=t,left==0,left,P.hp<=0
 return m
end
local tot={runs=0,win=0,fight=0,clump=0,conga=0,guard=0,arc=0,arcN=0,stucks=0}
print(("%-10s %5s %5s %6s %6s %6s %6s %6s %5s %6s %6s"):format("игрок","побед","гибел","время","куча%","гуськом%","дом%","дуга°","залп","застр","поиск").."  урон/с  смен роли")
local c0=os.clock()
local KINDS={"frontal","sniper","kiter","westflank","eastflank","camper","coward","high","rear","ghost"}
local part=table.find(args,"part") and tonumber(args[table.find(args,"part")+1]) -- 1/2: половина ботов, чтобы гнать параллельно
for index,kind in KINDS do
 if part and index%2~=part%2 then continue end
 if TRACE and TRACE~=kind then continue end
 local a={win=0,dead=0,time=0,fight=0,clump=0,conga=0,guard=0,arc=0,arcN=0,maxSim=0,stucks=0,search=0,dmg=0,swaps=0}
 for n=1,RUNS do local m=run(kind,n) for k in a do local v=m[k] if v==true then v=1 elseif not v then v=0 end a[k]=k=="maxSim" and math.max(a[k],v) or a[k]+v end end
 local f=math.max(a.fight,.01)
 print(("%-10s %4.0f%% %4.0f%% %6.0f %6.1f %8.1f %6.0f %6.0f %5d %6.1f %6.1f"):format(kind,a.win/RUNS*100,a.dead/RUNS*100,a.time/RUNS,a.clump/f*100,a.conga/f*100,a.guard/f*100,a.arc/math.max(a.arcN,1),a.maxSim,a.stucks/RUNS,a.search/RUNS)..("  %.1f  %.1f"):format(a.dmg/math.max(a.time,1),a.swaps/RUNS))
 for k in tot do tot[k]+=(k=="runs" and RUNS or a[k] or 0) end
end
print(("ИТОГО %d захватов: куча %.1f%%, гуськом %.1f%%, дом под охраной %.0f%%, дуга %.0f°, застреваний/захват %.1f, %.0f с счёта"):format(tot.runs,tot.clump/tot.fight*100,tot.conga/tot.fight*100,tot.guard/tot.fight*100,tot.arc/math.max(1,tot.arcN),tot.stucks/tot.runs,os.clock()-c0))
