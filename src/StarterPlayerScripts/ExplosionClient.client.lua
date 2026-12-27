-- ExplosionClient — LocalScript (StarterPlayer.StarterPlayerScripts)
-- Проигрывает взрыв, горение и затопление подбитого катера локально по командам
-- сервера (BoatWreck / тестовый ExplosionServer).
-- Заранее подгружает все текстуры и звуки, чтобы первый взрыв не был пустым.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")

local ExplosionVFX = require(ReplicatedStorage:WaitForChild("ExplosionVFX"))
local playEvent = ReplicatedStorage:WaitForChild("ExplosionPlay") :: RemoteEvent
local burnEvent = ReplicatedStorage:WaitForChild("ExplosionBurn") :: RemoteEvent

task.spawn(function()
	local assets = {}
	local function add(id: string)
		local d = Instance.new("Decal")
		d.Texture = id
		table.insert(assets, d)
	end
	for _, value in ExplosionVFX.Textures do
		if typeof(value) == "table" then
			for _, id in value do
				add(id)
			end
		else
			add(value)
		end
	end
	for _, id in ExplosionVFX.Sounds do
		local s = Instance.new("Sound")
		s.SoundId = id
		table.insert(assets, s)
	end
	ContentProvider:PreloadAsync(assets)
end)

playEvent.OnClientEvent:Connect(function(position: Vector3, size: number, sourceModel: Instance?, blownPart: BasePart?)
	ExplosionVFX.Play(position, size, sourceModel, blownPart)
end)

-- serverSinks = true: катер топит сервер (в игре), клиент только жжёт и озвучивает;
-- false: тестовый режим — клиент сам кренит и топит модель.
burnEvent.OnClientEvent:Connect(
	function(model: Model, points: { Vector3 }, size: number, sinkDelay: number, sinkTime: number, serverSinks: boolean?)
		if not model or not model.Parent then
			return
		end
		ExplosionVFX.Burn(model, points, sinkDelay + sinkTime, size)
		if serverSinks then
			-- катер тонет (sinkTime > 0) — звук затопления; станция стоит — без него
			if sinkTime > 0 then
				ExplosionVFX.SinkSound(model, sinkDelay, sinkTime)
			end
		else
			ExplosionVFX.Sink(model, sinkDelay, sinkTime)
		end
	end
)
