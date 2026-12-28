-- Общая загрузка для покадровых проверок и запекания. Суставы штатного R6.
local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local C = rb.CFrame.new
local env = table.clone(rb)
env.script = {Parent={WaitForChild=function(_,key) return key end}}
env.require = function(key) return assert(env[key],key) end
for _, name in {"WeaponMotion","ArmMotion"} do
	env[name] = luau.load(fs.readFile("src/ReplicatedStorage/"..name..".lua"),{environment=env,injectGlobals=true})()
end
local rig = {r6=true, k=1, floor=3, j={
	Root={C(),C()}, Neck={C(0,1,0),C(0,-.5,0)},
	LeftShoulder={C(-1,.5,0),C(.5,.5,0)}, RightShoulder={C(1,.5,0),C(-.5,.5,0)},
	LeftHip={C(-1,-1,0),C(-.5,1,0)}, RightHip={C(1,-1,0),C(.5,1,0)},
}}
return function(d,m,a)
	local frame = env.ArmMotion.sample(d,m,a)
	frame.parts = env.WeaponMotion.solve(rig,frame.pose,true).parts
	return frame
end
