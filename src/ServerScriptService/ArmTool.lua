-- Фабрика для серверной выдачи. Меши лежат в ReplicatedStorage.TideArsenal,
-- клиенты ставят их по позе персонажа. Штатный RightGrip здесь не нужен.
local RS = game:GetService("ReplicatedStorage")
local Defs = require(RS:WaitForChild("ArmDefs"))
local Model = require(RS:WaitForChild("ArmModel"))
local ArmTool = {}
local cache = {}

function ArmTool.model(id)
	if not (Defs.ARMS_ENABLED or Defs.studio) or not Defs.byId[id] then return end
	local folder = RS:FindFirstChild("TideArsenal")
	local src = folder and folder:FindFirstChild(id)
	if not src or not src:IsA("Model") then return end
	if not cache[src] then cache[src] = Model.read(src, Defs.byId[id]) end
	return cache[src]
end

function ArmTool.create(id)
	if not ArmTool.model(id) then return nil end
	local d = Defs.byId[id]
	local tool = Instance.new("Tool")
	tool.Name, tool.RequiresHandle, tool.CanBeDropped = d.title, false, false
	tool:SetAttribute("ArmId", id)
	local cfg = Instance.new("Folder")
	cfg.Name, cfg.Parent = "Configs", tool
	for key, n in { Ammo=d.size, MagSize=d.size, ReserveAmmo=d.reserve } do
		local v = Instance.new("IntValue")
		v.Name, v.Value, v.Parent = key, n, cfg
	end
	return tool
end

return ArmTool
