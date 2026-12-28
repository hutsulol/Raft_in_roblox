local fs = require("@lune/fs")
local Mock = require("./save_mock")
local raft = require("./raft_mock")
local Grant = require("../src/ServerScriptService/StarterGrant")
local Rules = require("../src/ReplicatedStorage/StarterPackRules")
local Config = require("../src/ReplicatedStorage/StarterPackConfig")
local Arms = require("../src/ReplicatedStorage/ArmDefs")
local db = Mock.store()
local receipt = {PlayerId = 1, ProductId = 42, PurchaseId = "A"}
assert(Config.ProductId == 0 and Config.Enabled.Lobby and not Config.Enabled.Ocean)
assert(not Grant.record(db, 0, 1, receipt) and not Grant.record(db, 42, 2, receipt))
assert(not Grant.record(db, 44, 1, receipt) and not db.values.u1)
assert(Grant.record(db, 42, 1, receipt) and Grant.record(db, 42, 1, receipt))
assert(Grant.space(true, true) == 2 and Grant.space(false, true) == 3)
local function reserve(writer, now, prior)
	return Grant.reserve(db, "u1", "player_1", writer, now, function() return prior end)
end
assert(reserve("one", 0) == "give" and reserve("two", 1) == "wait")
assert(Grant.renew(db, "u1", "one", 50) and reserve("two", 181) == "wait")
assert(not Grant.finish(db, "u1", "two", true))
assert(reserve("two", 231) == "give")
assert(not Grant.finish(db, "u1", "one", true))
assert(not reserve("three", 420, {starterPurchase="A"}) and db.values.u1.delivered)
assert(Grant.record(db, 42, 1, receipt) and not reserve("four", 600))
db.writeHook = function() error("???? ??????") end
assert(not pcall(Grant.record, db, 42, 1, receipt))

-- Реальные выдача и сохранение, модели и подтверждение Marketplace заменены.
local config = table.clone(Config)
config.ProductId = 42
local saves, e = raft.seeded()
local ledger = Mock.store()
assert(Grant.record(ledger, 42, 1, receipt))
local function start(env, free)
	local p = env:join(1)
	env.task.step(6)
	p.attrs.StarterPackOwned = true
	p.FindFirstChildOfClass = p.FindFirstChild
	local g = env._G
	g.GetEmptySlotCount = function() return free end
	g.RegisterProductHandler = function(id) assert(id == 42) end
	g.MakeRewardWeapon = function(id) return raft.node("Tool", id) end
	local mods = {
		StarterGrant = Grant, StarterPackConfig = config,
		StarterReceipts = {store = function() return ledger end, watch = function() end},
		ArmTool = {create = function(id)
			local d = assert(Arms.byId[id])
			local t = raft.node("Tool", d.title)
			t.attrs.ArmId = id
			raft.node("IntValue", "Ammo", raft.node("Folder", "Configs", t)).Value = d.size
			return t
		end},
	}
	local base = env.require
	env.require = function(k) return mods[k] or base(k) end
	Mock.run(env, Mock.section("StarterPack"))
	return p, function(n) free = n end
end
saves.values[raft.key].hasBackpack = true
local p, space = start(e, 1)
assert(not ledger.values.u1.writer and not p.bp:FindFirstChild("ППШ"))
ledger.writeHook = function(_, data)
	if data.delivered then error("Сбой после записи слота") end
end
space(2)
e.task.step(11)
assert(not ledger.values.u1.delivered and saves.values[raft.key].starterPurchase == "A")
ledger.writeHook = nil
e.task.step(11)
local saved = saves.values[raft.key]
assert(ledger.values.u1.delivered and saved.starterPurchase == receipt.PurchaseId)
assert(saved.hasBackpack and #saved.tools == 2 and p.bp:FindFirstChild(config.Building))
assert(Grant.record(ledger, 42, 1, receipt))
local q = start(raft.server(saves), 5)
local gun = q.bp:FindFirstChild("ППШ")
assert(#q.bp:GetChildren() == 2 and gun.attrs.ArmId == config.Weapon)
assert(gun:FindFirstChild("Configs"):FindFirstChild("Ammo").Value == 71)

local value, enabled = Rules.price(Config, false, {PriceInRobux=20}, true)
assert(value == "СКОРО" and not enabled)
assert(Rules.price(Config, true):find("299 Robux • черновик"))
assert(not select(2, Rules.price(config, true, nil, true)))
assert(select(2, Rules.price(config, false, {PriceInRobux=270}, true)))
local s = {}
assert(Rules.state(s) == "banner" and Rules.state(s,"open") == "window")
assert(Rules.state(s,"close") == "banner" and Rules.state(s,"fold") == "icon")
s.blocked = true
assert(Rules.state(s) == "hidden")
s.blocked = false
assert(Rules.state(s) == "icon" and Rules.state(s,"expand") == "banner")
assert(Rules.state(s,"open") == "window")
s.blocked = true
assert(Rules.state(s) == "hidden")
s.blocked = false
assert(Rules.state(s) == "banner" and Rules.state(s,"buy") == "hidden" and Rules.state(s,"open") == "hidden")

local Layout = Mock.run({game={GetService=function() return {} end}}, fs.readFile("lobby/src/Shared/LobbyLayout.lua"))
for _, size in {{390,844},{390,763},{844,390},{750,369},{1920,1080},{1024,768},{768,1024},{1920,1080,true}} do
	local w,h = size[1],size[2]
	local m = Layout.metrics({X=w,Y=h}, size[3] == true)
	local boxes = Rules.layout(w,h,m.navTop,m.pad)
	local left = Rules.layout(w,h,m.navTop,m.pad,true)
	assert(left.banner.x == m.pad+14 and left.fold.x > left.banner.x)
	assert(boxes.fits)
	for _, b in {boxes.window,boxes.banner,boxes.fold,boxes.icon} do
		assert(b.x >= m.pad and b.y >= m.pad and b.x+b.w <= w-m.pad and b.y+b.h < m.navTop)
		assert(b.w >= 44 and b.h >= 44)
	end
	local b = boxes.banner
	assert(b.y+b.h <= h-m.pad-150 and boxes.fold.x >= w*.45)
	assert(b.y+b.h < m.navTop-160 or boxes.fold.x > w/2+170)
end
print("OK starter_pack")
