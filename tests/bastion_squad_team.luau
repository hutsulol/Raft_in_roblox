-- Команда против Пиратской базы: lune run tests/bastion_squad_team [захватов] [god] [weak] [size 1-4] [trace план]
-- weak — сила как против одиночки: сравнение показывает, что даёт усиление.
local fs,luau=require("@lune/fs"),require("@lune/luau")
local args=require("@lune/process").args
local W=require("./bastion_world")
local Squad=luau.load(fs.readFile("src/ServerScriptService/BastionSquad.lua"),{debugName="BastionSquad"})()
local function opt(k) local i=table.find(args,k) return i and (args[i+1] or true) end
local RUNS,GOD,WEAK,SIZE,TRACE=tonumber(args[1]) or 10,table.find(args,"god")~=nil,table.find(args,"weak")~=nil,tonumber(opt("size")),opt("trace")
local DT=.12
local function random(a,b) if not a then return math.random() elseif b then return math.random(a,b) end return math.random(a) end
-- power extra hp reload gap aim — примерка силы без правки модуля
if opt("power") then local i=table.find(args,"power") local v={} for k=1,5 do v[k]=tonumber(args[i+k]) end Squad.POWER[SIZE]={extra=v[1],hp=v[2],reload=v[3],gap=v[4],aim=v[5]} end
local proto=Squad.new({ground=W.ground,obstacle=W.obstacle,los=W.los,random=random}) assert(proto:build())
local POST={{"Captain",.3,true},{"Gate",.9},{"Lookout",.6},{"West",.7},{"East",1.1},{"Beach",0}}
local function dist(a,b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end
-- старт + обходные точки; hunt — идёт на ближнего, stay — держит место, ghost — пострелял и спрятался
local PLANS={
 together={{0,46},{7,48},{-7,48},{12,52}},
 pincer={{0,46},{-45,63,via={{-54,30},{-54,0}}},{45,48,via={{54,20},{50,-3}}},{57,6,via={{42,-9},{15,-24}}}},
 sniper={{4,46},{-6,60,mode="stay"},{10,62,mode="stay"},{-14,48}},
 ghost={{0,46},{-45,40,mode="ghost"},{8,50},{45,48,via={{54,20}}}},
 cover={{-6,42,cover=true},{6,44,cover=true},{30,46,cover=true},{-30,46,cover=true}},
}
local ORDER={"together","pincer","sniper","ghost","cover"}
local function run(kind,size,n)
 math.randomseed(7919*n+size*131+string.byte(kind)*17+string.byte(kind,2))
 local sq=Squad.new(proto.env) for _,k in {"y","top","walk","reach","cells","ready"} do sq[k]=proto[k] end
 if not WEAK then sq:setLevel(size) end
 local power,all=sq.power,{}
 local posts=table.clone(POST) for i=1,power.extra do table.insert(posts,{Squad.RESERVE[i],.7}) end
 for i,p in posts do local plan=Squad.DUTIES[p[1]].stops local st=plan[math.random(#plan)] local x,z=Squad.pos(sq:nearestWalk(st[1],st[2],true))
  all[i]={id=i,post=p[1],react=p[2],boss=p[3],x=x,z=z,y=W.ground(x,z)+3,lx=0,lz=1,hp=100,track=0} end
 local ps={} for i=1,size do local b=PLANS[kind][i] ps[i]={id=i,bot=b,x=b[1],z=b[2],vx=0,vz=0,hp=100,ammo=6,nextShot=0,via=1,y=math.max(W.ground(b[1],b[2]),-1.5)+3} end
 local m={fight=0,clump=0,multi=0,alone=0,free=0,home=0,dmg=0,search=0,swaps=0,time=0,win=0,down=0,salvo=0}
 local t=0
 while t<240 do
  t+=DT
  local live,up={},{} for _,s in all do if s.hp>0 then table.insert(live,s) end end for _,p in ps do if p.hp>0 then table.insert(up,p) end end
  if #live==0 or #up==0 then break end
  for _,P in up do local bot=P.bot
   local tgt,td,near,nd for _,s in live do local d=dist(s,P) if not nd or d<nd then near,nd=s,d end if d<90 and (not td or d<td) and W.los(P.x,P.y+1.5,P.z,s.x,s.y,s.z) then tgt,td=s,d end end
   local gx,gz
   if bot.via and bot.via[P.via] then gx,gz=bot.via[P.via][1],bot.via[P.via][2] if dist(P,{x=gx,z=gz})<5 then P.via+=1 end
   elseif bot.mode=="ghost" then P.eng=P.eng or tgt and t if P.eng and t-P.eng>5 then gx,gz=-60,9 P.quiet=t-P.eng<30 elseif not tgt then gx,gz=near.x,near.z end if not P.quiet and P.eng and t-P.eng>30 and (not tgt or td>30) then gx,gz=near.x,near.z end
   elseif bot.mode=="stay" then if #up==1 and (not tgt or td>50) then gx,gz=near.x,near.z end
   elseif bot.cover and tgt and P.nextShot-t>.6 then -- перезаряжается за укрытием, как живой игрок
    if not P.hide or P.hideT<t then P.hideT=t+3 P.hide=nil local bd for _=1,40 do local c=sq.cells[math.random(#sq.cells)] local x,z=Squad.pos(c) local d=dist(P,{x=x,z=z}) if d<14 and (not bd or d<bd) and not sq:sees(tgt.x,tgt.y+1.5,tgt.z,x,sq.y[c]+3,z) then bd=d P.hide={x,z} end end end
    if P.hide then gx,gz=P.hide[1],P.hide[2] end
   elseif not tgt or td>30 then gx,gz=near.x,near.z end
   local ox,oz=P.x,P.z
   if gx then local goal=sq:nearestWalk(gx,gz,true) if goal~=P.goal or not P.path then P.goal=goal P.path=sq:path(sq:nearestWalk(P.x,P.z,true) or goal,goal,nil) P.at=1 end
    if P.path then while P.at<#P.path do local x,z=Squad.pos(P.path[P.at]) if dist(P,{x=x,z=z})<1.8 then P.at+=1 else break end end
     local x,z=Squad.pos(P.path[P.at]) local d=dist(P,{x=x,z=z}) local st=math.min(d,16*DT) if d>.1 then P.x+=(x-P.x)/d*st P.z+=(z-P.z)/d*st end end
    P.y=math.max(W.ground(P.x,P.z),-1.5)+3 end
   P.vx,P.vz=(P.x-ox)/DT,(P.z-oz)/DT
   if tgt and t>=P.nextShot and not P.quiet then P.ammo-=1 P.nextShot=t+.5 if P.ammo<=0 then P.ammo=6 P.nextShot=t+2 end
    if math.random()<math.clamp(.8-td/110-(math.abs(P.vx)+math.abs(P.vz)>4 and .2 or 0),.12,.8) then tgt.hp-=20*100/power.hp tgt.hurtFrom=P tgt.detected=true end
    sq:suspicion(P.x,P.z,55) end
   P.hp=math.min(100,P.hp+.5*DT)
   for _,s in live do if not s.detected then local d=dist(s,P) if d<70 and ((P.x-s.x)*s.lx+(P.z-s.z)*s.lz)/math.max(d,.1)>.35 and W.los(s.x,s.y,s.z,P.x,P.y,P.z) then s.track+=DT/2.5*(1-d/70*.6) if s.track>=1 then s.detected=true end end end end
  end
  live={} for _,s in all do if s.hp>0 then table.insert(live,s) end end if #live==0 then break end
  sq:step(t,live,up)
  local volley={}
  for _,s in live do local o=s.order
   if o.standDown then s.detected,s.track=false,.4 end
   if TRACE==kind and n==1 and o.say then print(("%5.1f %-8s %-9s →%s %s"):format(t,s.post,s.role or "-",s.target and s.target.id or "-",o.say)) end
   if o.fire then local p=o.fire volley[p.id]=(volley[p.id] or 0)+1 m.salvo=math.max(m.salvo,volley[p.id])
    if W.los(s.x,s.y+1.5,s.z,p.x,p.y,p.z) then local h=0 for _=1,4 do if math.random()<Squad.hitChance(dist(s,p),math.sqrt(p.vx^2+p.vz^2),power.aim) then h+=2 end end m.dmg+=h if not GOD then p.hp-=h end end end
   local mx,mz=0,0 if o.x then local d=dist(s,o) if d>.05 then local st=math.min(d,o.speed*DT) mx,mz=(o.x-s.x)/d*st,(o.z-s.z)/d*st s.x+=mx s.z+=mz s.y=W.ground(s.x,s.z)+3 end end
   local fx,fz=o.fx and o.fx-s.x or mx,o.fz and o.fz-s.z or mz local q=math.sqrt(fx*fx+fz*fz) if q>.05 then s.lx,s.lz=fx/q,fz/q end end
  if sq.phase=="search" then m.search+=DT end
  if sq.phase=="fight" and #live>=3 then m.fight+=DT
   local cl,home=0,false for _,a in live do local k=0 for _,b in live do if dist(a,b)<8 then k+=1 end end cl=math.max(cl,k) if math.sqrt(a.x^2+(a.z+4)^2)<27 then home=true end end
   if cl>=3 then m.clump+=DT end if home then m.home+=DT end
   local aware=0 for _,s in live do if s.role then aware+=1 end end
   if #sq.hot>=2 and aware>=#sq.hot+1 then m.multi+=DT -- видят двоих и больше: у каждого ли есть свой пират?
    local on={} for _,s in live do if s.role and s.target then on[s.target.id]=true end end
    local c=0 for _ in on do c+=1 end if c==1 then m.alone+=DT end for _,h in sq.hot do if not on[h.id] then m.free+=DT break end end end
   if TRACE==kind and n==1 and math.floor(t/4)~=math.floor((t-DT)/4) then local q={} for _,s in live do table.insert(q,("%s:%s→%s(%.0f,%.0f)"):format(s.post,s.role or "?",s.target and s.target.id or "-",s.x,s.z)) end local pq={} for _,p in up do table.insert(pq,("%d(%.0f,%.0f)%.0f"):format(p.id,p.x,p.z,p.hp)) end print(("%5.1f %s | "):format(t,table.concat(pq," "))..table.concat(q," ")) end
  end
 end
 local dead=0 for _,s in all do if s.hp>0 then dead+=1 end m.swaps+=s.swaps or 0 end
 for _,p in ps do if p.hp<=0 then m.down+=1 end end
 m.time,m.win=t,dead==0 and 1 or 0
 return m
end
print(("%-6s %-9s %6s %6s %6s %6s %6s %8s %9s %7s %6s %6s"):format("игроки","план","побед%","пало","время","куча%","дом%","все на 1%","забыт %","урон/с","залп","смен"))
local c0=os.clock()
for size=1,4 do if SIZE and size~=SIZE then continue end
 local sum={win=0,down=0,n=0}
 for _,kind in ORDER do if TRACE and TRACE~=kind then continue end
  local a={} for n=1,RUNS do for k,v in run(kind,size,n) do a[k]=k=="salvo" and math.max(a[k] or 0,v) or (a[k] or 0)+v end end
  local f,mu=math.max(a.fight,.1),math.max(a.multi,.1)
  print(("%-6d %-9s %5.0f%% %6.1f %6.0f %6.1f %6.0f %8.1f %9.1f %7.1f %6d %6.1f"):format(size,kind,a.win/RUNS*100,a.down/RUNS,a.time/RUNS,a.clump/f*100,a.home/f*100,a.alone/mu*100,a.free/mu*100,a.dmg/a.time,a.salvo,a.swaps/RUNS))
  sum.win+=a.win sum.down+=a.down sum.n+=RUNS end
 print(("%-6d ИТОГО     %5.0f%%  пало %.1f из %d  (%d захватов, %.0f с)"):format(size,sum.win/sum.n*100,sum.down/sum.n,size,sum.n,os.clock()-c0)) end
