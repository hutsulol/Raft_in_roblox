-- Run with Lune from the repository root. Exercises the actual creditPlayer code.
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local globals = {}
luau.load(fs.readFile('src/ServerScriptService/Quests/QuestCatalog.server.lua'), {environment={_G=globals}})()
local quest = globals.QuestCatalog.get('onboarding_beet')
local player = {Name='BeetRegression'}
local state = {active={}, unlocked={onboarding_beet=true}, permanentlyCompleted={}, pendingRewards={}}
local function reset(progress)
 state.active.onboarding_beet={progress=progress,tracked=true}
 state.permanentlyCompleted={};state.pendingRewards={}
end
local source=fs.readFile('src/ServerScriptService/Quests/QuestState.server.lua')
local start=assert(source:find('local function creditPlayer',1,true))
local finish=assert(source:find('local sharedEventCache',start,true))
local credit=luau.load(source:sub(start,finish-1)..'\nreturn creditPlayer', {environment={
 _G=globals,states={[player]=state},isIssued=function() return true end,
 markDirty=function() end,schedulePush=function() end,openNextInChain=function() end,fixReward=function() end,
 CHAIN_AFTER_REWARD={},RESUME_AFTER={},RESUME_THOUGHT={},
}})()
reset({0,0})
credit(player,'planted:Beet',1)
assert(state.active.onboarding_beet.progress[1]==1)
assert(state.active.onboarding_beet.tracked and not state.pendingRewards.onboarding_beet)
credit(player,'harvested:Potato',1)
assert(not state.pendingRewards.onboarding_beet)
credit(player,'harvested:Beet',1)
assert(state.pendingRewards.onboarding_beet and state.permanentlyCompleted.onboarding_beet)
assert(not state.active.onboarding_beet.tracked)
credit(player,'harvested:Beet',1)
assert(state.active.onboarding_beet.progress[2]==1)
-- A saved active quest from the one-objective catalog has no second slot.
reset({1})
credit(player,'harvested:Beet',1,true)
assert(state.pendingRewards.onboarding_beet)
assert(quest.objectives[2].shared)
-- Syntax-compile every edited script without requiring a Roblox environment.
for _,path in {'src/ServerScriptService/PlanterService.server.lua','src/StarterPlayerScripts/Quests/BeetQuestHint.client.lua'} do
 luau.load(fs.readFile(path))
end
print('PASS: planting stays active; potato ignored; ripe beet completes once; saved active progress and shared harvest supported')
