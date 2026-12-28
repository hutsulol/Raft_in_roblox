-- Консервативная капсула: цилиндр r=1, h=5. Сетка 0,5, перепад шага до 1.
-- Центр предмета занят самим предметом. Нужна позиция обыска с прямым лучом.
local defs=require("../src/ServerScriptService/DenDefs")
local layout=require("../src/ServerScriptService/SiteLayout")
local errors={}
local function check(d)
	local boxes,ramp,ladders=layout.geometry(d)
	local grid={}
	local function add(b,solid)
		local x,y,z,w,h,l,yaw=table.unpack(b)
		if math.min(w,h,l)<=0 then return end
		local c,s=math.cos(math.rad(yaw)),math.sin(math.rad(yaw))
		local function dist(px,pz)
			local dx,dz=px-x,pz-z
			local a=math.max(0,math.abs(dx*c+dz*s)-w/2)
			local b=math.max(0,math.abs(dz*c-dx*s)-l/2)
			return a*a+b*b
		end
		local object={dist=dist,low=y-h/2,high=y+h/2,floor=not solid and h<=1 and w>=2 and l>=2}
		local r=math.ceil((w+l)*.5+2)
		for a=math.floor(x-r),math.ceil(x+r) do
			for b=math.floor(z-r),math.ceil(z+r) do
				if dist(a+.5,b+.5)>3 then continue end
				local k=a*200+b
				grid[k]=grid[k] or {}
				table.insert(grid[k],object)
			end
		end
	end
	for _,b in boxes do add(b) end
	for _,l in ladders do add({l[1],(l[3]+l[4])/2,l[2],2,l[4]-l[3],2,0},true) end
	local function near(x,z) return grid[math.floor(x)*200+math.floor(z)] or {} end
	local function slope(x,z)
		if not ramp then return end
		local a,b,c,h,w=table.unpack(ramp)
		if math.abs(x-a)<=w/2 and z>=b and z<=c then return (z-b)*h/(c-b) end
	end
	local function clear(x,y,z)
		for _,b in near(x,z) do
			if b.high>y+.06 and b.low<y+5 and b.dist(x,z)<.999 then
				if not b.floor or b.high>y+1.01 then return false end
			end
		end
		local h=slope(x,z)
		return not h or h<=y+.1 or h>y+5.4
	end
	for i,p in layout.posts(d) do
		if not clear(table.unpack(p)) then table.insert(errors,d.name.." пост "..i) end
	end
	local camp=d.name=="Camp_Small"
	local queue,visited={},{}
	local function visit(x,y,z)
		if math.abs(x)>32 or z>15 or z< -35 then return end
		-- Старт снаружи, обойти проверку ворот вдоль внешнего периметра нельзя.
		if not camp and (math.abs(x)>28 or z< -27 and math.abs(x)>4.5 or z>14) then return end
		local k=x*40000+z*200+math.round(y*2)
		if visited[k] then return end
		visited[k]=true
		if clear(x,y,z) then table.insert(queue,{x,y,z}) end
	end
	if not camp then
		for x=-4.5,4.5,.5 do assert(clear(x,0,-27.6),d.name.." ворота") end
	end
	visit(0,0,camp and -16 or -31)
	local head=1
	local rear=false
	while queue[head] do
		local px,y,pz=table.unpack(queue[head])
		head+=1
		if px==19 and pz==14 then rear=true end
		for _,delta in {{.5,0},{-.5,0},{0,.5},{0,-.5}} do
			local x,z=px+delta[1],pz+delta[2]
			if y<=1 then visit(x,0,z) end
			local h=slope(x,z)
			if h and math.abs(y-h)<=1.01 then visit(x,h,z) end
			for _,b in near(x,z) do
				if b.floor and math.abs(y-b.high)<=1.01 and b.dist(x,z)<.001 then visit(x,b.high,z) end
			end
		end
		for _,l in ladders do
			if math.abs(y-l[3])>.1 or math.abs(px-l[1]-2)>.26 or math.abs(pz-l[2])>.25 then continue end
			local free=true
			for t=y,l[4],.5 do if not clear(px,t,pz) then free=false break end end
			if free then
				for j=0,3 do
					local x=px+j*.5
					if not clear(x,l[4],pz) then break end
					for _,b in near(x,pz) do
						if b.floor and math.abs(b.high-l[4])<.1 and b.dist(x,pz)<.001 then visit(x,l[4],pz) end
					end
				end
			end
		end
	end
	assert(camp or rear)
	for i,slot in d.loot do
		local x,y,z=table.unpack(slot.p)
		local target
		local best=math.huge
		for _,b in near(x,z) do
			local dist=b.dist(x,z)+math.abs(y-b.low)
			if dist<best then best,target=dist,b end
		end
		local hit=y+math.min(2,(target.high-target.low)*.8)
		local ok=false
		for _,point in queue do
			local a,b,c=table.unpack(point)
			if (a-x)^2+(c-z)^2+(b+3-hit)^2>35.9 then continue end
			local blocked=false
			for t=0,1,.04 do
				local u,v,w=a+(x-a)*t,b+4+(hit-b-4)*t,c+(z-c)*t
				for _,box in near(u,w) do
					if box~=target and box.low<v and box.high>v and box.dist(u,w)==0 then blocked=true break end
				end
				if blocked then break end
			end
			if not blocked then ok=true break end
		end
		if not ok then table.insert(errors,d.name.." "..i.." "..slot.kind) end
	end
	print(d.name,#queue,#d.loot)
end
for _,d in defs do check(d) end
assert(#errors==0,table.concat(errors,", "))
print("OK проходы, обыск и посты")
