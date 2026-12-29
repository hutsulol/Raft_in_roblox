-- Покадровые значения для титров. Источник тот же, что у клиента и PassiveIncome.
local fs,json=require("@lune/fs"),require("@lune/serde")
local Island=require("../../src/ReplicatedStorage/LivingIsland")
local frames={}
for i=0,math.ceil(Island.DURATION*30)-1 do
	local t=i/30
	local scale,y=Island.layout(1280,720,112)
	table.insert(frames,{scale=scale*math.min(1,t/.22,(Island.DURATION-t)/.22),y=y,
		amount=Island.counter(0,Island.RATE,t),diff=Island.RATE,name=Island.NAME})
end
fs.writeFile("assets_out/tmp/screen.json",json.encode("json",frames))
