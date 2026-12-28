-- Стенд R15. Те же локальные системы суставов, что у клиента.
local fs,luau,rb = require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local C,V=rb.CFrame.new,rb.Vector3.new
local env=table.clone(rb)
env.script={Parent={WaitForChild=function(_,key) return key end}}
env.require=function(key) return assert(env[key],key) end
for _,name in {"WeaponMotion","ArmMotion","ArmR15"} do
	env[name]=luau.load(fs.readFile("src/ReplicatedStorage/"..name..".lua"),{environment=env,injectGlobals=true})()
end
local M={motion=env.ArmR15,sizes={normal={1,1,1},slim={.7,1,.91},large={1.3,1.3,1.3},small={.7,.7,.7},Rthro={.81,1.17,1.28}}}
function M.rig(size)
	local x,y,h=table.unpack(M.sizes[size])
	local j={Root={C(0,-y,0),C(0,-.2*y,0)},Waist={C(0,.2*y,0),C(0,-.8*y,0)},Neck={C(0,.8*y,0),C(0,-.5*y,0)}}
	local grips={}
	for _,side in {"Right","Left"} do
		local sign=side=="Right" and 1 or -1
		j[side.."Shoulder"]={C(sign*x,.563*y,0),C(-sign*.5*x,.364*h,0)}
		j[side.."Elbow"]={C(0,-.364*h,0),C(0,.38*h,0)}
		j[side.."Wrist"]={C(0,-.38*h,0),C(0,.18*h,0)}
		grips[side]=V(0,-.08*h,size=="Rthro" and -.06 or 0)
	end
	return M.motion.bind(j,grips),grips
end
local rig=M.rig("normal")
function M.pose(d,m,a)
	local f=d and M.motion.sample(rig,d,m,a) or M.motion.spear(rig,a)
	for _,n in {"Right","Left"} do
		local x=(n=="Right" and 1 or -1)*.5
		f.parts[n.."UpperLeg"]=C(x,-1.411,0)
		f.parts[n.."LowerLeg"]=C(x,-2.285,0)
		f.parts[n.."Foot"]=C(x,-2.86,-.1)
	end
	return f
end
return M
