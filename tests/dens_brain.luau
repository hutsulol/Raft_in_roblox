-- Как в pirate_island_brain, кадр ИИ без физического движка.
local brain=require("../src/ServerScriptService/PirateIslandBrain")
local config=require("../src/ReplicatedStorage/PirateIslandDefs").COMBAT
local function guard(x)
	return {site=true,checked={},name="Дозорный",track=0,x=x,y=3,z=0,
		home={x=x,y=3,z=0},detected=false}
end
local env={los=function() return true end,safe=function() return true end,random=math.random}
local lookout,sleeper=guard(0),guard(60)
lookout.ranged,lookout.detected,lookout.lookout=true,true,true
lookout.y,lookout.home.y=16,16
sleeper.sleeping=true
local players={{x=3,y=3,z=-20,id=1}}
local crew={lookout,sleeper}
brain.step(env,1,crew,players,{},config)
assert(sleeper.message and not sleeper.order.move and not sleeper.detected)
sleeper.sleeping=false
brain.step(env,3,crew,players,{},config)
assert(sleeper.detected and sleeper.order.caller==lookout.name)
local climber=guard(1)
climber.home.y=16
brain.step(env,2,{climber},{},{},config)
assert(climber.order.path and climber.order.path.y==16 and not climber.order.move)
local top={x=1,y=16,z=0,climb=true}
climber.route={goal=climber.home,at=1,top}
brain.step(env,2.2,{climber},{},{},config)
assert(climber.order.move==top)
climber.y=16
brain.step(env,4,{climber},{},{},config)
assert(not climber.order.move and not climber.route)
print("OK тревога с вышки, сон и вертикальная точка пути")
