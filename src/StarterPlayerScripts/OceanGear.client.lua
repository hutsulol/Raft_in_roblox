local player=game:GetService("Players").LocalPlayer
local run=game:GetService("RunService")
local rs=game:GetService("ReplicatedStorage")
local gear=rs:WaitForChild("OceanGear")
local remote=gear:WaitForChild("Trade")
local gui=Instance.new("ScreenGui")
gui.Name="OceanActions"
gui.ResetOnSpawn=false
gui.Parent=player:WaitForChild("PlayerGui")
remote.OnClientEvent:Connect(function(tag,text)
    if tag=="Notice" then
        pcall(function() game:GetService("StarterGui"):SetCore("SendNotification",{Title="Плот",Text=text,Duration=2}) end)
    end
end)
task.spawn(function()
    -- Load the artwork before the backpack reveal. No separate viewport model.
    local icon = rs:WaitForChild("PlasticHook").TextureId
    game:GetService("ContentProvider"):PreloadAsync({icon})
end)
local mill=workspace:WaitForChild("Raft"):WaitForChild("TideMill")
while not mill.PrimaryPart do task.wait() end
local function weld(name) return mill:WaitForChild(name):WaitForChild("Mount") end
local ram,drive,door=weld("Ram"),weld("Drive"),weld("Shutter")
local a,b,c=ram.C0,drive.C0,door.C0
local origin=mill:GetAttribute("DeckPose")
-- Hopper dimensions in the source mesh. Its rim sits lower than the frame guides.
local binY=mill.Hopper.Size.Y/3.789
local binZ=mill.Hopper.Size.Z/4.0995
-- Pin the bottom axle to the hopper even while the deck pitches.
local hinge=CFrame.new(0,(1.382-1.87325)*binY,(1.674-1.626381)*binZ)
local closedPin=c*hinge
local leaf=hinge:Inverse()
local faceY=a.Y-origin.Y-mill.Ram.Size.Y*.5
local stroke=faceY-2.757*binY

require(gear.CoinDrop).attach(mill,gui,remote)
task.spawn(function() require(gear.Handling)(gui,remote) end)
task.spawn(function() require(gear.PressArt)(mill) end)
local function smooth(t)
    t=math.clamp(t,0,1)
    return t*t*(3-2*t)
end
local clay=require(gear:WaitForChild("ClayPress"))
task.spawn(function() require(gear:WaitForChild("BrickArt")).start() end)
local anim=false
run.RenderStepped:Connect(function()
    local t=workspace:GetServerTimeNow()-(mill:GetAttribute("Started") or -100)
    local pressing=mill:GetAttribute("PressingClay")
    if t<0 or t>(if pressing then clay.duration else 2.8) then
        if anim then ram.C0=a drive.C0=b door.C0=c anim=false end
        return
    end
    anim=true
    if pressing then
        local s,turn,open=clay.motion(t)
        ram.C0=a*CFrame.new(0,-s*stroke,0)
        drive.C0=b*CFrame.Angles(math.pi*2*turn,0,0)
        door.C0=closedPin*CFrame.Angles(math.rad(105*open),0,0)*leaf
        return
    end
    local s=smooth((t-.34)/.75)-smooth((t-1.24)/.76)
    local closeAt=mill:GetAttribute("CloseAfter") or 2.53
    local open=smooth((t-1.09)/.30)-smooth((t-closeAt)/.25)
    local settle=5*(smooth((t-1.24)/.15)-smooth((t-1.39)/.10))
    ram.C0=a*CFrame.new(0,-s*stroke,0)
    drive.C0=b*CFrame.Angles(math.pi*2*smooth(t/2.1),0,0)
    door.C0=closedPin*CFrame.Angles(math.rad(105*open+settle),0,0)*leaf
end)
