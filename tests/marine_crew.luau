-- Выбор морпехов по званию и порядок мимики: злость → боль → злость → смерть.
local fs,luau,task=require("@lune/fs"),require("@lune/luau"),require("@lune/task")
local function node(name,kids) local n={Name=name,attr={},kids=kids or {}} function n:FindFirstChild(k) return self.kids[k] end function n:WaitForChild(k) return self.kids[k] or k end
 function n:GetAttribute(k) return self.attr[k] end function n:SetAttribute(k,v) self.attr[k]=v end return n end
local models=node("MarineModels") for _,r in {"Private","Rifleman","Corporal","Sergeant","Officer"} do for i=1,3 do local k=("Marine_%s_%d"):format(r,i) models.kids[k]=node(k) end end
local RS=node("RS") local env={game={GetService=function() return RS end},workspace={GetServerTimeNow=os.clock},task=task}
local function load(p) return luau.load(luau.compile(fs.readFile(p)),{environment=setmetatable(env,{__index=getfenv()})})() end
local Face=load("src/ReplicatedStorage/CharacterFace.lua") env.require=function() return Face end
local Crew=load("src/ReplicatedStorage/MarineCrew.lua")
assert(Crew.pick("Private")==nil,"без моделей должен быть nil") RS.kids.MarineModels=models
local seen,prev={},nil for _=1,200 do local m=Crew.pick("Private") assert(m and m.Name:match("^Marine_Private_%d$")) assert(m~=prev,"близнецы подряд") prev=m seen[m.Name]=true end
local n=0 for _ in seen do n+=1 end assert(n==3) for _=1,50 do assert(Crew.pick(Crew.Boarders)) end
local m,fire=node("x",{FaceTextures=true}),nil local hum={Health=100,HealthChanged={Connect=function(_,f) fire=f end}}
Crew.wire(m,hum,"Angry") assert(m.attr.FaceEmotion=="Angry") Crew.mood(m,"Rage") assert(m.attr.FaceEmotion=="Rage")
hum.Health=80 fire(80) assert(m.attr.FaceEmotion=="Hit") Crew.mood(m,"Angry") assert(m.attr.FaceEmotion=="Hit","боль перебита") task.wait(.6) assert(m.attr.FaceEmotion=="Angry")
hum.Health=0 fire(0) Crew.mood(m,"Rage") task.wait(.6) assert(m.attr.FaceEmotion=="Dead") Crew.wire(node("y"),hum,"Angry")
-- Подключение может запоздать до смерти. Повторный запуск плавания не добавляет подписку.
local late = node("late", {FaceTextures=true})
Crew.wire(late, hum, "Angry")
assert(late.attr.FaceEmotion == "Dead", "умер до подключения мимики")
local live, connections = node("live", {FaceTextures=true}), 0
local h = {Health=100, HealthChanged={Connect=function() connections += 1 end}}
for _ = 1, 10 do Crew.wire(live, h, "Angry") end
assert(connections == 1 and live.attr.FaceEmotion == "Angry")
print("marine_crew: OK")
