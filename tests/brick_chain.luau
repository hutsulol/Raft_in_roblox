-- Run from project root with lune run tests/brick_chain.luau.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local function extract(file, from, untilText)
	local source = fs.readFile("src/ServerScriptService/" .. file .. ".server.lua")
	local first = assert(source:find(from,1,true))
	local last = assert(source:find(untilText,first,true))
	return source:sub(first,last-1)
end

local recipes = luau.load(extract("InventoryCrafting","local recipes =", "local function currentDay")
	.. "\nreturn recipes", {environment={
		rs={WaitForChild=function() return {TextureId=""} end},
		metalHook={reach=120,rate=1.4,durability=250},
	}})()
local byName = {}
for _,r in recipes do byName[r.name]=r end
local wet, furnace = byName.Wet_Brick, byName.Raft_smelter
assert(wet.craftType=="resource" and wet.costs.Sand==1 and wet.costs.Clay==1)
assert(furnace.craftType=="placeable" and furnace.costs.Dry_Brick==6)
assert(not furnace.costs.Stone and not furnace.costs.Log)

-- Shared motion, state of the material, and arrival must align at every stroke.
local press = require("../src/ReplicatedStorage/OceanGear/ClayPress")
assert(press.hits==4 and press.duration>6)
assert(press.flight+press.pack<.4 and press.pack<press.flight)
local function near(a,b) assert(math.abs(a-b)<.00001) end
local function hatchAt(t) return select(3,press.motion(t)) end
for i=1,4 do
    local hit=press.impact(i)
    local opens,closes=press.hatchWindow(i)
    near(press.motion(hit-.7),0)
    near(press.motion(hit),1)
    near(hatchAt(opens),0)
    assert(hatchAt(opens+.1)>0 and hatchAt(opens+.1)<1)
    near(hatchAt(hit),1)
    near(hatchAt(hit+press.flight),1)
    assert(hatchAt(closes+.1)>0 and hatchAt(closes+.1)<1)
    near(hatchAt(hit+.5),0)
    near(hatchAt(hit+press.spacing*.75),0)
    near(press.motion(hit+.87),0)
    near(press.feed(hit+.25),(1-i/4)^.68)
    near(press.level(hit+press.flight),(i-1)/4)
    near(press.level(hit+press.flight+press.pack*.5),(i-.5)/4)
    near(press.level(hit+press.flight+press.pack),i/4)
end
near(press.spread(press.flight),0)
near(press.spread(press.flight+.065),1)
near(press.spread(press.flight+.22),0)
local prev,wasOpen,cycles=0,false,0
for frame=0,math.ceil(press.duration*120) do
    local t=frame/120
    local amount=press.level(t)
    local hatch=hatchAt(t)
    assert(hatch>=0 and hatch<=1)
    if hatch>0 and not wasOpen then cycles+=1 end
    wasOpen=hatch>0
    assert(amount>=prev and amount<=1)
    prev=amount
end
assert(cycles==press.hits and not wasOpen)
local s,turn,hatch=press.motion(press.duration)
near(s,0)
near(turn,4)
near(hatch,0)
near(press.level(press.duration),1)

-- Exercise the production trigger with a fake clock and no DataStore.
local available,busy,notice,ended,issued
local amount=2
local mock={Enabled=true}
local player={GetAttribute=function() return "Compost" end,Character={FindFirstChildOfClass=function() end}}
local api={
    RemoveResourceFromInventory=function(p,k,n)
        assert(p==player and k=="Compost" and n==1)
        if amount==0 then return 0 end
        amount-=1
        return 1
    end,
    SendInventory=function() end,
}
local cycle=luau.load(extract("OceanGear","local function cycle(p)","press.Triggered:Connect(cycle)").."\nreturn cycle",{
    environment={_G=api,press=mock,ClayPress=press,cargo={types={Compost=true}},
        user=function() return {Position=0} end,
        att={WorldPosition=setmetatable({},{__sub=function() return {Magnitude=3} end})},
        msg=function(_,text) notice=text end,
        workspace={GetServerTimeNow=function() return 100 end},
        freeSpot=function() return available end,
        pour=function(m,t) assert(m==available) near(t,100.48) busy=m end,
        mill={SetAttribute=function() end},
        request={FireAllClients=function(_,name) issued=name end},
        task={delay=function(t,f) near(t,press.duration+.48) ended=f end}
    },
})()
cycle(player)
assert(notice and amount==2 and mock.Enabled)
available={}
cycle(player)
assert(busy==available and issued=="ClayDrop" and amount==1 and not mock.Enabled)
cycle(player)
assert(amount==1)
ended()
assert(mock.Enabled)
print("Brick recipes, four strokes, feed compression, gradual filling, occupied deck and busy press OK")
