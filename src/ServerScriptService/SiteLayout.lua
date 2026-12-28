-- Поправки физики, не меняющие GLB. Координаты в системе BuildingOrigin.
local Layout = {DENS_ENABLED=false}
Layout.dens = {"Den_Shanty","Den_Store","Den_Tower","Den_Villa","Den_Wreck"}
Layout.homes = {"Home_Ebb","Home_Fangs","Home_Jaws","Home_MangoBowl","Home_Neck"}
Layout.business = {stone="quarry",rope="ropewalk",smoked="smokehouse",juice="juicery",salt="saltworks"}

function Layout.pick(island, seed, previous)
	local h = seed % 2147483647
	for i=1,#island do h=(h*131+island:byte(i))%2147483647 end
	local index = h%5+1
	if Layout.dens[index]==previous then index=(index+math.floor(h/5)%4)%5+1 end
	return Layout.dens[index], h
end

-- x, начало и конец по Z, высота, ширина. Уклон соответствует ступеням GLB.
local stairs = {
	Den_Wreck={10.4,-17.3,-7.2,9.6,4.6},
	Den_Shanty={-4.5,-17,-10.4,6.2,4.8},
	Den_Villa={-15.6,-5,8.5,13.2,4},
}
local fixes = {
	Camp_Small={[4]={-4.2,0,-10}},
	Den_Shanty={[3]={13.2,0,-9},[4]={-2,0,-18}},
	Den_Store={[1]={3,0,-13},[3]={10.2,2.4,-14.5}},
	Den_Tower={[4]={6,0,-8.4}},
}
function Layout.posts(def)
	local posts = table.clone(def.guardPosts)
	for i,p in fixes[def.name] or {} do posts[i]=p end
	return posts
end

function Layout.geometry(def)
	local boxes = table.clone(def.colliders)
	local ladders = {}
	local function ladder(x,z,bottom,top)
		table.insert(ladders,{x,z,bottom,top})
	end
	if def.name=="Camp_Small" then
		ladder(-12.6,10.3,0,10)
	elseif def.guardPosts then
		local tower = def.guardPosts[#def.guardPosts-3]
		ladder(tower[1]-(def.name=="Den_Store" and .8 or 0),-13.7,0,13)
		for i,b in boxes do
			if b[3]==-27.6 and b[4]==3 then
				boxes[i]=table.clone(b)
				boxes[i][4]=1.4 -- 12,4 между осями, 11 в свету
			end
		end
		-- У экспорта есть только перед и начало боковин. Оставляем лаз шириной 6 с тыла.
		table.insert(boxes,{29.3,3.3,6.5,1.5,6.6,15,0})
		table.insert(boxes,{-29.3,3.3,4.5,1.5,6.6,19,0})
		table.insert(boxes,{-7,3.3,13.6,46,6.6,.8,0})
		table.insert(boxes,{26,3.3,13.6,8,6.6,.8,0})
		if def.name=="Den_Store" then
			boxes[66]={10.4,1.5,1.8,2.2,3.1,2.2,0}
		elseif def.name=="Den_Tower" then
			-- Боковой сход с лестницы на втором этаже, проём под выбитым окном.
			boxes[30]={5.8,12.4,8.05,4,.05,1.3,-180}
			ladder(3.4,10.5,0,12.4)
			ladder(3.4,10.5,12.4,23.8)
			table.insert(boxes,{7.75,12.2,10.8,2.5,.4,2.6,0})
		elseif def.name=="Den_Shanty" then
			ladder(-15.4,8,0,11)
		elseif def.name=="Den_Wreck" then
			ladder(-3,3.6,9.6,18.5)
			-- Перила в JSON перекрывают верх корабельного трапа.
			boxes[6]={13.35,10.9,-7.4,1.3,2.6,.5,0}
		end
	end
	return boxes, stairs[def.name], ladders
end
return Layout
