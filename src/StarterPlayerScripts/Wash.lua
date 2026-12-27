-- Shared height lookup for splash and hook effects.
local foam=Color3.fromRGB(225,252,249)
local Wash={}

-- Roblox sorts transparent geometry using its bounds. Keep them centred
-- on the near pivot even as the shore splits or old wake arcs disappear.
-- These tiny, fully transparent end faces are outside the visible effect.
function Wash.stabilize(mesh,extent)
	local blank=mesh:AddUV(Vector2.zero)
	local zero=mesh:AddColor(foam,0)
	for _,sign in {-1,1} do
		local p=Vector3.one*(sign*extent)
		local a=mesh:AddVertex(p)
		local b=mesh:AddVertex(p-Vector3.xAxis*sign)
		local c=mesh:AddVertex(p-Vector3.zAxis*sign)
		local f=mesh:AddTriangle(a,b,c)
		mesh:SetFaceUVs(f,{blank,blank,blank})
		mesh:SetFaceColors(f,{zero,zero,zero})
	end
end
return Wash
