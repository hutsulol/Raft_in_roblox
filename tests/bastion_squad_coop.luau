-- Стойкость отряда: 1–4 игрока, пожар, внезапные смерти, выход игроков. lune run tests/bastion_squad_coop [боёв]
local fs,luau=require("@lune/fs"),require("@lune/luau")
local W=require("./bastion_world")
local Squad=luau.load(fs.readFile("src/ServerScriptService/BastionSquad.lua"),{debugName="BastionSquad"})()
local N=tonumber(require("@lune/process").args[1]) or 40
local proto=Squad.new({ground=W.ground,obstacle=W.obstacle,los=W.los,random=math.random}) proto:build()
local worst,sum,ticks,fired,roles,off=0,0,0,0,{},0
for n=1,N do
 math.randomseed(n)
 local sq=Squad.new(proto.env) for _,k in {"y","top","walk","reach","cells","ready"} do sq[k]=proto[k] end
 local live,players={},{}
 for _,p in {"Captain","Gate","Lookout","West","East","Beach"} do local s=Squad.DUTIES[p].stops[1] local x,z=Squad.pos(sq:nearestWalk(s[1],s[2],true)) table.insert(live,{id=p,post=p,boss=p=="Captain",react=.6,hp=100,x=x,z=z,y=W.ground(x,z)+3,lx=0,lz=1}) end
 local joined=0
 for i=1,n%4+1 do players[i]={id=i,x=math.random(-60,60),z=math.random(30,66),y=5,vx=0,vz=0} end
 for t=0,120,.12 do
  sq:setLevel(#players)
  if (joined or 0)<sq.power.extra and #live>=4 and math.random()<.02 then joined=(joined or 0)+1 local k=Squad.RESERVE[joined] local s=Squad.DUTIES[k].stops[1] local x,z=Squad.pos(sq:nearestWalk(s[1],s[2],true)) table.insert(live,{id=k,post=k,react=.7,hp=100,x=x,z=z,y=W.ground(x,z)+3,lx=0,lz=1}) end
  if math.random()<.002 and #players<4 then table.insert(players,{id=100+math.floor(t*10),x=math.random(-60,60),z=60,y=5,vx=0,vz=0}) end
  for _,p in players do if math.random()<.02 then p.vx,p.vz=math.random(-16,16),math.random(-16,16) end p.x=math.clamp(p.x+p.vx*.12,-72,72) p.z=math.clamp(p.z+p.vz*.12,-62,70) p.y=math.max(W.ground(p.x,p.z),-1.5)+3 end
  if math.random()<.0015 then table.remove(players) end
  if math.random()<.004 and #live>0 then table.remove(live,math.random(#live)) end
  for _,s in live do if math.random()<.01 then s.disabled=not s.disabled end if math.random()<.004 then s.detected=true s.hurtFrom=players[1] s.hp=math.max(5,s.hp-20) end end
  local c=os.clock() sq:step(t,live,players) c=os.clock()-c worst=math.max(worst,c) sum+=c ticks+=1
  for _,s in live do local o=s.order if s.role then roles[s.role]=true end if o.fire then fired+=1 end if o.standDown then s.detected=false end
   if o.x then assert(o.x==o.x and o.speed) local d=math.sqrt((o.x-s.x)^2+(o.z-s.z)^2) if d>.05 then local k=math.min(1,o.speed*.12/d) s.x+=(o.x-s.x)*k s.z+=(o.z-s.z)*k s.y=W.ground(s.x,s.z)+3 end if not sq.walk[Squad.cellAt(s.x,s.z)] then off+=1 end end end
 end end
local r={} for k in roles do table.insert(r,k) end table.sort(r)
print(("%d боёв без ошибок; такт в среднем %.2f мс, худший %.1f мс; очередей %d; роли: %s; тактов в препятствии %.2f%%"):format(N,sum/ticks*1000,worst*1000,fired,table.concat(r," "),off/ticks/6*100))
