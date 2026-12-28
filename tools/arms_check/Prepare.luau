-- Один раз в Command Bar в режиме редактирования. Размеры и оси сняты с
-- TideArsenal_v1 через tools/arms/render.py. Исходники остаются в ServerStorage.
local RS = game:GetService("ReplicatedStorage")
local imports = assert(game.ServerStorage:FindFirstChild("ArmImports"),"Нужна папка ServerStorage.ArmImports")
assert(game:GetService("RunService"):IsStudio() and not game:GetService("RunService"):IsRunning(),"Только режим редактирования")
local data = game:GetService("HttpService"):JSONDecode([[{
	"PM":[[0,-0.15461,-0.26695],[0.27661,0.99365,1.59137],{"Muzzle":[0,0.27972,-1.0656],"Eject":[0.11655,0.32634,-0.2442],"Palm":[0,-0.24864,0.1258],"Magazine":[0,-0.6068,0.259],"Slide":[0,0.2664,0],"Hammer":[0,0.1924,0.4292]}],
	"Orel":[[0,-0.09343,-0.39609],[0.26418,1.18143,1.84519],{"Muzzle":[0,0.30303,-1.3172],"Eject":[0.12432,0.34965,-0.1406],"Palm":[0,-0.26418,0.1258],"Magazine":[0,-0.6586,0.259],"Slide":[0,0.2812,0],"Hammer":[0,0.1776,0.4588]}],
	"Piton":[[0,-0.14526,-0.5735],[0.22644,1.17851,2.0942],{"Muzzle":[0,0.222,-1.6206],"Eject":[0,0.1258,0.037],"Palm":[0,-0.333,0.222],"Cylinder":[0,0.1258,-0.222],"Hammer":[0,0.222,0.2072]}],
	"Uzi":[[0,-0.02405,-0.12891],[0.26344,1.0397,3.15802],{"Muzzle":[0,0.1628,-1.7094],"Eject":[0.111,0.2072,-0.148],"Palm":[0,-0.2664,0.0222],"Grip2":[0,0.0148,-0.814],"Magazine":[0,-0.518,0],"Bolt":[0,0.2072,-0.296]}],
	"PPSh":[[0,-0.03713,-0.50015],[0.21277,0.82286,3.0797],{"Muzzle":[0,0.16422,-2.0332],"Eject":[0,0.25704,-0.612],"Palm":[0,-0.09996,0.0408],"Grip2":[0,-0.2856,-0.7956],"Magazine":[0,0,-0.7956],"Bolt":[0,0.1904,-0.34]}],
	"AK":[[0,0.0082,-0.47632],[0.24371,0.92689,3.14096],{"Muzzle":[0,0.13709,-2.0468],"Eject":[0.09901,0.21325,-0.2992],"Palm":[0,-0.24371,0.068],"Grip2":[0,0.03808,-0.952],"Magazine":[0,0,-0.476],"Bolt":[0,0.1904,-0.204]}],
	"M4":[[0,0.05394,-0.58072],[0.2618,1.03193,3.01104],{"Muzzle":[0,0.1496,-2.0876],"Eject":[0.09724,0.19448,-0.3672],"Palm":[0,-0.25432,0.0816],"Grip2":[0,0.02244,-0.986],"Magazine":[0,-0.136,-0.4624],"Bolt":[0,0.1904,-0.204]}],
	"Rem":[[0,-0.02829,-0.75093],[0.23457,0.7301,3.26902],{"Muzzle":[0,0.22086,-2.3868],"Eject":[0.10662,0.18278,-0.612],"Palm":[0,-0.09139,0.068],"Grip2":[0,0,-1.4008],"Pump":[0,0.0476,-1.292],"Bolt":[0,0.1632,-0.612],"Shell":[0,0,-0.748]}],
	"SVD":[[0.00479,0.1173,-0.95233],[0.25364,1.0166,4.06574],{"Muzzle":[0,0.14076,-2.9852],"Eject":[0.10166,0.22678,-0.3672],"Palm":[0,-0.18768,0.0408],"Grip2":[0,0,-1.19],"Magazine":[0,0,-0.4964],"Bolt":[0,0.1972,-0.272]}],
	"PKM":[[0,-0.10841,-0.83198],[0.85444,1.17913,3.94739],{"Muzzle":[0,0.1496,-2.8084],"Eject":[-0.0952,0.068,-0.408],"Palm":[0,-0.2312,0.136],"Grip2":[0,-0.204,-0.68],"Cover":[0,0.1632,-0.884],"Magazine":[0,-0.0408,-0.544],"Bolt":[0,0.068,-0.136]}],
	"RPG":[[0,0.07877,0.79186],[0.44423,0.97044,3.00628],{"Muzzle":[0,0.204,-0.714],"Palm":[0,-0.204,0.068],"Grip2":[0,-0.136,0.3944],"Rocket":[0,0.204,-0.7072]}]
}]])
local folder = RS:FindFirstChild("TideArsenal") or Instance.new("Folder")
folder.Name,folder.Parent = "TideArsenal",RS
local function vec(t) return Vector3.new(table.unpack(t)) end
for id,rec in data do
	local ok,reason = pcall(function()
		assert(not folder:FindFirstChild(id),"Уже есть в TideArsenal, пропускаю")
		local m = assert(imports:FindFirstChild(id),"Нет импорта"):Clone()
		local body = assert(m:FindFirstChild("Body",true),"Нет Body")
		local size = vec(rec[2])
		m:ScaleTo(m:GetScale()*size.Z/body.Size.Z)
		assert((body.Size-size).Magnitude<.04,"Проверьте оси импорта и размеры Body")
		m.PrimaryPart = body
		body.PivotOffset = CFrame.new(-vec(rec[1]))
		for _,p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
			end
		end
		for key,point in rec[3] do
			local p = m:FindFirstChild(key,true)
			if key=="Palm" or key=="Grip2" or key=="Muzzle" or key=="Eject" then
				if p then p.Name = "Export_"..key end
				local a = Instance.new("Attachment")
				a.Name,a.Position,a.Parent = key,body.PivotOffset*vec(point),body
			else
				assert(p and p:IsA("BasePart"),"Требуется отдельный MeshPart "..key)
				p.PivotOffset = p.CFrame:ToObjectSpace(body:GetPivot()*CFrame.new(vec(point)))
			end
		end
		m.Parent=folder
	end)
	if ok then print("[Arms] Импорт "..id) else warn("[Arms] "..id.." "..tostring(reason)) end
end
