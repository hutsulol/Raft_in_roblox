-- Сценарий общий для Studio и Lune. Время стрельбы и время долёта учитываем отдельно.
local Test = {}

function Test.expected(guns, d)
	local cycle, rounds, now = {}, 0, 0
	while now < 6 do
		assert(guns.begin(cycle, d, now, 0, d.rest or 0))
		for i=1,d.count do
			if now+d.charge+(i-1)*d.interval < 6 then rounds+=1 end
		end
		now=cycle.ready
	end
	return rounds, rounds*(d.damage*(d.jumps or 1)+(d.burn or 0)*(d.ticks or 0))/6
end

-- Попадаем в середину интервала приза в настоящем серверном розыгрыше.
function Test.draw(pool, player, id)
	local list=pool.build(player,2)
	local before=0
	for _,item in list do
		if item.name==id then
			local r=(before+item.chance/2)/pool.total(list)
			return {NextNumber=function() return r end}
		end
		before+=item.chance
	end
	error("Приз недоступен: "..id)
end

function Test.run(guns,pool,player,io)
	local errors={}
	for _,id in guns.order do
		local d=guns.byId[id]
		if d.receiptOnly then continue end
		local rounds,expected=Test.expected(guns,d)
		local s={shots=0,hits=0,damage=0,burns=0,targets={},intercepts=0}
		local ok,why=pcall(function()
			io.prepare(id,s)
			assert(io.roll(Test.draw(pool,player,id))==id,"рулетка")
			io.equip(id)
			io.reject("center")
			io.reject("occupied")
			io.place()
			s.placed=true
			io.enter()
			io.fire(6)
			io.leave()
			io.pickup()
			io.settle(d.burn and 3.6 or d.rest and 3.5 or .7)
			s.effect=(not d.slow or s.slow) and (not d.freeze or s.freeze)
				and (not d.burn or s.burns==s.hits*d.ticks)
				and (not d.jumps or (s.targets.A and s.targets.B and s.targets.pirate))
				and (d.effect~="aa" or s.intercepts>0)
			assert(s.effect,"эффект "..d.effect)
			assert(s.shots==rounds,("темп %d/%d"):format(s.shots,rounds))
			assert(s.hits>0,"нет попаданий")
			assert(math.abs(s.damage/6-expected)<.01,"урон")
		end)
		if not ok then table.insert(errors,id.." "..tostring(why)) end
		io.report(("GUNTEST %s place=%s shots=%d hits=%d dps=%.2f expected=%.2f effect=%s"):format(
			id,s.placed and "ok" or "fail",s.shots,s.hits,s.damage/6,expected,s.effect and "ok" or "fail"))
		io.cleanup()
	end
	io.report("GUNTEST DONE errors="..#errors)
	for _,errorText in errors do io.report("GUNTEST ERROR "..errorText) end
	return errors
end
return Test
