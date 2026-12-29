local ironArt = require(game:GetService("ReplicatedStorage"):WaitForChild("IronArt"))
-- Inventory + crafting presentation. Server recipes, inventory data and drag logic stay in InventoryUI.
local RS = game:GetService("ReplicatedStorage")
local player = game:GetService("Players").LocalPlayer
local GuiService = game:GetService("GuiService")
local Tween = game:GetService("TweenService")
local Names = require(RS:WaitForChild("ResourceNamesRu"))
local ItemNames = require(RS:WaitForChild("ItemNamesRu"))
local ModelIcon = require(RS:WaitForChild("ModelIcon"))
local AssetFind = require(RS:WaitForChild("AssetFind"))
local paint = require(RS:WaitForChild("InventoryGlyphs"))
local Hud = require(RS:WaitForChild("HudScale"))
local currentPanels

local Panels = {}
Panels.__index = Panels
-- A table in the section order is one row of variants, in display order.
-- Only recipes supplied by the server and unlocked for this player get a button.
local sections = {
	{"Food", "Еда и вода", {
		"Cup", "Destitalor", {title="Мангалы", "Raft_grill", "Raft_grill_barrel"}, "Garden", "Raft_farm_trough",
	}},
	{"Buildings", "Постройки", {
		"Bed", {title="Контейнеры", "SmallContainer", "PlasticContainer"}, "Raft_smelter", "Raft_scarecrow", "Raft_wool_bin",
	}},
	{"Tools", "Инструменты", {
		"Hammer", {title="Крючки", suffix="hook", "PlasticHook", "MetalHook", "Hook"},
		{title="Топоры", "Stone_Axe", "Axe", "Fire_Axe"}, {title="Удочки", suffix="fishingrod", "FishingRod"},
	}},
	{"Weapons", "Оружие", {"Harpoon", "Flamethrower", "Pirate_Net_Launcher"}},
	{"Gear", "Снаряжение", {"DivingMask", "Plastic_canister"}},
	{"Resources", "Материалы", {"Rope", "Nail", "Wet_Brick"}},
	{"Navigation", "Навигация", {"Paddle", {title="Якоря", suffix="anchor", "Raft_anchor"}, "Boat_3x"}},
	{"Decor", "Декор", {
		{title="Сиденья", "Raft_chair", "Raft_chair_leaf", "RaftDecor_stool", "RaftDecor_deckchair"},
		{title="Столы", "Raft_table_leaves", "RaftDecor_spool_table"},
	}},
}
local slots, suffixes, sectionNames = {}, {}, {}
for i, section in ipairs(sections) do
	sectionNames[section[1]] = section[2]
	for order, entry in ipairs(section[3]) do
		local keys = type(entry) == "table" and entry or {entry}
		local slot = {section=i, order=order, title=keys.title, rank={}}
		for priority, key in ipairs(keys) do
			slots[key], slot.rank[key] = slot, priority
		end
		if keys.suffix then suffixes[keys.suffix] = slot end
	end
end
local defaults = {Technology=2, Tools=3, Misc=5, Resources=6, Decor=8, DecorPack=8}
local function recipeSlot(recipe)
	local key = recipe.name
	if slots[key] then return slots[key] end
	local normalized = key:lower():gsub("_","")
	for suffix,slot in pairs(suffixes) do
		if normalized:sub(-#suffix) == suffix then return slot end
	end
	return {section=defaults[recipe.category] or 5, order=math.huge}
end

local function groupRecipes(recipes)
	local buckets, byKey, bySlot = {}, {}, {}
	for i in ipairs(sections) do buckets[i] = {} end
	for _,r in ipairs(recipes) do
		if not byKey[r.name] and (not r.requires or player:GetAttribute(r.requires) == true
			or (r.requires == "DecorPack_Default" and player:GetAttribute("Recipe_"..r.name))) then
			byKey[r.name] = r
			local slot = recipeSlot(r)
			local row = bySlot[slot]
			if not row then
				row = {slot=slot, items={}}
				bySlot[slot] = row
				table.insert(buckets[slot.section],row)
			end
			table.insert(row.items,r)
		end
	end
	for _,list in ipairs(buckets) do
		for _,row in ipairs(list) do
			local rank = row.slot.rank
			if #row.items > 1 then
				table.sort(row.items,function(a,b)
					local x,y = rank[a.name] or math.huge, rank[b.name] or math.huge
					if x == y then return a.name < b.name end
					return x < y
				end)
			end
		end
		table.sort(list,function(a,b)
			if a.slot.order == b.slot.order then return a.items[1].name < b.items[1].name end
			return a.slot.order < b.slot.order
		end)
	end
	return buckets,byKey
end
function Panels.categoryName(key)
	return sectionNames[key] or key
end

local notes = {
	Log = "Для стройки и инструментов. В плавильне горит 50 с.",
	Iron_Ore = "Положи руду в плавильню и добавь дрова. Через 80 с получишь слиток.",
	Iron_Ingot = "Для металлического крюка нужны два слитка.",
	Seaweed = "В плавильне за 45 с превращаются в клей.",
	Glue = "Густой клей из переплавленных водорослей.",
	Leaves = "Из листвы можно свить верёвку.",
	Plastic = "Для крюка, кружки и очистителя воды.",
	Stone = "Для топора, якоря и жаровни.",
	Compost = "Для грядок. В прессе из одной порции получается одна глина.",
	Sand = "Добывай крюком на рифах. Смешай с глиной для мокрого кирпича.",
	Clay = "Загрузи компост в пресс и забери глину с палубы после четырёх ударов.",
	Wet_Brick = "Выбери кирпич и положи на палубу. Через 10 с его можно забрать.",
	Dry_Brick = "Из шести сухих кирпичей можно сложить плавильню.",
	Rubbish = "Переработай хлам в гвозди.",
	Rope = "Для инструментов и снаряжения.",
	Nail = "Крепёж для построек на плоту.",
}
local hex, px = Color3.fromHex, UDim2.fromOffset
local white = hex("FFFFFF")
local regular = {"357EC9","2662AE","184986"}
local gold = {"FFB429","DC7613","FFF3BA"}
local blue = {"54A7EC","397DCF","143F75"}
local pale = {"BCE0F9","A9D6F7","1C4F8F"}
local accept = {"63EB76","32C957","126438"}
local deny = {"FF8D79","E7504D","912F36"}

local function rect(class, parent, name, x,y,w,h)
	local f = Instance.new(class)
	f.Name, f.Position, f.Size = name, px(x,y), px(w,h)
	f.BackgroundTransparency, f.BorderSizePixel = 1, 0
	if class == "TextButton" then
		f.Text = ""
		f.AutoButtonColor = false
	end
	f.Parent = parent
	return f
end
local function color(f, palette)
	f.Shade.Color = ColorSequence.new(hex(palette[1]),hex(palette[2]))
	f.Edge.Color = hex(palette[3])
end
local function skin(f, palette, radius, border)
	f.BackgroundTransparency, f.BackgroundColor3 = 0, white
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0,radius)
	round.Parent = f
	local edge = Instance.new("UIStroke")
	edge.Name, edge.Thickness = "Edge", border or 2
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = f
	local g = Instance.new("UIGradient")
	g.Name, g.Rotation, g.Parent = "Shade", 90, f
	color(f,palette)
	return f
end
local function text(parent,name,s,x,y,w,h,size,center,font)
	local t = rect("TextLabel",parent,name,x,y,w,h)
	t.Text = s
	t.Font = font or Enum.Font.GothamMedium
	t.TextColor3 = white
	t.TextXAlignment = center and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
	t.TextWrapped, t.TextScaled = true, true
	t.TextStrokeTransparency = 1
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize, cap.MinTextSize, cap.Parent = size, 8, t
	return t
end
local function divider(parent, y, w)
	local line = rect("Frame",parent,"Divider",17,y,w-34,2)
	line.BackgroundTransparency, line.BackgroundColor3 = .48, hex("BCE0F9")
end
local function tile(parent,name,x,y,size)
	local cell = rect("Frame",parent,name,x,y,size,size)
	cell.BackgroundColor3,cell.BackgroundTransparency = hex(pale[1]),.16
	Instance.new("UICorner",cell).CornerRadius = UDim.new(0,10)
	return cell
end
local function image(parent,name,x,y,size,asset)
	local im = rect("ImageLabel",parent,name,x,y,size,size)
	im.ScaleType = Enum.ScaleType.Fit
	im.ImageContent = ironArt(asset)
	return im
end
local function glyph(parent,index,x,y,w,label)
	local im = image(parent,"Glyph",x,y,w)
	if paint(im,index) then return im end
	im:Destroy()
	return text(parent,"Glyph",label,x-3,y,w+6,w,14,true)
end
function Panels.emptySlot(parent,i,label)
	local mark = glyph(parent,i+8,0,0,48,label)
	mark.AnchorPoint, mark.Position = Vector2.new(.5,.5), UDim2.fromScale(.5,.5)
	if mark:IsA("ImageLabel") then mark.ImageTransparency = .34 end
	return mark
end
local function art(parent,key,id,preview,size)
	local asset = (id and id ~= "") and id or _G.GetItemIcon(key)
	if preview or asset == "" then
		local template = AssetFind.find(preview or key)
		local model = template and ModelIcon.take(parent,template)
		if model then
			model.AnchorPoint = Vector2.new(.5,.5)
			model.Position = UDim2.fromScale(.5,.5)
			model.Size = UDim2.fromScale(.94,.94)
			return
		end
	end
	local im = image(parent,"Item",0,0,size,asset)
	im.AnchorPoint, im.Position = Vector2.new(.5,.5), UDim2.fromScale(.5,.5)
end
local function scroll(parent,name,x,y,w,h,canvas)
	local s = rect("ScrollingFrame",parent,name,x,y,w,h)
	s.CanvasSize = px(0,canvas)
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.ScrollBarThickness, s.ScrollBarImageColor3 = 5, hex("153F73")
	s.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	return s
end

-- Keep the named panels directly under InventoryGui for chest, crew and quest integrations.
local function panel(gui,name,w,h,bodyHeight)
	local palette = (name=="CenterPanel" or name=="CraftPanel") and blue or regular
	local f = rect("Frame",gui,name,0,0,w,h)
	-- Keep the tabs inside the panel's hit area, with the blue surface ending above them.
	local body = bodyHeight and rect("Frame",f,"Body",0,0,w,bodyHeight) or f
	skin(body,palette,17,3)
	f.Active = true
	Instance.new("UIScale",f)
	return f
end
local RAIL_W, RAIL_H, LIST_W, DETAIL_W = 102,726,336,314
Panels.SLOT_SIZE = 76
local BAG_W, BODY_H = 436,528
local BAG_H = BODY_H + Panels.SLOT_SIZE
local ROW_H, LIST_TOP = 82,93
local function smooth(x)
	x = math.clamp(x,0,1)
	return x*x*(3-2*x)
end
function Panels:layout()
	if self.retired then return end
	local view = self.gui.AbsoluteSize
	if view.X < 1 or view.Y < 1 then return end
	local w,h = view.X,view.Y
	-- One reversible timeline. Clear the dock first, then bring in the
	-- recipe column as the bag settles. No delayed callbacks on quick toggles.
	local t = self.motion.Value
	local away = smooth(t/.4)
	local craft = 1-(1-smooth((t-.36)/.64))^2
	local lift = 1-(1-smooth(t/.94))^2
	Hud.slideDock(away)
	local backdrop = self.gui:FindFirstChild("Backdrop")
	if backdrop then backdrop.BackgroundTransparency = 1-.15*smooth(t) end
	local top = math.max(16,GuiService:GetGuiInset().Y+10)
	local bottom = h - math.min(w/850,h/710,1)*126 - 14
	local room = math.max(bottom-top,80)
	local bagTop = math.max(top,math.min(100,h*.28))
	local bagScale = math.max(.1,math.min((bottom-bagTop)/BAG_H,w/1030,1.25))
	local ix = (w-BAG_W*bagScale)/2
	local iy = math.min((h-BAG_H*bagScale)/2,bottom-BAG_H*bagScale)
	local x,y = math.max(10,math.min(w*.012,24)),top
	local gap = math.clamp(w*.008,8,16)
	local portrait = w < h*1.04 and self.rail.Visible
	-- Only the left column needs to fit above the balance. Keep the bag centered
	-- and still when changing recipes, when the air meter appears or the HUD scales.
	local craftRoom = room
	local hud = self.hud
	if hud and hud.Parent and hud.AbsoluteSize.Y > 0 then
		local available = hud.AbsolutePosition.Y - self.gui.AbsolutePosition.Y - top - 14
		local compact = self.rail.Visible and (portrait or available < room*.69)
		local dx = compact and math.round((hud.AbsoluteSize.X+64)*away) or 0
		if dx ~= self.hudOffset then
			self.hudOffset = dx
			hud.Position = self.hudHome - px(dx,0)
		end
		if not compact and hud.Visible then craftRoom = math.min(room,available) end
	end
	local railScale = math.min(craftRoom/RAIL_H,w/1630,1.18)
	local space = ix-x-railScale*RAIL_W-3*gap
	local s = math.min(space/(LIST_W+DETAIL_W),room/726,1.22)
	local split = s < math.min(.59,room/810)
	if portrait then
		y = bagTop
		s = math.min((w-4*gap)/(RAIL_W+LIST_W+DETAIL_W),(bottom-y-gap)*.46/RAIL_H)
		railScale = s
		craftRoom = s*RAIL_H
		x = (w-(RAIL_W+LIST_W+DETAIL_W)*s-2*gap)/2
		iy = y+RAIL_H*s+gap
		bagScale = math.min((w-2*gap)/BAG_W,(bottom-iy)/BAG_H)
		ix = (w-BAG_W*bagScale)/2
		split = false
	elseif not self.rail.Visible then
		-- The companion inventory anchors itself to the left edge of this panel.
		bagScale = math.min(room/(BAG_H+20),w/970,1.1)
		ix,iy = w*.52,top+(room-BAG_H*bagScale)/2
	elseif split then
		s = math.min((space+gap)/LIST_W,room/726,1.1)
	end
	local function place(f,left,up,scale,shift)
		if not f then return end
		if f == self.center then
			scale *= .945+.055*lift
			if self.rail.Visible then left = (w-BAG_W*scale)/2 end
			up += (h+16-up)*(1-lift)
		else
			left += shift*(1-craft)
		end
		f.Position = px(math.round(left),math.round(up))
		f.UIScale.Scale = scale
	end
	if self.rail.Visible then
		local lx = x+railScale*RAIL_W+gap
		local dx = split and (w-ix+gap) or (lx+s*LIST_W+gap)
		local fromLeft = -((self.detail and not split) and dx+s*DETAIL_W or lx+s*LIST_W)-16
		place(self.rail,x,y,railScale,fromLeft)
		if self.list then
			local height = math.min(self.contentHeight,math.floor(craftRoom/s)-LIST_TOP-14)
			self.list.Size = px(LIST_W,LIST_TOP+height+14)
			self.list.CraftList.Size = px(LIST_W-16,height)
			place(self.list,lx,y,s,fromLeft)
		end
		-- The Roblox player list occupies the upper-right corner of narrow windows.
		local dy = y
		if split and dx+s*DETAIL_W > w-180 then
			dy = math.max(y,math.min(144,bottom-717*s))
		end
		place(self.detail,dx,dy,s,split and (w-dx+16) or fromLeft)
	end
	place(self.center,ix,iy,bagScale)
end

function Panels:inspect(index,data,label)
	if not data then index = nil end
	local key = data and (data.name or data.toolName)
	local signature = key and (key .. "|" .. tostring(data.icon) .. "|" .. (label or "")) or ""
	self.focus = index
	if self.signature == signature then return end
	self.signature = signature
	local info = self.center.Inspect
	local box = info.Preview
	ModelIcon.reclaim(box)
	box:ClearAllChildren()
	info.Title.Text = label or ""
	local desc = key and notes[key]
	if key and not desc then
		local recipe = self.byKey[key]
		desc = recipe and recipe.description or (data.type=="tool" and "Перенеси в быстрый слот, чтобы взять в руки." or "Перетащи предмет в свободную ячейку.")
	end
	info.Description.Text = desc or ""
	if key then
		local preview = data.toolInst and data.toolInst:GetAttribute("PreviewModel")
		art(box,key,data.icon,preview,56)
	end
end

function Panels:refreshGrid(slots,getName)
	local d = self.focus and slots[self.focus]
	self:inspect(self.focus,d,d and getName(d))
end

function Panels:buildBag(close)
	local c = panel(self.gui,"CenterPanel",BAG_W,BAG_H,BODY_H)
	self.center = c
	text(c,"BagTitle","Инвентарь",103,8,230,43,29,true,Enum.Font.GothamBold)
	local exit = skin(rect("TextButton",c,"Close",374,10,48,46),deny,13,2)
	for _,angle in ipairs({-45,45}) do
		local bar = rect("Frame",exit,"Cross",10,20,28,6)
		bar.BackgroundColor3, bar.BackgroundTransparency, bar.Rotation = white,0,angle
		Instance.new("UICorner",bar).CornerRadius = UDim.new(1,0)
	end
	exit.Activated:Connect(function() close() end)
	local info = rect("Frame",c,"Inspect",0,57,BAG_W,123)
	tile(info,"Cell",18,0,58)
	rect("Frame",info,"Preview",18,0,58,58)
	text(info,"Title","",91,4,326,50,23,false,Enum.Font.GothamBold)
	divider(info,65,BAG_W)
	text(info,"Description","",18,73,400,52,17).TextYAlignment = Enum.TextYAlignment.Top
	-- The bottom border of the bag runs continuously across the tops of the tabs.
	rect("Frame",c,"Equipment",0,BODY_H,BAG_W,Panels.SLOT_SIZE).ZIndex = 0
end

function Panels:refreshCost()
	local r = self.selected
	if not r then return end
	for _,entry in ipairs(self.costs) do
		local n = entry.have()
		entry.label.Text = string.format("%d / %d",n,entry.need)
		entry.label.TextColor3 = hex(n>=entry.need and "9DFBA6" or "FFAF96")
	end
	local can = self.api.canAfford(r)
	local button = self.detail.DetailCraftButton
	color(button,can and accept or deny)
	button.Label.Text = can and "Создать" or "Не хватает"
end


local function release(f)
	if f then
		ModelIcon.reclaim(f)
		f:Destroy()
	end
end

-- Fade just the strip behind the name. The icon and text stay opaque.
local stripFade = NumberSequence.new({
	NumberSequenceKeypoint.new(0,0),
	NumberSequenceKeypoint.new(.32,.23),
	NumberSequenceKeypoint.new(.78,.89),
	NumberSequenceKeypoint.new(1,1),
})
local function styleRecipe(row,selected)
	local active = selected and row.cells[selected.name]
	row.frame.NameStrip.BackgroundTransparency = active and .20 or (row.hover and .36 or .54)
	row.frame.Title.TextColor3 = active and hex("FFE79C") or white
	for key,cell in pairs(row.cells) do
		cell.BackgroundColor3 = hex(cell == active and "FFE980" or (row.hover == key and "E2F4FF" or pale[1]))
	end
end

function Panels:showRecipe(r)
	release(self.detail)
	self.detail, self.selected, self.costs = nil, r, {}
	for _,row in ipairs(self.rows) do
		styleRecipe(row,r)
	end
	if not r then return end
	local api = self.api
	local costs = self.costs
	local function add(key,label,icon,need,have)
		table.insert(costs,{key=key,title=label,icon=icon,need=need,have=have})
	end
	local order = {Log=1,Plastic=2,Leaves=3,Stone=4,Compost=5,Rope=6}
	for k,amount in pairs(r.costs or {}) do
		add(k,Names(k),_G.GetItemIcon(k),amount,function() return api.stock(k) end)
	end
	table.sort(costs,function(a,b)
		local x,y = order[a.key] or 99, order[b.key] or 99
		if x == y then return a.key < b.key end
		return x < y
	end)
	if r.toolCost then
		local tool = r.toolCost
		add(tool.tool,tool.label or ItemNames.display(tool.tool),tool.icon,1,function()
			return api.findTool(tool.tool) and 1 or 0
		end)
	end
	if r.villagers and r.villagers > 0 then
		add("Villagers","Жители",api.villagerIcon,r.villagers,api.villagers)
	end

	local description = r.description or ""
	local descH = math.clamp(math.ceil((utf8.len(description) or #description)/26)*24,50,164)
	local start = 176+descH
	local visible = math.min(#costs,math.floor((702-start)/66))
	local h = start+visible*66+15
	local f = panel(self.gui,"DetailOverlay",DETAIL_W,h)
	self.detail = f
	f.Visible = self.rail.Visible
	f:SetAttribute("RecipeName",r.name)
	local box = tile(f,"Cell",17,15,58)
	art(box,r.name,r.icon,r.preview,50)
	text(f,"Title",r.displayName or r.name,88,12,209,64,23,false,Enum.Font.GothamBold)
	divider(f,85,DETAIL_W)
	text(f,"Description",description,18,101,278,descH,19).TextYAlignment = Enum.TextYAlignment.Top
	text(f,"Materials","Нужно",18,start-61,107,48,21,false,Enum.Font.GothamBold)
	local list = scroll(f,"MaterialsScroll",10,start,294,visible*66,#costs*66)
	for i,entry in ipairs(costs) do
		local row = rect("Frame",list,"Cost_"..entry.key,7,66*(i-1),278,66)
		local cell = tile(row,"Icon",0,7,52)
		art(cell,entry.key,entry.icon,nil,44)
		text(row,"Material",entry.title,64,6,134,54,19)
		entry.label = text(row,"Count","",198,7,80,52,21,false,Enum.Font.GothamBold)
		entry.label.TextXAlignment = Enum.TextXAlignment.Right
	end
	local button = skin(rect("TextButton",f,"DetailCraftButton",142,start-63,154,50),accept,12,2)
	text(button,"Label","",7,0,140,48,19,true,Enum.Font.GothamBold)
	button.Activated:Connect(function()
		if self.selected == r and self.gui.Parent then api.craft(r) end
	end)
	self:refreshCost()
	self:layout()
end

local MAX_COLUMNS = 4
local function rowHeight(group)
	return math.ceil(#group.items/MAX_COLUMNS)*ROW_H
end

function Panels:buildRecipeRow(scroller,group,y)
	local items = group.items
	local first = items[1]
	local many = #items > 1
	local columns = math.min(#items,MAX_COLUMNS)
	local size = columns == 4 and 46 or 58
	local pitch = size+6
	local width,height = LIST_W-22,rowHeight(group)-8
	local edge = 10+(columns-1)*pitch+size
	local titleX = edge+(columns >= 3 and 9 or 14)
	local caption = many and group.slot.title or first.displayName or first.name
	local frame = rect(many and "Frame" or "TextButton",scroller,
		(many and "Group_" or "Recipe_")..first.name,0,y+4,width,height)
	local row = {frame=frame,cells={}}
	table.insert(self.rows,row)
	-- Leave room for descenders on the second line, including at fractional UIScale.
	local stripH = math.min(56,size)
	local titleH = stripH-10
	local strip = rect("Frame",frame,"NameStrip",edge-1,(height-stripH)/2,width-edge+1,stripH)
	strip.BackgroundColor3 = hex("103961")
	Instance.new("UIGradient",strip).Transparency = stripFade
	text(frame,"Title",caption,titleX,(height-titleH)/2,width-titleX-9,titleH,21)

	-- Keep the named buttons as individual targets for quest arrows and crafting.
	for j,r in ipairs(items) do
		local x = 10+((j-1)%columns)*pitch
		local top = math.floor((j-1)/columns)*ROW_H
		local button = many and rect("TextButton",frame,"Recipe_"..r.name,x-3,top,pitch,ROW_H-8) or frame
		button:SetAttribute("RecipeName",r.name)
		local box = tile(button,"Cell",many and 3 or x,(ROW_H-8-size)/2,size)
		row.cells[r.name] = box
		art(box,r.name,r.icon,r.preview,size-8)
		button.MouseEnter:Connect(function()
			row.hover = r.name
			styleRecipe(row,self.selected)
		end)
		button.MouseLeave:Connect(function()
			if row.hover == r.name then row.hover = nil end
			styleRecipe(row,self.selected)
		end)
		button.Activated:Connect(function() self:showRecipe(r) end)
	end
	if many then
		local label = rect("TextButton",frame,"OpenGroup",edge+3,0,width-edge-3,height)
		label.Activated:Connect(function()
			if not self.selected or not row.cells[self.selected.name] then self:showRecipe(first) end
		end)
	end
	styleRecipe(row,nil)
end

function Panels:showSection(index,keep)
	local previous = self.list and self.list.CraftList.CanvasPosition.Y or 0
	self:showRecipe(nil)
	release(self.list)
	self.rows, self.section = {}, index
	for i,tab in ipairs(self.tabs) do
		color(tab,i == index and gold or regular)
	end
	local groups = self.buckets[index]
	self.contentHeight = #groups == 0 and ROW_H or 0
	for _,group in ipairs(groups) do self.contentHeight += rowHeight(group) end
	local f = panel(self.gui,"CategoryOverlay",LIST_W,LIST_TOP+self.contentHeight+14)
	self.list = f
	f.Visible = self.rail.Visible
	f:SetAttribute("Category",sections[index][1])
	glyph(f,index,21,18,51,"")
	text(f,"CategoryTitle",sections[index][2],88,16,232,55,25,false,Enum.Font.GothamBold)
	divider(f,85,LIST_W)
	local scroller = scroll(f,"CraftList",8,LIST_TOP,LIST_W-16,self.contentHeight,self.contentHeight)
	if #groups==0 then
		text(scroller,"Empty","Пока нет рецептов",12,10,267,55,18,true)
	end
	local y = 0
	for _,group in ipairs(groups) do
		self:buildRecipeRow(scroller,group,y)
		y += rowHeight(group)
	end
	if keep and self.byKey[keep] then
		self:showRecipe(self.byKey[keep])
		scroller.CanvasPosition = Vector2.new(0,previous)
	else
		self:layout()
	end
end

function Panels:setRecipes(recipes)
	self.buckets, self.byKey = groupRecipes(recipes)
	self:showSection(self.section or 3,self.selected and self.selected.name)
end

function Panels:retire()
	if self.retired then return end
	self.retired = true
	if self.tween then self.tween:Cancel() end
	if self.hudListener then self.hudListener:Disconnect() end
	if currentPanels == self then
		currentPanels = nil
		Hud.slideDock(0)
		if self.hud and self.hud.Parent then self.hud.Position = self.hudHome end
	end
end

function Panels:animate(open,onDone)
	if self.tween then self.tween:Cancel() end
	local target = open and 1 or 0
	local duration = (open and .36 or .29)*math.abs(target-self.motion.Value)
	if GuiService.ReducedMotionEnabled or duration < .016 then
		self.motion.Value = target
		self:layout()
		if onDone then self:retire(); onDone() end
		return
	end
	self.tween = Tween:Create(self.motion,TweenInfo.new(duration,Enum.EasingStyle.Linear),{Value=target})
	if onDone then
		self.dismiss = onDone
		self.tween.Completed:Once(function(state)
			if state ~= Enum.PlaybackState.Completed or self.retired then return end
			self:retire()
			onDone()
		end)
	end
	self.tween:Play()
end

function Panels:bindDock()
	local manager = self.gui.Parent:FindFirstChild("UIManager")
	local hud = manager and manager:FindFirstChild("HudColumn")
	if hud then
		self.hud, self.hudHome, self.hudOffset = hud, hud.Position, 0
		local lastY = hud.AbsolutePosition.Y
		self.hudListener = hud:GetPropertyChangedSignal("AbsolutePosition"):Connect(function()
			if lastY == hud.AbsolutePosition.Y then return end
			lastY = hud.AbsolutePosition.Y
			self:layout()
		end)
	end
	self.gui.Destroying:Once(function() self:retire() end)
end

function Panels.new(gui,api)
	local self = setmetatable({gui=gui,api=api,tabs={},rows={},byKey={}},Panels)
	self.motion = Instance.new("NumberValue",gui)
	self.motion.Name = "OpenProgress"
	if currentPanels then
		local old = currentPanels
		self.motion.Value = old.motion.Value
		old:retire()
		if old.dismiss then old.dismiss() end
	end
	currentPanels = self
	self:bindDock()
	self:buildBag(api.close)
	local rail = panel(gui,"CraftPanel",RAIL_W,RAIL_H)
	self.rail = rail
	local tabs = rect("Frame",rail,"CategoryTabs",11,13,80,698)
	for i,section in ipairs(sections) do
		local tab = skin(rect("TextButton",tabs,"Tab_"..section[1],0,88*(i-1),80,80),regular,15,2)
		tab:SetAttribute("Category",section[1])
		glyph(tab,i,11,11,58,section[2])
		tab.Activated:Connect(function()
			if self.section ~= i then self:showSection(i) end
		end)
		self.tabs[i] = tab
	end
	rail:GetPropertyChangedSignal("Visible"):Connect(function()
		if self.list then self.list.Visible = rail.Visible end
		if self.detail then self.detail.Visible = rail.Visible end
		self:layout()
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() self:layout() end)
	self.motion.Changed:Connect(function() self:layout() end)
	self:setRecipes(api.recipes())
	return self
end
return Panels
