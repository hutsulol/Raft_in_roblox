local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("StarterPackConfig"))
if not Config.Enabled.Ocean or require(RS:WaitForChild("BuildInfo")).isLobby() then return end

-- Справа уже есть управление. Слева оставляем снизу место для стика.
local player = game:GetService("Players").LocalPlayer
local hud = player:WaitForChild("PlayerGui")
local Theme = require(RS:WaitForChild("UITheme"))
local Dock = require(RS:WaitForChild("HudDock"))
local ocean = Theme.colors("Ocean")
local title = Font.fromEnum(Theme.FONT_TITLE)
local offer = require(RS:WaitForChild("StarterPackUI")).mount(function(size)
	return {left = true, pad = 0, navTop = size.Y - 82}
end, {
	panelTop = ocean.bottom, panelBottom = ocean.frame, card = ocean.frame, cardEdge = ocean.slot,
	night = Color3.fromHex("10243b"), white = Color3.new(1,1,1), secondary = Color3.fromHex("d9efff"),
	headingFont = title, numberFont = title, bodyFont = Font.fromEnum(Theme.FONT_BODY),
	action = ColorSequence.new(Theme.PriceOk, Color3.fromHex("17893d")),
	inactive = ColorSequence.new(ocean.frame, Color3.fromHex("26384c")),
}, function(open)
	hud:SetAttribute("StarterOfferOpen", open)
end)

while not player:GetAttribute("StarterPackOwned") do
	local camera = workspace.CurrentCamera
	offer.setBlocked(not game:IsLoaded() or not player:GetAttribute("RaftSaveApplied")
		or player:GetAttribute("InCutscene") or hud:GetAttribute("RewardRevealBusy")
		or Dock.dialogueTop() ~= nil or not camera or camera.CameraType == Enum.CameraType.Scriptable)
	task.wait(.25)
end
