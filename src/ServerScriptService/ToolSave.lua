-- Состояние полёта относится к персонажу и не переносится вместе с оружием.
local ToolSave = {}

function ToolSave.keep(tool)
	return tool:IsA("Tool") and not tool:GetAttribute("StarterSalvage")
		and tool:GetAttribute("Durability") ~= 0
end

-- Имена сверяются и при выдаче, и при восстановлении прочности и ячеек.
function ToolSave.migrate(data)
	for i, name in data.tools or {} do
		if name == "Machete" then data.tools[i] = "Harpoon" end
	end
	for _, rec in data.toolsState or {} do
		if rec.name == "Machete" then rec.name = "Harpoon" end
		if rec.name == "Harpoon" and rec.attrs then rec.attrs.Out = nil end
	end
	for _, slot in data.slotLayout or {} do
		if type(slot) == "table" and slot.type ~= "resource" then
			if slot.name == "Machete" then slot.name = "Harpoon" end
			if slot.toolName == "Machete" then slot.toolName = "Harpoon" end
		end
	end
end

return ToolSave
