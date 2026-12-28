-- Те же подошвы, прыжки, реквизит и переходы, что на катере.
local fs,luau = require("@lune/fs"),require("@lune/luau")
local checks = fs.readFile("tests/worker_poses.luau")
local i = assert(checks:find("local motion,V",1,true))
local install = [=[
luau.load(fs.readFile("src/ServerScriptService/BusinessClips.lua"),{environment=env,injectGlobals=true})()(env.WorkerClips)
]=]
local source = checks:sub(1,i-1)..install..checks:sub(i)
-- Проверяем новые клипы и переходы между занятиями смены.
source = source:gsub("for k in motion.clips do table.insert%(names,k%) end",[=[
for k,v in motion.clips do
	if v.business or table.find({"Walk","Carry","Lift","Lower","Wave","LoaderJoyB","MechanicJoyA","Cower"},k) then
		table.insert(names,k)
	end
end
]=])
luau.load(source,{environment={require=require},injectGlobals=true})()
