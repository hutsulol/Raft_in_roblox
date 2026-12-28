-- Единые акценты для клиента, проверки лимитов и звуковой дорожки ролика.
local Cues = { pumpAt=.2 }
local scale = { PM=.64, Orel=1.14, Piton=.91, Uzi=.67, PPSh=.73, AK=.95, M4=.84, Rem=1.32, SVD=1.19, PKM=1.26, RPG=1.52 }
function Cues.effect(id, mobile)
	local rocket, pellets = id == "RPG", id == "Rem" and 8 or 1
	local div = mobile and 2 or 1
	return { scale=scale[id], duration=.05, pellets=pellets, smoke=(rocket and 6 or 4)/div,
		trail=rocket and 10/div or 0, impact=(rocket and 24 or pellets>1 and 4 or 14)/div,
		flash=rocket and 3 or scale[id] >= 1 and 3 or 2 }
end

function Cues.reload(d, count)
	local q, cues = d.timings, {}
	local function mark(t,k) if t then table.insert(cues,{t*d.reload,k}) end end
	if q.shell then
		for i=1,count do table.insert(cues,{q.enter+i*q.shell,"in"}) end
		table.insert(cues,{q.enter+count*q.shell+.055,"pump"})
	else
		mark(q.open,"open")
		mark(q.drop,"out")
		mark(q.seat,"in")
		mark(q.feed and q.feed-.045,"feed")
		mark(q.shut,"close")
		-- У затворной задержки щелчок на отпускании, у рукоятки — в начале хода.
		if q.charge then mark(q.charge-((d.slide or d.id=="M4") and 0 or .065),"bolt") end
	end
	return cues
end
return Cues
