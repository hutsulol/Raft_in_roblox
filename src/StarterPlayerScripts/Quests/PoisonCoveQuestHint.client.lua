-- The tracker toggles actual scene targets, never a quest-description popup.
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local enabled, active, targetName = false, false, "Pirate_StationKeeper"
local highlight = Instance.new("Highlight")
highlight.Name = "PoisonCoveQuestHint"
highlight.FillColor = Color3.fromRGB(70, 235, 90)
highlight.OutlineColor = highlight.FillColor
highlight.FillTransparency = 0.8
highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
highlight.Enabled = false
highlight.Parent = workspace

_G.PoisonCoveHintSetEnabled = function(on)
	enabled = on == true and active
	highlight.Enabled = enabled and highlight.Adornee ~= nil
end
_G.PoisonCoveHintEnabled = function() return enabled end

local event = RS:WaitForChild("QuestState")
event.OnClientEvent:Connect(function(action, payload)
	if action ~= "state" or type(payload) ~= "table" then return end
	active = false
	for _, q in ipairs(payload.quests or {}) do
		if q.id == "poisoncove_pirate" and q.tracked and not q.completed and not q.rewardPending then
			active = true
			for _, obj in ipairs(q.objectives or {}) do
				if (obj.progress or 0) < (obj.goal or 1) then
					targetName = obj.eventType == "freed:CoveCaptive" and "Captive_Prisoner" or "Pirate_StationKeeper"
					break
				end
			end
		end
	end
	if not active then _G.PoisonCoveHintSetEnabled(false) end
end)
local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed < 0.2 then return end
	elapsed = 0
	local island = workspace:FindFirstChild("StartIsle_SCENE")
	local actors = island and island:FindFirstChild("StartCoveActors")
	highlight.Adornee = actors and actors:FindFirstChild(targetName)
	highlight.Enabled = enabled and highlight.Adornee ~= nil
end)
event:FireServer("getState")
