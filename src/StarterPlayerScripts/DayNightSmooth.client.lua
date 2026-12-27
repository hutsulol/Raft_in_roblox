-- Interpolate the replicated gameplay clock on the client. The clock pauses while
-- scrubbing; the server commits the selected time once when the gesture ends.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
if require(ReplicatedStorage:WaitForChild("BuildInfo")).isLobby() then return end
local clock = require(ReplicatedStorage:WaitForChild("OceanClock"))
local slider = require(script.Parent:WaitForChild("OceanTimeSlider"))
local lastSample, anchor
local fullDayStart = clock.secondsAt(8)

RunService:BindToRenderStep("Ocean day and night", Enum.RenderPriority.Camera.Value + 1, function()
    local minute = slider.previewMinute() or Lighting:GetAttribute("ScrubMinute")
    if minute then
        Lighting.ClockTime = minute / 60
        return
    end
    local sample = Lighting:GetAttribute("OceanClockSample")
    if not sample then return end
    if sample ~= lastSample then
        anchor = HttpService:JSONDecode(sample)
        lastSample = sample
    end
    local elapsed = math.clamp(workspace:GetServerTimeNow() - anchor[1], 0, 1)
    local seconds = clock.advance(anchor[2], elapsed, anchor[3]) % clock.duration
    local hour = clock.hourAt(seconds)
    -- Keep the mobile shadow cadence in full daylight. Use a fixed grid so a
    -- delayed network sample can't move the sun back to an earlier shadow step.
    if hour >= 8 and hour < 16 then
        seconds = fullDayStart + math.floor((seconds - fullDayStart) * 4) / 4
        hour = clock.hourAt(seconds)
    end
    Lighting.ClockTime = hour
end)
