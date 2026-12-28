local Http = game:GetService("HttpService")
local Rules = require(script.Parent.WorkerRules)
local Sites = {all = {}}

function Sites.register(model, island, kind, owner, savedId, rate, post)
	if not island then return end
	local id = type(savedId) == "string" and #savedId <= 64 and savedId:match("^[%w%-]+$") or nil
	if not id or Sites.all[id] then id = Http:GenerateGUID(false) end
	if not post then
		model:SetAttribute("WorkerSite", id)
		model:SetAttribute("WorkerOwner", owner)
	end
	local site = {id = id, kind = kind, model = model, island = island, owner = owner, rate = rate, jobs = {},
		post = post, cap = post and 1 or nil}
	Sites.all[id] = site
	local function remove()
		if Sites.all[id] == site then Sites.all[id] = nil end
	end
	model.Destroying:Once(remove)
	if island ~= model then island.Destroying:Once(remove) end
	return site
end

function Sites.live(site)
	return site and site.model.Parent == workspace and site.island.Parent == workspace
end

-- У маяка базовая выплата у каждого своя. Доля рабочего приходит только его хозяину.
function Sites.apply(player, model, money, oil)
	local site = Sites.all[model:GetAttribute("WorkerSite")]
	if not Sites.live(site) or site.model ~= model then return money, oil end
	local coins, ml = Rules.bonus(site, player.UserId)
	return money * (1 + coins / 100), oil * (1 + ml / 100)
end

return Sites
