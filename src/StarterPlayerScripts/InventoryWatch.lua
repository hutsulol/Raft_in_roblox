-- Одна пара подписок на текущий рюкзак или персонажа, даже при повторном входе.
return function(onChange)
	local current, added, removed
	return function(container)
		if container == current then return end
		if added then
			added:Disconnect()
			removed:Disconnect()
		end
		current = container
		added = container.ChildAdded:Connect(onChange)
		removed = container.ChildRemoved:Connect(onChange)
	end
end
