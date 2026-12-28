--------------------------------------------------------------------
-- DaysRecordTag.client.lua (лобби)
-- Табличка над головой: иконка + число дней, которые игрок продержался
-- в лучшем заходе. Висит у ВСЕХ игроков в лобби, включая своего.
--
-- Откуда число: атрибут игрока Config.DAYS_RECORD_ATTR. Его ставит
-- сервер (в лобби — WeaponUpgradeService при загрузке, в океане —
-- DaysRecord.server.lua в момент наступления нового дня). Атрибуты
-- игрока реплицируются всем клиентам, поэтому чужие рекорды видно без
-- единого ремоута.
--
-- ⚠️ ТАБЛИЧКА ЖИВЁТ НА ГОЛОВЕ, А ГОЛОВА МЕНЯЕТСЯ.
-- Персонаж пересоздаётся при каждом респавне, и BillboardGui, повешенный
-- один раз, исчезает вместе со старой моделью. Поэтому вешаем на
-- CharacterAdded и не забываем про уже заспавненных к моменту старта.
--
-- ⚠️ СЧЁТЧИК ВИСИТ ВСЕГДА, В ТОМ ЧИСЛЕ С НУЛЁМ.
-- Сначала я прятал табличку при нулевом рекорде — и над головой не было
-- ничего у всех, кто ещё не выживал ни дня. Показываем всегда: ноль это
-- честное начало отсчёта, а не пустое место.
--------------------------------------------------------------------

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))

local ATTR = Config.DAYS_RECORD_ATTR
local ICON = Config.DAYS_RECORD_ICON

--[[ ⚠️ РАЗМЕР ЕДЕТ ЗА РАССТОЯНИЕМ, И ЭТО ТРЕТЬЯ ПОПЫТКА. ПРОЧТИ, ПРЕЖДЕ ЧЕМ МЕНЯТЬ.
     • Размер в СТУДАХ (fromScale) — табличка живёт в мире и вдали превращается
       в точку. Отвергнуто.
     • Размер в ПИКСЕЛЯХ намертво — Roblox держит постоянный размер на экране, и
       это выглядит правильно только вблизи: стоит отвести камеру, как фигура
       мельчает, а табличка остаётся прежней и начинает казаться огромной. Именно
       на это и пожаловались: «раньше размер был статичен, а сейчас увеличивается
       при отдалении» — на экране она не растёт, но растёт ОТНОСИТЕЛЬНО всего.
     • Сейчас: пиксели, но с поправкой на расстояние до камеры. На REF_DIST
       табличка в полный размер, дальше плавно ужимается до MIN_K и не меньше —
       то есть держится в тех же пропорциях к фигуре и не вырождается в точку.
     ⚠️ Сползания, из-за которого пересчёт когда-то выкинули, больше нет:
     положение задаёт StudsOffsetWorldSpace (мировые студы), оно от размера
     таблички не зависит. Не возвращай сюда ExtentsOffset — вот он как раз
     считается В ДОЛЯХ РАЗМЕРА, и от него табличка и ползла вниз. ]]
local TAG_PX_H      = 48         -- высота строки на экране, px (на REF_DIST)
local TAG_PX_W      = 260        -- ширина поля (лишнее прозрачно, пара по центру)
local HEAD_OFFSET   = 2.9        -- студов над головой (над ником)
local MAX_DISTANCE  = 50         -- студов: дальше табличка не видна
local REF_DIST      = 16         -- студов: тут табличка в полный размер
local MIN_K         = 0.4        -- меньше не ужимаем, иначе не прочитать

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local function fmtNum(n)
	local s, out, count = tostring(math.floor(n)), "", 0
	for i = #s, 1, -1 do
		out = s:sub(i, i) .. out
		count += 1
		if count % 3 == 0 and i > 1 then out = " " .. out end
	end
	return out
end

local NUNITO = Font.fromEnum(Enum.Font.Nunito).Family
local FONT_NUM = Font.new(NUNITO, Enum.FontWeight.ExtraBold, Enum.FontStyle.Italic)

-- живые таблички: один общий RenderStepped на всех, а не по связи на игрока
local tags = {}

-- размер под расстояние: всё, что задано в пикселях, множим на один коэффициент
local function applyScale(t, k)
	local h = TAG_PX_H * k
	t.bill.Size    = UDim2.fromOffset(TAG_PX_W * k, h)
	t.icon.Size    = UDim2.fromOffset(h, h)
	t.num.Size     = UDim2.fromOffset(0, h)
	t.num.TextSize = math.max(8, math.floor(h * 0.92))
	t.ink.Thickness = math.max(1, 2 * k)
	t.layout.Padding = UDim.new(0, math.max(0, math.floor(2 * k)))
	t.k = k
end

RunService.RenderStepped:Connect(function()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local camPos = cam.CFrame.Position
	for i = #tags, 1, -1 do
		local t = tags[i]
		if not (t.bill.Parent and t.head.Parent) then
			table.remove(tags, i)
		else
			local d = (t.head.Position - camPos).Magnitude
			local k = math.clamp(REF_DIST / math.max(d, 1), MIN_K, 1)
			-- дрожание по сотым не переписываем: свойства гуя недёшевы
			if math.abs(k - (t.k or 0)) > 0.01 then applyScale(t, k) end
		end
	end
end)

local function recordOf(player)
	return math.max(0, math.floor(tonumber(player:GetAttribute(ATTR)) or 0))
end

-- собрать табличку на голове персонажа
local function attach(player, character)
	local head = character:FindFirstChild("Head") or character:WaitForChild("Head", 10)
	if not head then return end

	local old = head:FindFirstChild("DaysRecordTag")
	if old then old:Destroy() end

	local bill = Instance.new("BillboardGui")
	bill.Name = "DaysRecordTag"
	bill.Size = UDim2.fromOffset(TAG_PX_W, TAG_PX_H)
	bill.StudsOffsetWorldSpace = Vector3.new(0, HEAD_OFFSET, 0)
	bill.AlwaysOnTop = true
	bill.LightInfluence = 0
	bill.MaxDistance = MAX_DISTANCE
	bill.ResetOnSpawn = false
	bill.Parent = head

	-- строка: иконка, затем число (иконка перед цифрой, как просили)
	local row = Instance.new("Frame")
	row.Size = UDim2.fromScale(1, 1)
	row.BackgroundTransparency = 1
	row.Parent = bill

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2) -- вплотную: между иконкой и цифрой не место
	layout.Parent = row

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.LayoutOrder = 1
	icon.BackgroundTransparency = 1
	icon.Image = ICON
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Size = UDim2.fromOffset(TAG_PX_H, TAG_PX_H)
	icon.Parent = row

	local num = Instance.new("TextLabel")
	num.Name = "Value"
	num.LayoutOrder = 2
	num.BackgroundTransparency = 1
	num.FontFace = FONT_NUM
	num.TextColor3 = WHITE
	num.Text = "0"
	--[[ ⚠️ ШИРИНА ПО ТЕКСТУ, КЕГЛЬ ЗАДАН ЯВНО.
	     Широкая рамка с текстом по центру оставляла дыру между иконкой и
	     цифрой: место занимала рамка, а цифра стояла посреди неё. AutomaticSize
	     даёт рамку ровно по цифре, и пара встаёт вплотную и по центру.
	     TextScaled тут не нужен и вреден: размер таблички постоянный, а вместе
	     с AutomaticSize он ещё и схлопывает надпись в ничто. ]]
	num.TextSize = math.floor(TAG_PX_H * 0.92)
	num.AutomaticSize = Enum.AutomaticSize.X
	num.Size = UDim2.fromOffset(0, TAG_PX_H)
	num.Parent = row

	local ink = Instance.new("UIStroke")
	ink.Thickness = 2
	ink.Color = BLACK
	ink.Parent = num

	local function refresh()
		num.Text = fmtNum(recordOf(player))
	end

	refresh()
	-- рекорд может обновиться прямо в лобби, если игрок вернулся из океана
	-- в тот же сервер: сервер перечитает базу и переставит атрибут
	local conn = player:GetAttributeChangedSignal(ATTR):Connect(refresh)
	bill.Destroying:Connect(function() conn:Disconnect() end)

	-- в реестр: дальше размером занимается общий цикл выше
	local entry = { bill = bill, head = head, icon = icon, num = num, ink = ink, layout = layout }
	applyScale(entry, 1)
	table.insert(tags, entry)
end

local function watch(player)
	if player.Character then
		task.spawn(attach, player, player.Character)
	end
	player.CharacterAdded:Connect(function(character)
		task.spawn(attach, player, character)
	end)
end

for _, player in ipairs(Players:GetPlayers()) do
	watch(player)
end
Players.PlayerAdded:Connect(watch)

print("[DaysRecordTag] таблички рекордов включены")
