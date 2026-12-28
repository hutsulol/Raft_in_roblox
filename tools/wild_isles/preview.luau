local fs, r, luau = require("@lune/fs"), require("@lune/roblox"), require("@lune/luau")
local dir = assert(require("@lune/process").args[1])
local set = require("./catalog")
local gallery = dir.."/"..set.preview..".rbxl"
local game = r.deserializePlace(fs.readFile(dir.."/"..set.file))
local server = game.ServerScriptService
assert(not server:FindFirstChild(set.preview))
if fs.isFile(gallery) then
    local prev=r.deserializePlace(fs.readFile(gallery))
    assert(prev.ServerScriptService:FindFirstChild(set.preview),"Choose a fresh destination")
end
-- Only the demo has an automatic tour.
local demo=r.Instance.new("Script")
demo.Name=set.preview
demo.Source=fs.readFile("tools/wild_isles/Preview.server.lua")
demo:SetAttribute("PirateCoasts",set.pirate)
luau.compile(demo.Source)
demo.Parent=server
fs.writeFile(gallery,r.serializePlace(game))
local galleryCheck=r.deserializePlace(fs.readFile(gallery))
assert(galleryCheck.ServerScriptService[set.preview].Source==demo.Source)
for _,id in set.ids do
    assert(galleryCheck.ReplicatedStorage:FindFirstChild(id.."Isle_SCENE"))
end
print("Preview OK")
