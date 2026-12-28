-- Цены в «Пиратах». За один корпус отвечает весь плот.
local D = {
	order = {"Chaika", "Harpooner", "Turtle", "Raskat", "Flagship"},
	commands = {"Кругом", "Ко мне", "В атаку", "К борту"},
	byId = {
		Chaika = {title="Чайка", price=450, hull=95, speed=39, distance=35, reload=.38, gun="Pulemet_lvl_1"},
		Harpooner = {title="Гарпунёр", price=700, hull=135, speed=35, distance=54, reload=3.1, gun="Ballista"},
		Turtle = {title="Черепаха", price=900, hull=340, speed=28, distance=27, reload=2.2, gun="Cannon"},
		Raskat = {title="Раскат", price=1100, hull=165, speed=29, distance=92, reload=4, gun="Mortar"},
		Flagship = {title="Флагман", price=1600, hull=220, speed=32, distance=48, reload=1.8, gun="Cannon"},
	},
	returnPrice = 60,
}

function D.limit(day)
	return if day >= 20 then 2 else 1
end

function D.helm(raft)
	local wheel = raft:FindFirstChild("RaftDecor_wheel", true)
	if wheel then
		if wheel:IsA("BasePart") then return wheel end
		local part = wheel:FindFirstChildWhichIsA("BasePart",true)
		if part then return part end
	end
	return raft.PrimaryPart
end

return D
