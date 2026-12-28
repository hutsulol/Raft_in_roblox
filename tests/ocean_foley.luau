-- Lune test for ordered cue regions, material dispatch, hook clones and late starts.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local roblox=require("@lune/roblox")
local serde=require("@lune/serde")
local dir="src/ReplicatedStorage/OceanGear/"
local ranges=serde.decode("json",fs.readFile("sounds/tidemill/ranges.json"))
local code=fs.readFile(dir.."Foley.lua")
local foley=luau.load(code,{environment={NumberRange=roblox.NumberRange}})()
local events,seen={},{}
local source={}
local function nothing() end
local function obj(class)
    local o={ClassName=class,IsLoaded=true,TimeLength=.6,Playing=false}
    function o:Stop() self.TimePosition=0 self.IsPlaying=false end
    function o:Play()
        if self.PlaybackRegionsEnabled then
            local r=self.PlaybackRegion
            assert(self.TimePosition>=r.Min and self.TimePosition<r.Max)
        end
        table.insert(events,{self.Name,self.SoundId,self.TimePosition})
        self.IsPlaying=true
    end
    function o:Clone() return table.clone(self) end
    if class=="Sound" then table.insert(source,o) end
    return o
end
local expected={}
local ids={}
local count=0
for bank,spec in ranges do
    for name,pair in spec.regions do
        local s=obj("test")
        foley.bind(s,name)
        ids[bank]=ids[bank] or s.SoundId
        assert(s.SoundId==ids[bank])
        local region=s.PlaybackRegion
        assert(math.abs(pair[1]-region.Min)<.00001 and math.abs(pair[2]-region.Max)<.00001)
        assert(pair[2]<=spec.duration and pair[1]>0 and pair[2]-pair[1]>.3)
        foley.play(s,.15)
        assert(math.abs(s.TimePosition-(region.Min+.15))<1e-5)
        s:Stop()
        foley.play(s,region.Max-region.Min+.001)
        assert(not s.IsPlaying,"Late cue ran into next take")
        expected[s.SoundId..":"..tostring(region.Min)]=name
        count+=1
    end
end
assert(count==52 and ids.Hook~=ids.Press)
for _,id in ids do assert(id:match("^rbxassetid://%d+$"),"Expected Roblox audio") end
local rng={}
function rng:NextNumber(a,b) return ((a or 0)+(b or 1))/2 end
function rng:NextInteger(a) return a end
local clay=luau.load(fs.readFile(dir.."ClayPress.lua"),{environment={Enum=roblox.Enum,Vector3=roblox.Vector3,CFrame=roblox.CFrame,script={}}})()
local mill={WaitForChild=function(_,n) return n end,GetScale=function() return .94 end,GetAttribute=nothing}
local service={AddItem=nothing,Create=function() return {Play=nothing} end}
local env={
    Enum=roblox.Enum,Vector3=roblox.Vector3,CFrame=roblox.CFrame,
    Instance={new=obj},Random={new=function() return rng end},TweenInfo={new=nothing},
    game={GetService=function() return service end},workspace={Terrain={}},
    time=function() return 5 end,task={spawn=nothing,delay=nothing},
    script={Parent=mill,Destroying={Once=nothing}},require=function(m) return m=="ClayPress" and clay or foley end,
}
local press=fs.readFile(dir.."CoinDrop.lua")
press=press:sub(1,press:find("local rgb=",1,true)-1)..press:sub(press:find("local function pressAudio",1,true),press:find("function CoinDrop.attach",1,true)-1).."return pressAudio,CoinDrop.plan"
local setup,plan=luau.load(press,{environment=env})()
local score=setup(mill,{})
assert(#source==37)
for _,material in {"Log","Barrel","Plastic","Compost","Leaves"} do
    table.clear(events)
    local emit=score(plan(10,123),true,material)
    for t=0,300 do emit(t/60) end
    local dispatched={}
    for _,event in events do assert(event[2]==ids.Press) dispatched[event[1]]=true end
    for _,name in {"Hydraulic","Stamp","Latch","Shut","Spill","Clink","Pickup","Purse",if material=="Log" then "Wood" else material} do
        -- компост не даёт монет, поэтому монетных звуков у него нет
        local coin=name=="Spill" or name=="Clink" or name=="Pickup" or name=="Purse"
        assert((dispatched["Press"..name]==true)==not (coin and material=="Compost"),material.." "..name)
    end
end
local hook=luau.load(fs.readFile(dir.."HookAudio.lua"),{environment=env})()
assert(#source==55)
for _,s in source do
    if s.PlaybackRegionsEnabled then
        local name=assert(expected[s.SoundId..":"..tostring(s.PlaybackRegion.Min)])
        assert(not seen[name],name)
        seen[name]=true
    end
end
for _,name in expected do assert(seen[name],name) end
table.clear(events)
hook.cast({},nil,.8)
hook.entry(roblox.Vector3.zero)
hook.pickup("Log")
assert(#events==3)
for _,e in events do assert(e[2]==ids.Hook) end
table.clear(events)
for _,isSoft in {true,false} do
    hook.stroke({soft=isSoft},nil,1,1,.1,1)
end
assert(#events==4,"Both slide and both grip variants must remain audible")
print("PASS: all 52 takes, five material timelines, clamped seeking, cast, splash, pickup and both reel layers")
