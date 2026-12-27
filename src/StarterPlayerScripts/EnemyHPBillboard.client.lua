-- EnemyHPBillboard.client.lua
-- Разворачивает HP-борды НПС/пиратов (SurfaceGui на партах, тег "EnemyHPBoard") лицом к
-- камере и держит их над головой. SurfaceGui сам масштабируется с расстоянием (как часть
-- мира) — издалека бар не раздувается, в отличие от экранного BillboardGui. Каждый клиент
-- крутит парты под свою камеру локально (сервер их не двигает — они заякорены и косметичны).

local RunService        = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local TAG = "EnemyHPBoard"
local NEAR = 16   -- студов до камеры, ближе которых табличка перестаёт расти на экране
-- исходные размер и плотность. Ключи сильные: слабые собирал бы сборщик мусора, и
-- исходным считался бы уже уменьшенный размер
local base = {}
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(board) base[board] = nil end)

-- ⚠️ ПОСЛЕ плавного хода катеров (BoatRide: PirateBoatSmooth, приоритет First):
-- иначе табличка вставала над НЕсглаженной головой матроса и дрожала
RunService:BindToRenderStep("EnemyHPBoards", Enum.RenderPriority.First.Value + 1, function()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local camPos = cam.CFrame.Position
	for _, board in ipairs(CollectionService:GetTagged(TAG)) do
		if board:IsA("BasePart") and board.Parent then
			local ref = board:FindFirstChild("HeadRef")
			local head = ref and ref.Value
			if head and head.Parent then
				local up = board:GetAttribute("UpStuds") or 2.4
				local pos = head.Position + Vector3.new(0, up, 0)
				-- лицом (Front = -Z) к камере, вертикаль — мировая
				board.CFrame = CFrame.lookAt(pos, camPos, Vector3.yAxis)
				-- вплотную табличка закрывала пол-экрана: ближе NEAR она уменьшается вместе
				-- с расстоянием, то есть на экране больше не растёт
				local k = math.clamp((pos - camPos).Magnitude / NEAR, 0.12, 1)
				local gui = board:FindFirstChildOfClass("SurfaceGui")
				local b = base[board]
				if not b and gui then
					b = { board.Size, gui.PixelsPerStud, 1 }
					base[board] = b
				end
				if b and gui and (math.abs(b[3] - k) > 0.02 or k == 1 and b[3] ~= 1) then
					b[3] = k
					board.Size = Vector3.new(b[1].X * k, b[1].Y * k, b[1].Z)
					gui.PixelsPerStud = b[2] / k
				end
			end
		end
	end
end)
