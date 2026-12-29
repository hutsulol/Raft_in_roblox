-- Общий доход плота за игровой час. Состав смены постоянен, грузчик № 8 берёт караул.
local LivingIsland = {}
LivingIsland.ENABLED = true
LivingIsland.RATE = 24
LivingIsland.DURATION = 4.6
LivingIsland.NAME = "Каменоломня"

function LivingIsland.save(free)
	if free then return {freed=true,workers={7,8,9,10},guard=8} end
end

function LivingIsland.restore(saved)
	return type(saved)=="table" and saved.freed==true
end

-- Последняя смерть проверяется по всем шести серверным Humanoid, включая попадания с моря.
function LivingIsland.cleared(roster)
	for i=1,6 do
		if not roster[i] or roster[i].Health>0 then return false end
	end
	return true
end

function LivingIsland.share(rate,count,index)
	return math.floor(rate/count)+(index<=rate%count and 1 or 0)
end

function LivingIsland.layout(width,height,healthBottom)
	local top=math.max(112,healthBottom or 0)+12
	local scale=math.min(1.25,width/590,height/510,math.max(.1,(height-top-38)/256))
	return scale,math.max(height*.47,top+128*scale)
end

function LivingIsland.counter(old,new,t)
	return old+math.floor((new-old)*(1-(1-math.clamp(t/1.6,0,1))^3)+.5)
end
return LivingIsland
