-- Выполнить целиком в Command Bar в режиме редактирования после импорта.
-- Только проверка. Ничего не загружает, не меняет и не публикует.
local server=game:GetService("ServerScriptService")
local storage=game:GetService("ServerStorage")
local textures,missing={},0
for _,module in {"DenDefs","HomeDefs","BusinessDefs"} do
	for name,def in require(server:FindFirstChild(module)) do
		local model=storage:FindFirstChild(name,true)
		if not model then
			warn("Нет модели",name)
			missing+=1
			continue
		end
		local count=0
		for k,path in def.meshTexture do
			local p=model:FindFirstChild(k,true)
			if not p or not p:IsA("MeshPart") then
				warn("Нет MeshPart",name,k)
				missing+=1
				continue
			end
			count+=1
			local appearance=p:FindFirstChildOfClass("SurfaceAppearance")
			local id=appearance and appearance.ColorMap or p.TextureID
			if id=="" then
				warn("Нет текстуры",name,k,path)
				missing+=1
			else
				if textures[path] and textures[path]~=id then warn("Разные ID",path,textures[path],id) end
				textures[path]=id
			end
		end
		print(name,count,"MeshPart",#model:GetDescendants(),"экземпляров в шаблоне")
	end
end
local keys={}
for key in textures do table.insert(keys,key) end
table.sort(keys)
for _,key in keys do print("| "..key.." | "..textures[key].." |") end
print("Общих текстур",#keys,"пропусков",missing)
