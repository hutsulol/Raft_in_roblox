-- Одна принятая атака = одно списание. До попадания последнего удара тул
-- остаётся в руках с нулём прочности, повторно атаковать им уже нельзя.
local Use = {}
local stats, breakTool

function Use.configure(config, onBreak)
	stats, breakTool = config, onBreak
end

local function intact() end

-- Право сломать тул получает только тот удар, который потратил последнюю
-- единицу. За время замаха оружие может перейти к другому игроку.
function Use.accept(tool)
	if not stats then return nil end
	local cur = tool:GetAttribute(stats.ATTR_CUR)
	if cur == nil then cur = tool:GetAttribute(stats.ATTR_MAX) or stats.maxFor(tool.Name) end
	if type(cur) ~= "number" or not (cur > 0) then return nil end
	cur = math.max(0, cur - stats.costFor(tool.Name))
	tool:SetAttribute(stats.ATTR_CUR, cur)
	if cur > 0 then return intact end
	return function()
		if tool.Parent and tool:GetAttribute(stats.ATTR_CUR) == 0 then breakTool(tool) end
	end
end

return Use
