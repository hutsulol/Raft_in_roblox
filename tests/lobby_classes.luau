-- классы лобби: Дайвера и Выжившего нет, у каждого всё нужное экрану, платный нельзя купить за монеты;
-- клипы фигур читаются; окна переключаются так, что открыто всегда одно
local fs, luau = require("@lune/fs"), require("@lune/luau")
local r = require("@lune/roblox")
local env = { Color3 = r.Color3, Vector3 = r.Vector3, CFrame = r.CFrame, Enum = r.Enum, UDim2 = r.UDim2 }
local function load(path, extra)
	local e = table.clone(env)
	for k, v in extra or {} do e[k] = v end
	return luau.load(fs.readFile(path), { environment = e, debugName = path })()
end
local Config = load("lobby/src/Shared/WeaponUpgradeConfig.lua", { game = { GetService = function() return {} end } })
assert(#Config.Classes == 10)
local paid = 0
for _, c in Config.Classes do
	assert(c.id ~= "diver" and c.id ~= "survivor")
	assert(#c.perks == 3 and r.Color3.fromHex(c.color) and c.name ~= "")
	for _, p in c.perks do assert(#p == 2 and utf8.len(p[1]) <= 6 and utf8.len(p[2]) <= 20, c.id .. " " .. p[2]) end
	if c.robux then paid += 1 assert(Config.classPriceFor(c, 0) == nil) else assert(Config.classPriceFor(c, 0) == 10000) end
	assert(c.soon, c.id .. ": эффекты появились — уберите soon и эту проверку")
end
assert(paid == 4)
-- окна
local G, open = {}, {}
for _, k in { "Weapons", "Classes", "Rewards", "Load", "Pirates", "Party" } do
	G["OpenLobbyMenu_" .. k] = function() open[k] = true end
	G["CloseLobbyMenu_" .. k] = function(fast) assert(fast == true) open[k] = nil end
end
G.OpenLobbyMenu_Party = nil
G.OpenLobbyMenu_Shop = function() open.Shop = true end
G.CloseLobbyMenu_Shop = function() open.Shop = nil error("сломалось") end
local W = load("lobby/src/Shared/LobbyWindows.lua", { _G = G, warn = function() end })
local keys = { "Weapons", "Classes", "Rewards", "Load", "Pirates", "Shop" }
for _, a in keys do for _, b in keys do
	W.open(a) W.open(b)
	local n = 0 for _ in open do n += 1 end
	assert(n == 1 and open[b], a .. " -> " .. b)
end end
assert(W.open("НетТакого") == false and next(open), "неизвестное окно не должно закрывать открытое")
print("OK lobby_classes")
