-- Свои звуки каждой пушки. Один файл на пушку, внутри куски: {начало, конец, громкость}.
-- Генератор и исходники: E:/Roblox-output/GunFeel_v1. Пока номера файла нет, пушка молчит:
-- старые общие звуки (щелчок Roblox, пушечный выстрел) сюда не подставлять.
local Sounds = {}
Sounds.ids = {
	-- заполняется после загрузки: Cannon = "rbxassetid://…"
}
Sounds.regions = {
	Ballista = {fire1={0.05,2.05,0.8}, fire2={2.17,4.17,0.8}, fire3={4.29,6.29,0.8}, reload={6.41,9.03,0.45}, hit={9.15,10.15,0.7}},
	Battleship = {fire1={0.05,6.85,1}, fire2={6.97,13.77,1}, reload={13.89,18.24,0.5}, hit={18.36,23.86,1}},
	Big_Magma_Cannon = {charge={0.05,0.6,0.6}, fire1={0.72,5.47,1}, fire2={5.59,10.34,1}, reload={10.46,14,0.45}, hit={14.12,17.82,0.95}},
	Bofors = {fire1={0.05,2.3,0.92}, fire2={2.42,4.67,0.92}, fire3={4.79,7.04,0.92}, reload={7.16,9.33,0.45}, hit={9.45,11.85,0.78}},
	Cannon = {fire1={0.05,3.15,1}, fire2={3.27,6.37,1}, fire3={6.49,9.59,1}, reload={9.71,12.17,0.42}, hit={12.29,13.29,0.72}},
	Common = {turn_light={0.05,1.55,0.3}, turn_heavy={1.67,3.17,0.3}, vent={3.29,4.39,0.42}, splash={4.51,5.61,0.55}, empty={5.73,5.93,0.4}, grab={6.05,6.45,0.35}},
	Deffender = {fire1={0.05,1.55,0.68}, fire2={1.67,3.17,0.68}, fire3={3.29,4.79,0.68}, reload={4.91,6.48,0.42}, hit={6.6,8.65,0.7}},
	FireworkBattery = {fire1={0.05,2.2,0.62}, fire2={2.32,4.47,0.62}, fire3={4.59,6.74,0.62}, reload={6.86,9.63,0.42}, hit={9.75,12.95,0.72}},
	IceCannon = {charge={0.05,0.85,0.5}, fire1={0.97,3.27,0.75}, fire2={3.39,5.69,0.75}, reload={5.81,6.58,0.36}, hit={6.7,7.65,0.6}},
	MagmaCannon = {fire1={0.05,2.65,0.95}, fire2={2.77,5.37,0.95}, fire3={5.49,8.09,0.95}, reload={8.21,10.97,0.45}, hit={11.09,12.59,0.62}},
	Mortar = {charge={0.05,0.35,0.5}, fire1={0.47,2.72,0.88}, fire2={2.84,5.09,0.88}, fire3={5.21,7.46,0.88}, reload={7.58,10.66,0.45}, hit={10.78,13.98,0.9}},
	Phalanx = {charge={0.05,0.45,0.5}, fire1={0.57,3.77,0.95}, fire2={3.89,7.09,0.95}, reload={7.21,9.88,0.4}, hit={10,10.4,0.5}},
	Pulemet_lvl_1 = {charge={0.05,0.74,0.5}, fire1={0.86,1.82,0.72}, fire2={1.94,2.9,0.72}, fire3={3.02,3.98,0.72}, reload={4.1,5.42,0.42}, hit={5.54,5.84,0.4}},
	Pulemet_lvl_2 = {charge={0.05,0.5,0.5}, fire1={0.62,2.37,0.9}, fire2={2.49,4.24,0.9}, reload={4.36,7.83,0.42}, hit={7.95,8.3,0.45}},
	Rockets = {fire1={0.05,3.15,0.88}, fire2={3.27,6.37,0.88}, fire3={6.49,9.59,0.88}, reload={9.71,12.58,0.45}, hit={12.7,16.3,0.95}},
	StormBeacon = {charge={0.05,0.55,0.5}, fire1={0.67,5.12,0.92}, fire2={5.24,9.69,0.92}, reload={9.81,12.68,0.36}, hit={12.8,13.6,0.7}},
}
-- Дальность слышимости в студах
-- Вся очередь записана одним куском: играем его только на первом патроне
Sounds.burst = { Pulemet_lvl_2 = true, Phalanx = true }
Sounds.reach = { fire = 340, hit = 300, charge = 90, reload = 70 }

local last, heard = {}, {}
function Sounds.pick(set, key)
	local r = Sounds.regions[set]
	if not r then return end
	if r[key] then return r[key], key end
	local n = 0
	while r[key..(n+1)] do n += 1 end
	if n == 0 then return end
	local i = math.random(n)
	if n > 1 and i == last[set..key] then i = i % n + 1 end
	last[set..key] = i
	return r[key..i], key..i
end
function Sounds.length(set, key)
	local r = Sounds.regions[set] and Sounds.regions[set][key]
	return r and r[2]-r[1] or 0
end

-- where: точка или деталь. Возвращает Sound, чтобы его можно было остановить.
function Sounds.play(set, key, where, speed, looped)
	local id, r = Sounds.ids[set], Sounds.pick(set, key)
	if not id or not r then return end
	-- десяток попаданий в один кадр не складываем в кашу
	local now = os.clock()
	if not looped and now-(heard[set..key] or 0) < .045 then return end
	heard[set..key] = now
	local holder = where
	if typeof(where) == "Vector3" then
		holder = Instance.new("Attachment")
		holder.WorldPosition = where
		holder.Parent = workspace.Terrain
	end
	local s = Instance.new("Sound")
	s.Name, s.SoundId, s.Volume = "GunSound", id, r[3]
	s.PlaybackRegionsEnabled = true
	s.PlaybackRegion = NumberRange.new(r[1], r[2])
	s.LoopRegion = s.PlaybackRegion
	s.Looped = looped == true
	s.PlaybackSpeed = speed or (.97 + math.random()*.06)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 14
	s.RollOffMaxDistance = Sounds.reach[key:match("^%a+")] or 80
	s.Parent = holder
	s:Play()
	if not looped then
		task.delay((r[2]-r[1])/s.PlaybackSpeed+.25, function()
			if holder ~= where then holder:Destroy() else s:Destroy() end
		end)
	end
	return s
end
return Sounds
