-- Цены в «Пиратах». За один корпус отвечает весь плот.
local D = {
	order = {"OpenBoat","RIB","Launch","Cutter","Patrol"},
	commands = {"Кругом", "Ко мне", "В атаку", "К борту"},
	byId = {
		OpenBoat = {title="Моторка", price=450, hull=95, speed=39, length=17, beam=7.4, crew=2, mounts=1},
		RIB = {title="РИБ", price=700, hull=120, speed=42, length=20, beam=8.5, crew=2, mounts=1},
		Launch = {title="Катер", price=900, hull=165, speed=35, length=22, beam=9, crew=2, mounts=1},
		Cutter = {title="Сейнер", price=1100, hull=240, speed=28, length=26, beam=10.6, crew=2, mounts=1},
		Patrol = {title="Патрульный", price=1600, hull=340, speed=32, length=32, beam=11.8, crew=2, mounts=2},
	},
	-- Только для импорта старого сохранения. Новая покупка всегда без оружия.
	legacy = {
		Chaika={"OpenBoat","Pulemet_lvl_1",95}, Turtle={"RIB","Cannon",340},
		Raskat={"Launch","Mortar",165}, Harpooner={"Cutter","Ballista",135},
		Flagship={"Patrol","Cannon",220},
	},
	slots = {"GunMount","GunMount2"},
	scale = .74,
	arc = 110,
	returnPrice = 60,
}

function D.fits(gun)
	-- Тяжёлый «Вулкан» требует усиленного основания.
	return gun~=nil and gun.model~="Big_Magma_Cannon"
end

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
