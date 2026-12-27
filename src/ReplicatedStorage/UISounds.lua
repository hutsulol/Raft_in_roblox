-- Звуки интерфейса: кнопки, окна, инвентарь. Только для клиента.
-- Источник: Seed Audio 1.0 (sounds/ui_game_seed: варианты _v1.._v3, выбранный — без суффикса).
-- Громкость одиночных эффектов выровнена в файлах. У крафта свой микс ниже.
--
-- Все звуки ниже загружены в Roblox (Asset Manager → DEV_PIRATE), доступ игре выдан при загрузке.
local SoundService = game:GetService("SoundService")
local Foley = require(script.Parent:WaitForChild("OceanGear"):WaitForChild("Foley"))
local QuestSounds = require(script.Parent:WaitForChild("QuestSounds"))

local M = {}
M.IDS = {
	Inv_Open = 124047973046524,  -- инвентарь открыт: молния рюкзака расстёгивается (вариант 1)
	Inv_Close = 107841008529266, -- инвентарь закрыт: молния застёгивается (вариант 2)
	Craft_Denied = 94767151577068, -- не хватает ресурсов: стук в запертую защёлку (UI_Denied, вариант 1)
}
local DEFAULT_VOLUME = 0.7

-- Один экземпляр на звук: повтор перезапускает его, а не плодит копии.
local cache = {}
local lastAt = {}
function M.play(name, minGap)
	local id = M.IDS[name]
	if not id then
		warn("[UISounds] неизвестный звук: " .. tostring(name))
		return
	end
	local now = os.clock()
	if minGap and lastAt[name] and now - lastAt[name] < minGap then return end
	lastAt[name] = now
	local s = cache[name]
	if not (s and s.Parent) then
		s = Instance.new("Sound")
		s.Name = "UISfx_" .. name
		s.SoundId = "rbxassetid://" .. id
		s.Volume = DEFAULT_VOLUME
		s.Parent = SoundService
		cache[name] = s
	end
	s.TimePosition = 0
	pcall(function() s:Play() end)
end

-- Короткий стук материала на нажатии, затем защёлка и две ноты после выдачи.
-- У каждой ноты свой Sound, чтобы хвост первой не обрезался при старте второй.
local bank = {}
local function layer(name, volume, take)
	local s = Instance.new("Sound")
	s.Name = "UISfx_Craft_" .. name
	s.Volume = volume
	if take then
		Foley.bind(s,take)
	else
		s.SoundId = QuestSounds.id("Quest_HintOff")
	end
	s.Parent = SoundService
	table.insert(bank,s)
	return s
end
local wood = layer("Wood", .37, "FoleyWood2")
local plastic = layer("Plastic", .43, "FoleyPlastic1")
local fibre = layer("Fibre", .41, "FoleyGetLeaves1")
local metal = layer("Metal", .35, "FoleyClink3")
local click = layer("Lock", .26, "FoleyClink1")
local low, high = layer("Low", .43), layer("High", .39)
task.spawn(Foley.preload,bank)

local rng = Random.new()
local function strike(s, speed)
	if not s.IsLoaded then return end -- не проигрывать запоздалый звук поверх следующего
	s.PlaybackSpeed = speed
	Foley.play(s)
end

function M.craftStart(costs)
	local now = os.clock()
	if lastAt.tap and now-lastAt.tap < .12 then return end
	lastAt.tap = now
	local pitch = rng:NextNumber(.96,1.04)
	if costs.Iron_Ingot or costs.Rubbish then
		strike(metal, .91*pitch)
	elseif (costs.Plastic or 0) > (costs.Log or 0) then
		strike(plastic, 1.35*pitch)
	elseif costs.Leaves and not costs.Log then
		strike(fibre, .89*pitch)
	else
		strike(wood, 1.42*pitch)
	end
end

function M.craftSuccess()
	local now = os.clock()
	-- Даже при нулевом пинге оставляем место для первого удара.
	local at = math.max(now,(lastAt.tap or 0)+.14)
	if lastAt.finish and at-lastAt.finish < .22 then return end
	lastAt.finish = at
	local root = rng:NextNumber(1.29,1.37)
	task.delay(at-now,function()
		strike(click, 1.12)
		strike(low, root)
		task.delay(.095,strike,high,root*1.5)
	end)
end

return M
