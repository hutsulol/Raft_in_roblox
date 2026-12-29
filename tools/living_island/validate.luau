-- Повторно читаем именно пакет для переноса.
local fs,rb,serde=require("@lune/fs"),require("@lune/roblox"),require("@lune/serde")
local dir="assets_out/island/"
local m=rb.deserializeModel(fs.readFile(dir.."FangsAlive.rbxmx"))[1]
assert(m.PrimaryPart==m.Surfaces.Datum and m.Name=="FangsAlive")
local function json(s) return serde.decode("json",s) end
local actors=json(m.Costumes.Value)
local chunks={}
for _,p in m.Navigation:GetChildren() do chunks[tonumber(p.Name)]=p.Value end
local map=json(table.concat(chunks))
assert(#map.starts==11 and #map.rows==214 and #map.heights==214)
local uploads={}
for _,file in json(fs.readFile(dir.."upload.json")) do
	assert(not uploads[file.key] and file.size==#fs.readFile(dir..file.file))
	uploads[file.key]=true
end
local imported,meshes,missing=0,0,0
for _,p in m:GetDescendants() do
	if p:IsA("BasePart") then assert(p.Anchored and p.Size.Magnitude>0) end
	if p.ClassName=="MeshPart" then
		local id=p.MeshContent.Uri
		meshes+=1
		if id=="rbxassetid://0" then
			assert(uploads[p.Name..".glb"],p:GetFullName())
			missing+=1
		else
			assert(id:match("^rbxassetid://%d+$"),p:GetFullName())
			imported+=1
		end
	end
end
for i=1,11 do
	local skin=m.Cast[tostring(i)]
	for key in actors[tostring(i)].parts do
		assert(skin[key].TextureContent.Uri:match("^rbxassetid://%d+$"),key)
	end
end
local total=#m:GetDescendants()+1
print("модель",total,"мешей",meshes,"с ID",imported,"нужно загрузить",missing)
local Pose=require("@lune/luau").load(fs.readFile("src/ReplicatedStorage/LivingPose.lua"),{environment=rb})()
-- Убираем навигацию, добавляем цели, две вспышки на смену не создаются повторно.
local bound=total-#chunks-1+1+6*4+#Pose.props+3+7+11*2
print("верхняя оценка с актёрами, инструментами и репликами",bound)
assert(bound<900)
