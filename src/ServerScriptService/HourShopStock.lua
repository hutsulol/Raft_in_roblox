local RS = game:GetService("ReplicatedStorage")
local D = require(RS:WaitForChild("SurvivorDefs"))
local Find = require(RS:WaitForChild("AssetFind"))
local Names = require(RS:WaitForChild("ItemNamesRu"))
local Pool = require(RS:WaitForChild("RewardRollPool"))
local Config = require(RS:WaitForChild("WeaponUpgradeConfig"))
local Rules = require(script.Parent.HourShopRules)

local Stock = {}
local catalog, pieces, goods = {}, {}, {}
local function add(list, id, name, kind, price, stars, bonus)
	catalog[id] = {id=id, name=name, kind=kind, price=price, stars=stars, bonus=bonus}
	table.insert(list, id)
end

-- Только базовый пак. Покупается право крафта одной детали.
for _, row in {
	{"bunting",120}, {"can_flower",80}, {"deckchair",320}, {"lantern",240},
	{"lifebuoy",160}, {"rug",120}, {"shelf",160}, {"sign",100},
	{"spool_table",240}, {"stool",80}, {"wheel",400},
} do
	local id = "RaftDecor_"..row[1]
	add(pieces, id, Names.lookup(id), "decor", row[2], math.ceil(row[2]/100), "Рецепт навсегда · Крафт → Декор")
end
add(goods, "Stone_Axe", "Каменный топор", "tool", 40, 1, "Рубит деревья")
add(goods, "Paddle", "Весло", "tool", 30, 1, "Помогает управлять плотом")
add(goods, "Log", "Брёвна ×10", "material", 25, 1, "Для стройки и ремонта")
add(goods, "Ammo_case", "Патроны", "ammo", 60, 2, "Полный запас для своего оружия")
for _, w in Pool.ITEMS do
	add(goods, w.name, w.label, "weapon", Config.ById[w.name].basePrice*2, math.ceil(w.stars), "Ещё одно орудие на плот")
end

local templates = {}
local function template(id)
	local t = templates[id]
	if t and t:IsDescendantOf(RS) then return t end
	if t == false then return nil end
	if catalog[id].kind == "weapon" then t = Find.findPrefix(id) else t = Find.find(id) end
	if t and t.Archivable and (t:IsA("BasePart") or t:FindFirstChildWhichIsA("BasePart",true))
		and (catalog[id].kind ~= "tool" or t:IsA("Tool")) then
		templates[id] = t
		return t
	end
	templates[id] = false
	task.delay(10, function() templates[id] = nil end)
end

local function resident(id)
	local m = _G.SurvivorTemplate and _G.SurvivorTemplate(id)
	return m and m.Archivable and m:FindFirstChild("Torso") and m:FindFirstChild("Head")
		and m:FindFirstChild("HumanoidRootPart") and m:FindFirstChild("Right Shoulder",true)
end

function Stock.roll(p, run, seed)
	local decor, personal, shared = {}, {}, {}
	for _, id in pieces do
		if template(id) then table.insert(decor,id) end
	end
	for _, id in goods do
		local kind = catalog[id].kind
		if kind == "weapon" and not (run.found[id] and Config.isUnlocked(p,id)) then continue end
		if kind == "ammo" and not (_G.NeedsReserveAmmo and _G.NeedsReserveAmmo(p)) then continue end
		if template(id) then
			table.insert(personal,id)
			if kind == "tool" or kind == "material" then table.insert(shared,id) end
		end
	end
	return Rules.offers(seed, decor, personal, Rules.pool(D.CATALOG,resident), shared)
end

function Stock.describe(p, profile, id, bought)
	local def = D.CATALOG[id]
	if def then
		local level = profile.residents[id] or 0
		local nextLevel = bought and level or math.min(level+1, 5)
		local bonus = D.forLevel(def, nextLevel).bonuses[1]
		local effect = bonus and ((bonus.key == "farmIncome" and "Ферма" or "Рыба").." "..bonus.value)
			or "Пока без бонуса"
		return {id=id, name=def.name, kind="resident", stars=def.stars, price=Rules.prices[def.stars],
			level=nextLevel, locked=level >= 5 and "Ур. 5" or nil,
			bonus=("Ур. %d · %s · с %d-го дня"):format(nextLevel, effect, D.callDays[def.stars])}
	end
	if not catalog[id] then return end
	local o = table.clone(catalog[id])
	if o.kind == "decor" and (profile.decorPieces[id] or p:GetAttribute("DecorPack_Default")
		or p:GetAttribute("DailyItem_raft_decor_pack")) then o.locked = "Открыто" end
	return o
end

function Stock.room(p, id)
	local o = catalog[id]
	if not o or o.kind == "decor" then return true end
	if not template(id) then return false end
	if o.kind == "ammo" then return _G.RefillReserveAmmo and _G.NeedsReserveAmmo(p) end
	if o.kind == "material" then return _G.GetInventoryCapacity(p,id) >= 10 end
	return _G.HasFreeToolSlot(p) and p:FindFirstChildOfClass("Backpack") ~= nil
end

function Stock.give(p, id)
	local o = catalog[id]
	if not o or not Stock.room(p,id) then return false end
	if o.kind == "ammo" then
		_G.RefillReserveAmmo(p)
	elseif o.kind == "material" then
		return _G.AddResourceToInventory(p, id, 10) == 10
	else
		local tool
		if o.kind == "weapon" then
			tool = _G.MakeRewardWeapon(id)
		else
			tool = template(id):Clone()
			for _, d in tool:GetDescendants() do
				if d:IsA("BaseScript") and d:GetAttribute("TransferEnabled") ~= nil then
					d.Enabled = d:GetAttribute("TransferEnabled") ~= false
				end
			end
		end
		if not tool then return false end
		tool.Parent = p:FindFirstChildOfClass("Backpack")
		if _G.SendInventory then pcall(_G.SendInventory,p) end
	end
	return true
end

return Stock
