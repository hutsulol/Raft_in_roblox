-- Связка BastionCrew с игрой на заглушках Roblox: ловит ошибки кода, НЕ заменяет Studio.
-- lune run tests/bastion_crew_mock
local fs,luau,task,R=require("@lune/fs"),require("@lune/luau"),require("@lune/task"),require("@lune/roblox")
local W=require("./bastion_world")
local V,CF=R.Vector3,R.CFrame
local frame=CF.new(140,0,390)*CF.Angles(0,.7,0)
local clock=0 local queue={}
local function inst(class,name,t) t=t or {} t.ClassName,t.Name=class,name t.attrs=t.attrs or {} t.kids={} 
 function t:GetAttribute(k) return self.attrs[k] end function t:SetAttribute(k,v) self.attrs[k]=v end
 function t:IsA(c) return c==self.ClassName or c=="BasePart" and self.ClassName=="Part" end
 function t:GetChildren() return table.clone(self.kids) end
 function t:FindFirstChild(n) for _,k in self.kids do if k.Name==n then return k end end return nil end
 function t:FindFirstChildOfClass(c) for _,k in self.kids do if k.ClassName==c then return k end end return nil end
 function t:WaitForChild(n) return n end
 return t end
local function put(p,c) c.Parent=p table.insert(p.kids,c) return c end
local env_los=W.los
local workspace=inst("Workspace","Workspace")
function workspace:GetServerTimeNow() return clock end
function workspace:GetPartBoundsInBox(box) local p=frame:PointToObjectSpace(box.Position) local top=W.obstacle(p.X,p.Y-3.2,p.Z)
 return top and {{Name="Wall",CFrame=frame*CF.new(p.X,top-1,p.Z),Size=V.new(1,2,1),Position=(frame*CF.new(p.X,top-1,p.Z)).Position}} or {} end
function workspace:Raycast(a,d,params) local p=frame:PointToObjectSpace(a)
 if params.ground then local y=W.ground(p.X,p.Z) return y and {Position=(frame*CF.new(p.X,y,p.Z)).Position} or nil end
 local q=frame:PointToObjectSpace(a+d) return not env_los(p.X,p.Y,p.Z,q.X,q.Y,q.Z) and {} or nil end
local players=inst("Players","Players") function players:GetPlayers() return self.list end players.list={}
function players:GetPlayerFromCharacter(c) for _,p in self.list do if p.Character==c then return p end end return nil end
local function rig(at,hp) local m=inst("Model","rig") local h=put(m,inst("Humanoid","Humanoid",{Health=hp,MaxHealth=hp})) function h:MoveTo(p) self.goal=p end
 local r=put(m,inst("Part","HumanoidRootPart",{Position=at,CFrame=CF.new(at),AssemblyLinearVelocity=V.new(0,0,0)})) return m,h,r end
local function newPlayer(id,x,z) local m,h,r=rig((frame*CF.new(x,math.max(W.ground(x,z) or -2,-1.5)+3,z)).Position,100) return {UserId=id,Character=m,ClassName="Player",IsA=function(_,c) return c=="Player" end},h,r end
local G=setmetatable({},{__index=getfenv and getfenv() or _G})
local shots=0
local Squad=luau.load(fs.readFile("src/ServerScriptService/BastionSquad.lua"),{debugName="Squad",environment={math=math}})()
local warned={}
local vmeta={zero=V.new(0,0,0),yAxis=V.new(0,1,0),new=V.new}
local sandbox={
 game={GetService=function(_,n) return n=="Players" and players or workspace end},
 script={Parent={WaitForChild=function(_,n) return n end}},
 require=function(n) if n=="BastionSquad" then return Squad end return {burst=function(r,t,clear,chance) assert(type(chance(30,5))=="number") shots+=1 end} end,
 RaycastParams={new=function() return setmetatable({},{__newindex=function(t,k,v) if k=="FilterType" and v=="inc" then rawset(t,"ground",true) end rawset(t,k,v) end}) end},
 OverlapParams={new=function() return {} end},
 Enum={RaycastFilterType={Include="inc",Exclude="exc"},OrientationAlignmentMode={OneAttachment=1}},
 Instance={new=function(c) return inst(c,c) end},Vector3=vmeta,Vector2=R.Vector2,CFrame={new=CF.new,lookAt=CF.lookAt,lookAlong=function(_,d) return CF.lookAt(V.new(0,0,0),d) end},
 os={clock=function() return clock end},task={wait=function() coroutine.yield() end,spawn=function(f,...) local c=coroutine.create(f) table.insert(queue,c) local ok,e=coroutine.resume(c,...) assert(ok,e) end},
 warn=function(...) table.insert(warned,table.concat({...}," ")) end,print=print,
}
local Crew=luau.load(fs.readFile("src/ServerScriptService/BastionCrew.lua"),{debugName="Crew",environment=sandbox})()
local function play(size,hurtTest)
 clock+=100 queue={} shots=0 players.list={}
 local island=inst("Model","BastionIsle_SCENE") function island:GetPivot() return frame end island.Parent=workspace
 for _,n in {"Blockhouse","Interior","Vegetation"} do island[n]=inst("Folder",n) end for _,n in {"Ground","Rocks","Shore"} do island[n]=inst("Part",n) end
 local enemies=put(island,inst("Folder","Enemies"))
 local joined={}
 local function add(post,marker) local m,h,r=rig(marker.Position+V.new(0,3.05,0),100) m.attrs={DuskIndex=1,IslandPost=post,ReactDelay=.5} put(enemies,m) return m end
 Crew.enlist=function(_,_,post,cfg,marker) assert(cfg.crew) table.insert(joined,post) local p=frame:PointToObjectSpace(marker.Position)
  for _,q in players.list do local a=frame:PointToObjectSpace(q.Character:FindFirstChild("HumanoidRootPart").Position) assert(not W.los(a.X,a.Y+1.5,a.Z,p.X,p.Y+3,p.Z),"резерв появился на виду") end return add(post,marker) end
 for _,post in {"Captain","Gate","Lookout","West","East","Beach"} do add(post,Crew.start(island,post,nil)) end
 Crew.adopt(island)
 local function tick(n) for _=1,n do clock+=.12 for _,c in queue do if coroutine.status(c)=="suspended" then local ok,e=coroutine.resume(c) assert(ok,e) end end
  for _,m in enemies.kids do local h,r=m.kids[1],m.kids[2] if h.goal and h.Health>0 then local d=(h.goal-r.Position)*V.new(1,0,1) if d.Magnitude>.1 then local p=frame:PointToObjectSpace(r.Position+d.Unit*math.min(d.Magnitude,(h.WalkSpeed or 8)*.12)) r.Position=(frame*CF.new(p.X,(W.ground(p.X,p.Z) or 0)+3,p.Z)).Position r.CFrame=CF.lookAt(r.Position,r.Position+d) end end end end end
 tick(80)
 local spots={{0,46},{-45,45},{45,45},{8,50}} local hums,roots={},{}
 for i=1,size do local p,h,r=newPlayer(i,spots[i][1],spots[i][2]) players.list[i]=p hums[i],roots[i]=h,r end
 tick(80)
 -- попадание: дальний игрок ранит дозорного и помечает себя creator
 local victim=enemies.kids[4] put(victim.kids[1],inst("ObjectValue","creator",{Value=players.list[size]})) victim.kids[1].Health-=20 victim:SetAttribute("Detected",true)
 Crew.heard(island,roots[size].Position,55) tick(3)
 local contact for _,m in {victim} do contact=m:GetAttribute("SquadRole") end
 tick(160)
 local hpMax=victim.kids[1].MaxHealth local onIt={} for _,m in enemies.kids do local r=m:GetAttribute("SquadRole") if r then onIt[r]=(onIt[r] or 0)+1 end end
 local rs={} for k,v in onIt do table.insert(rs,k.."×"..v) end table.sort(rs)
 -- один вышел, остальные добиты: отряд обязан закрыться сам
 table.remove(players.list) tick(20)
 for _,m in enemies.kids do m.kids[1].Health=0 end tick(5)
 print(("игроков %d: сила %s, пиратов %d (резерв: %s), здоровье %d, очередей %d, фаза %s, роли %s"):format(size,tostring(island:GetAttribute("SquadLevel") or 1),#enemies.kids,table.concat(joined," "),hpMax,shots,tostring(island:GetAttribute("SquadPhase")),table.concat(rs," ")))
 assert(#enemies.kids==6+Squad.POWER[size].extra,"резерв не пришёл") assert(math.abs(hpMax-Squad.POWER[size].hp)<.01) assert(shots>0,"не стреляют")
 for _,c in queue do assert(coroutine.status(c)=="dead","цикл не закрылся") end
end
for size=1,4 do play(size) end
for _,w in warned do print("WARN",w) end assert(#warned==0,"были предупреждения")
print("связка: ошибок нет")
