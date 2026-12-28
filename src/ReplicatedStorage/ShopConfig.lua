-- Единый каталог. Пустой ID не заменять нулём или чужим продуктом.
-- В Studio витрина показывает макеты, но сервер их не продаёт.
local C = {
	previewInStudio = true,
	tabs = {"Скидки", "Валюта", "Пассы"},
	coin = 93617165412571,
	sounds = {purchase="", sold=""},
	images = {
		badge="", title="", product="", pirate="", plaque="", pack="", seal="", body="",
	},
	free = {amount=25, cooldown=5*3600},
	pack = {price=1000, limit=5, voucherChance=10},
	pass = {id="freeAd", name="Free Ad — 30 дней", price=349, passId="", image="", duration=30*86400},
	currency = {
		{id="stack", name="Горсть монет", coins=500, price=25, productId="", image=""},
		{id="bag", name="Кошель дублонов", coins=2000, price=100, productId="", image=""},
	},
	-- Состав из данных макета. Предметы без игрового аналога — карточки коллекции.
	sales = {
		{id="captain", name="Капитан Грозовая Борода", stars=5, discount=50, price=400, limit=1,
			card="StormBeard", coins=2000, productId="", image="", full=true, icon="⚓"},
		{id="kraken", name="Золотая пушка «Кракен»", stars=5, discount=40, price=390, limit=1,
			card="GoldenKraken", pirate=50, productId="", image="", background=true, icon="💣"},
		{id="chest", name="Сундук дублонов ×2", discount=30, price=195, limit=2,
			coins=10000, pirate=100, productId="", image="", icon="💰"},
		{id="storm", name="Мушкет «Шторм»", stars=5, discount=35, price=340, limit=1, weekly=true,
			card="StormMusket", coins=1500, productId="", image="", icon="🔫"},
	},
	-- Товары часа берут модели и названия из каталогов игры.
	residents = {200, 450, 1000, 2200, 5000},
	decor = {
		{"bunting",120}, {"can_flower",80}, {"deckchair",320}, {"lantern",240},
		{"lifebuoy",160}, {"rug",120}, {"shelf",160}, {"sign",100},
		{"spool_table",240}, {"stool",80}, {"wheel",400},
	},
	goods = {
		{"Stone_Axe","Каменный топор","tool",40,1,"Рубит деревья"},
		{"Paddle","Весло","tool",30,1,"Помогает управлять плотом"},
		{"Log","Брёвна ×10","material",25,1,"Для стройки и ремонта"},
		{"Ammo_case","Патроны","ammo",60,2,"Полный запас для своего оружия"},
	},
	weaponMultiplier = 2,
}

-- Веса обычных позиций. В последней позиции сначала проверяем бонус Pirate.
C.groups = {
	{name="Обычные", weight=70, max=20, color="397FC1", items={
		{"Log","Древесина"}, {"Leaves","Листья"}, {"Compost","Компост"}, {"Plastic","Пластик"},
		{"Stone","Камень"}, {"Rubbish","Мусор"}, {"Meat","Мясо"}, {"Iron_Ore","Железная руда"},
		{"Potato","Картофель"}, {"Beet","Свёкла"}, {"Nail","Гвоздь"}, {"Rope","Верёвка"}, {"Scarecrow","Пугало"},
	}},
	{name="Редкие", weight=15, max=1, color="167F90", items={{"Cannon","Пушка"}}},
	{name="Эпические", weight=5, max=1, color="8943BC", items={{"coldcap","Cold Cap"},{"rose","Капитан Роза"}}},
	{name="Легендарные", weight=8, max=1, color="BE792A", items={
		{"Raft_farmer_hut","Ферма"}, {"Raft_fishing_spot","Рыбацкое место"}, {"IslandHall","Таверна"},
	}},
	{name="Монеты", weight=0, max=100, color="986419", items={{"Pirate","Pirate"}}},
}
C.cards, C.products = {}, {}
for _, group in C.groups do
	for _, item in group.items do
		C.cards[item[1]] = {name=item[2], color=group.color, image=""}
	end
end
C.cards.Pirate.image = C.coin
C.cards.Cannon.image = 118236242385241
for _, list in {C.sales,C.currency} do
	for _, item in list do
		C.products[item.id] = item
		if item.card then C.cards[item.card] = {name=item.name, color="8943BC", image=item.image} end
	end
end

function C.valid(id)
	return type(id) == "number" and id > 0 and id < math.huge and id%1 == 0
end

function C.ready(item)
	if item == C.pack then
		for _, id in C.images do if not C.valid(id) then return false end end
		return true
	end
	if item == C.free then return C.valid(C.coin) end
	return item ~= nil and C.valid(item.image) and C.valid(item.productId or item.passId)
end

return C
