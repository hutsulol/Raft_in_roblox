-- Координаты относительно Surfaces.Datum. Карта выпечена по треугольникам и коллайдерам.
local Paths = {}
local function cell(x,z)
	return (z+145)*201+x+101
end

function Paths.new(map)
	local nav = {}
	function nav.open(x,z)
		local row = map.rows[math.round(z)+146]
		local i = math.round(x)+101
		return row and i >= 1 and string.byte(row,i) == 46
	end
	function nav.height(x,z)
		local i,j = math.floor(x)+101, math.floor(z)+146
		local a,b = map.heights[j],map.heights[j+1]
		if not a or not b or not a[i] or not a[i+1] then return 0 end
		local function sample(row) return row[i]+(row[i+1]-row[i])*(x%1) end
		return (sample(a)*(1-z%1)+sample(b)*(z%1))*.01
	end
	function nav.clear(x,z,u,v)
		local n = math.ceil(math.max(math.abs(u-x),math.abs(v-z))*3)
		for j=1,n do
			if not nav.open(x+(u-x)*j/n,z+(v-z)*j/n) then return false end
		end
		return true
	end

	-- A* с очередью по оценке оставшейся длины. Срезаем углы только по свободной прямой.
	function nav.route(s,tx,tz)
		if nav.clear(s.x,s.z,tx,tz) then return {{tx,tz}} end
		local x,z = math.round(s.x),math.round(s.z)
		tx,tz = math.round(tx),math.round(tz)
		if not nav.open(tx,tz) then return {} end
		local q,score,seen = {},{},{}
		local function push(u,v,c,prev)
			local k = cell(u,v)
			if seen[k] or (score[k] or math.huge) <= c then return end
			score[k] = c
			local f = c+1.12*math.sqrt((tx-u)^2+(tz-v)^2)
			local i = #q+1
			while i>1 and q[math.floor(i/2)].f>f do
				q[i] = q[math.floor(i/2)]
				i = math.floor(i/2)
			end
			q[i] = {u,v,f=f,c=c,prev=prev}
		end
		push(x,z,0)
		while #q>0 do
			local at,last = q[1],table.remove(q)
			if #q>0 then
				local i=1
				while i*2<=#q do
					local j=i*2
					if q[j+1] and q[j+1].f<q[j].f then j+=1 end
					if last.f<=q[j].f then break end
					q[i],i=q[j],j
				end
				q[i]=last
			end
			x,z=at[1],at[2]
			local k=cell(x,z)
			if seen[k] then continue end
			seen[k]=true
			if x==tx and z==tz then
				local backwards,out={},{}
				while at do table.insert(backwards,at) at=at.prev end
				x,z=s.x,s.z
				for j=#backwards-1,1,-1 do
					local p=backwards[j]
					if not nav.clear(x,z,p[1],p[2]) then
						local corner=backwards[j+1]
						x,z=corner[1],corner[2]
						table.insert(out,{x,z})
					end
				end
				table.insert(out,{tx,tz})
				return out
			end
			for dx=-1,1 do
				for dz=-1,1 do
					if dx==0 and dz==0 then continue end
					if nav.open(x+dx,z+dz) and (dx*dz==0 or (nav.open(x+dx,z) and nav.open(x,z+dz))) then
						push(x+dx,z+dz,at.c+(dx*dz==0 and 1 or 1.414),at)
					end
				end
			end
		end
		return {}
	end
	return nav
end
return Paths
