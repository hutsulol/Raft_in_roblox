--[[
	БОЛЬШОЙ РЮКЗАК СТАРТОВОГО НАБОРА. Купил набор — на плоту на месте обычного рюкзака
	сразу стоит большой (ReplicatedStorage.BigBackpack) и остаётся там навсегда.
	Обычный под ним становится невидимым, но кнопка «Подобрать» на нём живёт: другу
	без набора всё равно нужно взять свой крюк. В сейв плота модель не идёт (NoSave),
	покупка хранится в чеке и возвращает её при каждом входе.
]]
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RaftShake = require(RS:WaitForChild("RaftShake"))
local NAME, OLD = "BigBackpack", "BackPack"
local OWNED = "StarterPackOwned"

local function bought()
	for _, p in Players:GetPlayers() do
		if p:GetAttribute(OWNED) then return true end
	end
	return false
end

local function place()
	local template = RS:FindFirstChild(NAME)
	local raft = workspace:FindFirstChild("Raft")
	local primary = raft and raft.PrimaryPart
	local old = raft and raft:FindFirstChild(OLD)
	local body = old and (old:FindFirstChild(OLD) or old:FindFirstChildWhichIsA("MeshPart"))
	if not (template and primary and body) or raft:FindFirstChild(NAME) then return end

	-- низ старого рюкзака — это палуба; лицом в ту же сторону, по вертикали мира
	local s, cf = body.Size, body.CFrame
	local half = (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
	local _, yaw = primary.CFrame:ToEulerAnglesYXZ()
	yaw = primary:GetAttribute("RestYaw") or yaw
	local model = template:Clone()
	model:SetAttribute("NoSave", true)
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.Massless = true, true
			d.CanCollide, d.CanTouch, d.CanQuery = false, false, false
			table.insert(parts, d)
		end
	end
	model:PivotTo(CFrame.new(cf.Position - Vector3.new(0, half, 0)) * CFrame.Angles(0, yaw + math.rad(template:GetAttribute("Turn") or 0), 0))

	local lin, ang = primary.AssemblyLinearVelocity, primary.AssemblyAngularVelocity
	model.Parent = raft
	for _, p in parts do
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1, w.Parent = p, primary, p
	end
	for _, p in parts do p.Anchored = false end
	primary.AssemblyLinearVelocity, primary.AssemblyAngularVelocity = lin, ang
	RaftShake.notify()
	for _, d in old:GetDescendants() do
		if d:IsA("MeshPart") then d.Transparency = 1 end
	end
	print("[Рюкзак] большой рюкзак набора стоит на плоту")
end

-- плот пересобирают после гибели и загрузки сейва, поэтому проверяем постоянно
while true do
	if bought() then
		local ok, err = pcall(place)
		if not ok then warn("[Рюкзак] " .. tostring(err)) end
	end
	task.wait(1)
end
