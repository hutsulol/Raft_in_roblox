-- Размеры телефонного интерфейса и белые значки — в JSON для картинки-макета.
-- lune run tools/hud_layout_dump.luau <куда.json>
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local L = require("../src/ReplicatedStorage/HudTopLayout")
local G = luau.load(fs.readFile("src/ReplicatedStorage/HudGlyph.lua"), { environment = R, injectGlobals = true })()
local shapes = {}
for name, list in G.shapes do
	shapes[name] = {}
	for _, s in ipairs(list) do
		table.insert(shapes[name], { x = s[1], y = s[2], w = s[3], h = s[4], r = s[5] or 0, rot = s[6] or 0,
			line = s.line or 0, cut = s.cut or false, arc = s.arc or false })
	end
end
-- прыжок значка, 20 кадров в секунду
local wave = {}
for i = 0, 47 do wave[i + 1] = { G.wave(i / 20) } end
-- iPhone 812×375: вырез 44, кнопки Roblox 164
fs.writeFile(require("@lune/process").args[1], require("@lune/serde").encode("json", { shapes = shapes,
	p = L.phone(724, 296), hurt = L.phone(724, 296, true), desk = (function() local d = {} for i = 0, 5 do d[i + 1] = L.deskMenu(i) end return d end)(), top = L.phoneTop(560, 5, L.cash("3.1M")), cash1 = L.cash("3.1M"), cash2 = L.cash("12 450"), row = L.hotbar(724, 44 / 86, true), wave = wave, act = 77, arm = L.arm({ X = 0, Y = 0 }, 77) }))
