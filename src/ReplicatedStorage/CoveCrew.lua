--[[
	НОВЫЕ ПИРАТ И ПЛЕННЫЙ СТАРТОВОГО ОСТРОВА (решение владельца 28.12.2026).
	Сервер меняет старых актёров на модели из MarineModels прямо в клоне острова,
	до того как остров попадёт в мир: имена, место, поворот, сабля и папка верёвок
	остаются прежними, поэтому сцена, бой и освобождение работают без правок.
	Нет моделей в плейсе — остаются прежние актёры.

	Лицо новых моделей — кадры FaceTextures (их меняет FishermanFaceAnimator),
	поэтому эмоции сцены здесь переводятся в имена CharacterFace.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Face = require(ReplicatedStorage:WaitForChild("CharacterFace"))

local M = {}
M.PIRATE, M.CAPTIVE = "Marine_Sergeant_1", "Captive"

local EMOTION = {
	Pirate = { Focused = "Angry", Calm = "Idle", Happy = "Rage", Effort = "Rage", Fear = "Surprised", Surprised = "Surprised", Dead = "Dead" },
	Captive = { Sad = "Sad", Worried = "Sad", Fear = "Scared", Effort = "Focused", Pain = "Hit", Surprised = "Surprised",
		Relieved = "Happy", Hopeful = "Idle", Happy = "Happy", Calm = "Idle" },
}

function M.isNew(model) return model ~= nil and model:FindFirstChild("FacePlate") ~= nil end

function M.emotion(role, name)
	return EMOTION[role] and EMOTION[role][name] or "Idle"
end
-- Лицо для сцены: тот же вызов, что у старых модулей PirateFace / PrisonerFace.
function M.face(model, role)
	return {
		Expression = function(_, name) Face.Ensure(model, M.emotion(role, name)) end,
	}
end

local function build(source, old)
	local new = source:Clone()
	new.Name = old.Name
	for k, v in pairs(old:GetAttributes()) do
		if k:sub(1, 3) ~= "RBX" then new:SetAttribute(k, v) end   -- служебные имена движок ставить не даёт
	end
	new:SetAttribute("FaceEmotion", "Idle")
	pcall(function() new.ModelStreamingMode = old.ModelStreamingMode end)
	local oldRoot, root = old:FindFirstChild("HumanoidRootPart"), new:FindFirstChild("HumanoidRootPart")
	if not (oldRoot and root) then new:Destroy() return nil end
	local move = oldRoot.CFrame * root.CFrame:Inverse()
	for _, d in ipairs(new:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CFrame = move * d.CFrame
			d.Anchored = d == root
		elseif d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	new.PrimaryPart = root
	local hum = new:FindFirstChildOfClass("Humanoid")
	if hum then hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end
	return new
end

function M.swap(island)
	local folder = island and island:FindFirstChild("StartCoveActors")
	local models = ReplicatedStorage:FindFirstChild("MarineModels")
	local pirate = folder and folder:FindFirstChild("Pirate_StationKeeper")
	local captive = folder and folder:FindFirstChild("Captive_Prisoner")
	local pSource = models and models:FindFirstChild(M.PIRATE)
	local cSource = models and models:FindFirstChild(M.CAPTIVE)
	if not (pirate and captive and pSource and cSource) or M.isNew(pirate) then return false end
	local grip = pirate:FindFirstChild("RightGrip", true)
	local handle = grip and grip.Part1
	local np, nc = build(pSource, pirate), build(cSource, captive)
	if not (np and nc and handle) then return false end

	-- Автомат убираем, в руку — прежнюю саблю: ею он держит пленного у горла.
	for _, d in ipairs(np:GetDescendants()) do
		if d:IsA("Weld") and d.Name == "RightGrip" then d:Destroy() end
	end
	for _, d in ipairs(np:GetChildren()) do
		if d:IsA("Tool") or d.Name:match("^Marine_") then d:Destroy() end
	end
	local holder = handle
	while holder.Parent ~= pirate do holder = holder.Parent end
	holder.Parent = np
	local weld = Instance.new("Weld")
	weld.Name = "RightGrip"
	weld.Part0, weld.Part1 = np["Right Arm"], handle
	weld.C0 = CFrame.new(0, -0.85, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
	weld.Parent = np["Right Arm"]

	-- Кандалы с цепью не нужны: по сюжету игрок режет верёвки (CaptiveBindings).
	for _, name in ipairs({ "Shackle_L", "Shackle_R" }) do
		local s = nc:FindFirstChild(name)
		if s then s:Destroy() end
	end
	local ropes = Instance.new("Folder")
	ropes.Name = "SceneRopes"
	ropes.Parent = nc

	np.Parent, nc.Parent = folder, folder
	pirate:Destroy()
	captive:Destroy()
	return true
end

return M
