-- Цены покупки и улучшений в общем конфиге лобби и океана.
local Config = require("../src/ReplicatedStorage/WeaponUpgradeConfig")
local expected = { 10000, 20000, 50000 }

for _, id in ipairs({ "diver", "survivor" }) do
	local class = assert(Config.ClassById[id], id)
	for level, price in ipairs(expected) do
		assert(Config.classPriceFor(class, level - 1) == price, id .. " → " .. level)
	end
	assert(Config.classPriceFor(class, #expected) == nil, id .. " уже на максимальном уровне")
end
print("Class prices OK")
