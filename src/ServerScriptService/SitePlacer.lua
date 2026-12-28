local Layout = require(script.Parent.SiteLayout)
local Placer = {}
local C,V = CFrame.new,Vector3.new

local function meshParts(def, storage)
	local src = storage:FindFirstChild(def.name,true)
	if not src then return end
	local parts = {}
	for name in def.meshTexture do
		local part = src:FindFirstChild(name,true)
		if not part or not part:IsA("MeshPart") then
			warn("[Постройки] Нет "..def.name.."/"..name..", показаны коллайдеры")
			return
		end
		parts[name]=part
	end
	return parts
end

function Placer.build(def,origin,storage)
	local model = Instance.new("Model")
	model.Name,model.ModelStreamingMode = def.name,Enum.ModelStreamingMode.Atomic
	local mesh = meshParts(def,storage or game:GetService("ServerStorage"))
	for name,part in mesh or {} do
		local p = part:Clone()
		for _,child in p:GetChildren() do
			if not child:IsA("SurfaceAppearance") then child:Destroy() end
		end
		p.Anchored,p.CanCollide=true,false
		p.CanTouch,p.CanQuery=false,false
		p.CastShadow=p.Size.Magnitude>10 and not name:match("^Move_")
		p.CFrame=origin*C(table.unpack(def.centers[name]))
		p.Parent=model
	end
	local function solid(name,cf,size)
		local p = Instance.new(name=="Ladder" and "TrussPart" or "Part")
		p.Name,p.Anchored,p.CanTouch,p.CastShadow=name,true,false,false
		p.Size,p.CFrame=size,origin*cf
		p.Transparency=mesh and 1 or .18
		p.Material,p.Color=Enum.Material.Wood,Color3.fromRGB(142,101,69)
		p.Parent=model
		return p
	end
	local boxes,stairs,ladders=Layout.geometry(def)
	local cage
	for _,slot in def.loot or {} do
		if slot.kind=="captive" then cage=slot.p end
	end
	local base
	for i,b in boxes do
		if math.min(b[4],b[5],b[6])<=0 then continue end
		local name="Box_"..i
		if cage and b[1]==cage[1] and b[3]==cage[3] then
			-- Габарит клетки сплошной в JSON. Внутри нужен свободный объём под пленного.
			local cf=C(b[1],b[2],b[3])*CFrame.Angles(0,-math.rad(b[7]),0)
			for _,side in {-1,1} do
				solid("Cage",cf*C(side*(b[4]-.25)/2,0,0),V(.25,b[5],b[6]))
				solid("Cage",cf*C(0,0,side*(b[6]-.25)/2),V(b[4],b[5],.25))
			end
			continue
		end
		-- В GLB положительный угол от X к Z, в CFrame наоборот.
		local p=solid(name,C(b[1],b[2],b[3])*CFrame.Angles(0,-math.rad(b[7]),0),V(b[4],b[5],b[6]))
		base=base or p
	end
	if stairs then
		local x,a,b,h,w=table.unpack(stairs)
		local cf=C(x,h/2,(a+b)/2)*CFrame.Angles(-math.atan2(h,b-a),0,0)*C(0,-.15,0)
		solid("Stairs",cf,V(w,.3,math.sqrt(h*h+(b-a)^2)))
	end
	for _,l in ladders do
		local x,z,a,b=table.unpack(l)
		local height=math.ceil((b-a)/2)*2
		local ladder=solid("Ladder",C(x,b-height/2,z),V(2,height,2))
		ladder.CanTouch=true
	end
	for _,pos in def.lights or {} do
		local at=Instance.new("Attachment")
		at.Position=base.CFrame:PointToObjectSpace(origin*V(table.unpack(pos)))
		at.Parent=base
		local light=Instance.new("PointLight")
		light.Enabled,light.Shadows,light.Range=false,false,16
		light.Brightness,light.Color=1.5,Color3.fromRGB(255,182,98)
		light.Parent=at
		light:AddTag("IslandSiteLight")
	end
	model:SetAttribute("Imported",mesh~=nil)
	return model
end
return Placer
