local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("StarterPackConfig"))
if not Config.Enabled.Lobby then return end

local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
local bar = playerGui:WaitForChild("LobbyMenuBar")
local main = playerGui:WaitForChild("LobbyMainUI")
local Layout = require(RS:WaitForChild("LobbyLayout"))
local Theme = require(RS:WaitForChild("LobbyMenuTheme"))
local offer = require(RS:WaitForChild("StarterPackUI")).mount(Layout.metrics, Theme, function(open)
	playerGui:SetAttribute("StarterOfferOpen", open)
end)

local screens = {
	LobbyLoadingScreen = true, TeleportTransferScreen = true, TeleportIrisOut = true,
	LobbyCreateGui = true, LobbyWaitGui = true, LobbyJoinGui = true,
	ContinuePromptGui = true, NoSaveGui = true,
}
local function refresh()
	local busy = not game:IsLoaded() or not bar.Enabled or not main.Enabled
		or playerGui:GetAttribute("LobbyWindowBusy") or playerGui:GetAttribute("LobbyCutscene")
		or (workspace.CurrentCamera and workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable)
	for _, g in playerGui:GetChildren() do
		if g:IsA("ScreenGui") and g.Enabled then
			local admin = g.Name == "AdminPanelGui" and g:FindFirstChild("Panel")
			if screens[g.Name] or (admin and admin.Visible) then busy = true break end
		end
	end
	offer.setBlocked(busy == true)
end
local function watch(g)
	if not g:IsA("ScreenGui") then return end
	if screens[g.Name] or g == bar or g == main or g.Name == "AdminPanelGui" then
		g:GetPropertyChangedSignal("Enabled"):Connect(refresh)
		if g.Name == "AdminPanelGui" then
			local function panel(child)
				if child.Name == "Panel" then child:GetPropertyChangedSignal("Visible"):Connect(refresh) end
			end
			g.ChildAdded:Connect(panel)
			for _, child in g:GetChildren() do panel(child) end
		end
		refresh()
	end
end
local cameraConnection
local function camera()
	if cameraConnection then cameraConnection:Disconnect() end
	if workspace.CurrentCamera then
		cameraConnection = workspace.CurrentCamera:GetPropertyChangedSignal("CameraType"):Connect(refresh)
	end
	refresh()
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(camera)
playerGui:GetAttributeChangedSignal("LobbyWindowBusy"):Connect(refresh)
playerGui:GetAttributeChangedSignal("LobbyCutscene"):Connect(refresh)
playerGui.ChildAdded:Connect(watch)
playerGui.ChildRemoved:Connect(refresh)
game.Loaded:Connect(refresh)
for _, g in playerGui:GetChildren() do watch(g) end
camera()
