-- На экспортированном рельефе, без Roblox. Идём весь день и ночь, затем отдельный прогон после загрузки.
local fs,serde=require("@lune/fs"),require("@lune/serde")
local map=serde.decode("json",fs.readFile("assets_out/tmp/nav.json"))
local walls=serde.decode("json",fs.readFile("assets_out/tmp/walls.json"))
local Shift=require("../../src/ServerScriptService/LivingShift")
local Paths=require("../../src/ServerScriptService/LivingPaths")
local Brain=require("../../src/ServerScriptService/PirateIslandBrain")
local Tactics=require("../../src/ServerScriptService/PirateTactics")
local C=require("../../src/ReplicatedStorage/PirateIslandDefs").COMBAT
local nav=Paths.new(map)
local function visible() return true end
local function run(free)
	local shift=Shift.new(map,nav,Brain,Tactics,C,free)
	local stuck,clips,blocked,meetings,near=0,0,0,0,0
	local last,still,total={},{},{}
	for i,s in shift.people do last[i]={s.x,s.y,s.z} still[i]=0 total[i]=0 end
	for tick=1,3000 do
		local night=tick%900>700
		shift:step(.2,{},night,visible)
		for i,s in shift.people do
			if s.dead then continue end
			if s.say=="Всё тихо?" then meetings+=1 end
			local p=last[i]
			local delta=math.sqrt((p[1]-s.x)^2+(p[2]-s.y)^2+(p[3]-s.z)^2)
			total[i]+=delta
			if still[i]==55 and i>=3 and i<=5 then print("долгая пауза",tick,i,s.x,s.z,s.tx,s.tz,s.index,s.path and #s.path) end
			still[i]=delta<.001 and still[i]+1 or 0
			if (i==3 or i==4 or i==5) and not night and still[i]>55 then stuck+=1 end
			if i~=1 and not s.climb and not s.top then
				if not nav.open(s.x,s.z) or math.abs(s.y-nav.height(s.x,s.z))>.05 then blocked+=1 end
				for j,w in walls do
					if math.abs(w[2]-s.y-2.55)>=w[5]/2+2.45 then continue end
					local dx,dz=s.x-w[1],s.z-w[3]
					if math.abs(dx)>w[4]+w[6]+2 or math.abs(dz)>w[4]+w[6]+2 then continue end
					local c,b=math.cos(w[7]),math.sin(w[7])
					local x=math.max(0,math.abs(dx*c-dz*b)-w[4]/2)
					local z=math.max(0,math.abs(dx*b+dz*c)-w[6]/2)
					if x*x+z*z<1.05^2 and w[2]+w[5]/2>s.y+.48 then
						if clips<4 then print("пересечение",tick,i,s.x,s.y,s.z,j,w) end
						clips+=1
					end
				end
			end
			if i<=6 then
				for j=1,i-1 do
					local a=shift.people[j]
					if (s.x-a.x)^2+(s.z-a.z)^2+(s.y-a.y)^2<2.8^2 then near+=1 end
				end
			end
			last[i]={s.x,s.y,s.z}
		end
	end
	print("свободен",free,"застряли",stuck,"стены",clips,"высота/сетка",blocked,"встречи (такты)",meetings,"сближения",near,"пройдено",total)
	assert(shift.shipped>=10 and clips==0 and blocked==0 and stuck==0 and near==0)
	if free then assert(total[8]>500) else assert(total[3]>1200 and total[4]>1200 and meetings>0) end
end
run(false)
run(true)
