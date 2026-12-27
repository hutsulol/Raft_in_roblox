local print, warn = (function() local RS = game:GetService("RunService") if RS:IsServer() then return print, warn end local P, W, Pl = print, warn, game:GetService("Players") local function ok() local p = Pl.LocalPlayer return p ~= nil and p:GetAttribute("DevLogs") == true end return function(...) if ok() then P(...) end end, function(...) if ok() then W(...) end end end)() -- DevLogs: клиентские логи видят только админы (флаг ставит DevLogFlag.server)
--[[
	ПОДСКАЗКА И ЭКРАН ТОПЛИВНОГО БАКА.

	На детали Oil_screen лежит готовый SurfaceGui с каплей и цифрой.
	Цифра показывает, сколько ЛИТРОВ сейчас в баке (атрибут OilStored на модели бака).

	Текст ПОДГОНЯЕТСЯ ПОД ЭКРАН сам: TextScaled растягивает надпись по рамке, и
	«50» занимает столько же места, сколько «12.4», — вручную подбирать размер под
	каждое значение не нужно.

	Считает клиент: цифра — производная от атрибута, который и так реплицируется.
	Гонять по сети ещё и текст десять раз в секунду во время залива незачем.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local player = game:GetService("Players").LocalPlayer

local OilCanister = require(ReplicatedStorage:WaitForChild("OilCanister"))
local Aim = require(ReplicatedStorage:WaitForChild("InteractionAim"))
local GamepadInput = require(ReplicatedStorage:WaitForChild("GamepadInput"))

local function findLabel(tank)
	local screen = OilCanister.findTankPart(tank, OilCanister.TANK_SCREEN)
	if not screen then return nil end
	local gui = screen:FindFirstChildWhichIsA("SurfaceGui")
	return gui and gui:FindFirstChildWhichIsA("TextLabel", true) or nil
end

-- На старом плоту можно целиться в любую деталь бака, в том числе воронку.
-- На новой палубе OilTank — папка, а заправляет только Motor, не весь пресс.
local prompt, target, tapPoint
local function bindPrompt(inst)
	prompt = inst
	prompt.Enabled = false
	target = prompt.Parent
	local node = target
	while node and node ~= workspace do
		if table.find(OilCanister.TANK_NAMES, node.Name) then
			target = node
			break
		end
		node = node.Parent
	end
end

local tag = OilCanister.TANK_PROMPT_TAG
CollectionService:GetInstanceAddedSignal(tag):Connect(bindPrompt)
CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
	if inst == prompt then prompt, target, tapPoint = nil, nil, nil end
end)
for _, inst in ipairs(CollectionService:GetTagged(tag)) do bindPrompt(inst) end

-- Тап выбирает цель. Удержание самой кнопки подсказки не меняет точку в мире.
UserInputService.TouchTapInWorld:Connect(function(point, processed)
	if not processed then tapPoint = point end
end)

local function aimedAction()
	local camera = workspace.CurrentCamera
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local port = prompt.Parent
	if not camera or not root or not port then return nil end
	if (root.Position - port.Position).Magnitude > prompt.MaxActivationDistance then return nil end

	local tool = char:FindFirstChildOfClass("Tool")
	local flame = tool and tool.Name == "Flamethrower"
	-- У старой бочки сохраняем подсказку для пустых рук.
	local hint = not tool and target:IsA("Model")
	if not hint and not flame and not OilCanister.isCanister(tool) then return nil end

	local point
	if UserInputService:GetLastInputType() == Enum.UserInputType.Touch then
		point = tapPoint
	else
		point = Aim.point(camera, UserInputService, GamepadInput.active())
	end
	if not point then return nil end
	local hit = Aim.firstHit(workspace, camera, point, char)
	if not Aim.hitsTarget(hit, target, workspace) then return nil end
	if hint then return "Возьми в руки канистру или огнемёт" end
	return flame and "Заправить огнемёт" or OilCanister.TANK_PROMPT
end

RunService.RenderStepped:Connect(function()
	if not prompt then return end
	local action = aimedAction()
	if not action then tapPoint = nil end
	if action and prompt.ActionText ~= action then prompt.ActionText = action end
	local enabled = action ~= nil
	if prompt.Enabled ~= enabled then prompt.Enabled = enabled end
end)

task.spawn(function()
	local tank, label
	for _ = 1, 60 do
		tank = OilCanister.findTank(workspace)
		if tank and tank:IsA("Folder") then return end
		label = tank and findLabel(tank)
		if label then break end
		task.wait(1)
	end
	if not label then
		warn("[Бак] не нашёл TextLabel в SurfaceGui на " .. OilCanister.TANK_SCREEN[1])
		return
	end

	-- Надпись сама ужимается под рамку, длина значения роли не играет.
	label.TextScaled = true
	label.RichText = false

	local function redraw()
		label.Text = OilCanister.formatLitres(OilCanister.tankStored(tank))
	end

	tank:GetAttributeChangedSignal(OilCanister.TANK_ATTR):Connect(redraw)
	redraw()
end)
