-- Список обновляется и при выгрузке острова из стриминга.
local tags=game:GetService("CollectionService")
local player=game:GetService("Players").LocalPlayer
local lights={}
local function add(light) lights[light]=true end
tags:GetInstanceAddedSignal("IslandSiteLight"):Connect(add)
tags:GetInstanceRemovedSignal("IslandSiteLight"):Connect(function(light) lights[light]=nil end)
for _,light in tags:GetTagged("IslandSiteLight") do add(light) end
while task.wait(.5) do
	local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	for light in lights do
		local at=light.Parent
		light.Enabled=root~=nil and at~=nil and (at.WorldPosition-root.Position).Magnitude<=120
	end
end
