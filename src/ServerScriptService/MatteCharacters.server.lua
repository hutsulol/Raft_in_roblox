--[[
	МАТОВЫЕ ПЕРСОНАЖИ. Тела жителей и пиратов сделаны из Plastic/SmoothPlastic, и на
	солнце от них шли яркие блики, как от пластмассы. Меняем материал у шаблонов
	один раз при старте сервера: все копии рождаются уже матовыми. Игроков и вещи в
	руках (Tool) не трогаем.
]]
local MATTE = Enum.Material.Fabric
local SHINY = { [Enum.Material.Plastic] = true, [Enum.Material.SmoothPlastic] = true }

local function matte(rig)
	for _, d in rig:GetDescendants() do
		if d:IsA("BasePart") and SHINY[d.Material] and not d:FindFirstAncestorWhichIsA("Tool") then
			d.Material = MATTE
			d.Reflectance = 0
		end
	end
end

local count = 0
for _, place in { game:GetService("ReplicatedStorage"), game:GetService("ServerStorage"), workspace } do
	for _, h in place:GetDescendants() do
		local rig = h:IsA("Humanoid") and h.Parent
		if rig and rig:IsA("Model") and not game:GetService("Players"):GetPlayerFromCharacter(rig) then
			matte(rig)
			count += 1
		end
	end
end
print(("[Персонажи] матовых моделей: %d"):format(count))
