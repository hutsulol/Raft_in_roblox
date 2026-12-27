-- Shared, client-only bank. Sound cues follow replicated hook state,
-- never raw mouse input. Inventory receipts alone play the bag sounds.
local sound=game:GetService("SoundService")
local cleanup=game:GetService("Debris")
local tween=game:GetService("TweenService")
local mill=script.Parent
local foley=require(mill.Foley)
local rng=Random.new()
local audio={}
local bank=Instance.new("Folder")
bank.Name="HookBank"
bank.Parent=sound
script.Destroying:Once(function() bank:Destroy() end)

-- Use identical takes and levels in Studio and Player.
local cues={
    Cast={3,.52},
    Plunge={2,.43},
    GetLog={2,.43},
    GetBarrel={2,.43},
    GetCompost={2,.43},
    GetPlastic={2,.43},
    GetLeaves={2,.43},
    Wood={2,.45},
    Plastic={2,.42},
    Leaves={2,.38},
    Compost={2,.40},
    Barrel={2,.46},
}
local takes={}
local preload={}
local function clip(name,uri)
    local s=Instance.new("Sound")
    s.Name=name
    if uri then s.SoundId=uri else foley.bind(s,name,mill:GetAttribute(name.."SoundId")) end
    s.RollOffMode=Enum.RollOffMode.Linear
    s.RollOffMinDistance=9
    s.RollOffMaxDistance=58
    s.Parent=bank
    table.insert(preload,s)
    return s
end
for group,spec in cues do
    local pool={}
    takes[group]=pool
    for i=1,spec[1] do
        local name="Foley"..group..i
        table.insert(pool,clip(name))
    end
end
-- Only the soft friction tails of these recordings, after the footfall.
-- Use the same mix in Studio and Player, even on machines with old local foley.
local rustle=clip("Rustle","rbxassetid://79309824403574")
local slide=clip("LineSlide","rbxassetid://74578674174161")
local fibre=clip("Fibre","rbxassetid://111184842233591")
task.spawn(foley.preload,preload)

local function fade(s)
    if s and s.Parent and s.IsPlaying then
        tween:Create(s,TweenInfo.new(.056),{Volume=0}):Play()
        cleanup:AddItem(s,.066)
    end
end
local function play(clip,tag,parent,volume,speed,offset,span,attack)
    if not clip or not clip.IsLoaded then return end
    local s=clip:Clone()
    s.Name="Hook"..tag
    s.PlaybackSpeed=speed
    s.Volume=if attack then 0 else volume
    if attack then
        local eq=Instance.new("EqualizerSoundEffect")
        eq.LowGain,eq.MidGain,eq.HighGain=-10,0,-5
        eq.Parent=s
    end
    if tag=="NetHit" then
        s.RollOffMinDistance=30
        s.RollOffMaxDistance=112
        s.RollOffMode=Enum.RollOffMode.InverseTapered
    elseif tag=="Plunge" then
        s.RollOffMinDistance=19
        s.RollOffMaxDistance=122
    end
    s.Parent=parent or sound
    foley.play(s,offset)
    if attack then tween:Create(s,TweenInfo.new(attack),{Volume=volume}):Play() end
    if span then task.delay(span,fade,s) end
    local length=if s.PlaybackRegionsEnabled then s.PlaybackRegion.Max-s.PlaybackRegion.Min else clip.TimeLength
    cleanup:AddItem(s,math.min(3,length/speed+.18))
    return s
end
local function cue(tag,at,gain,pitch,netSpan)
    local pool=takes[tag]
    local spec=cues[tag]
    if not pool then return end
    local speed=pitch*rng:NextNumber(.958,1.042)
    local level=spec[2]*gain*rng:NextNumber(.96,1.04)
    local best
    if #pool>0 then
        local i=rng:NextInteger(1,#pool)
        for k=1,#pool do
            local sample=pool[i]
            if sample.IsLoaded then
                best=sample
                if best~=pool.last then break end
            end
            i=i%#pool+1
        end
    end
    if best then
        pool.last=best
        if netSpan then return play(best,"NetHit",at,level,speed,0,netSpan) end
        return play(best,tag,at,level,speed)
    end
end

-- A small splash, a material impact and a short stretch of the wet rope.
-- All three follow the moving net and stop with it if the tile is removed.
local lastImpact=-1
function audio.netHit(kind,at)
    local camera=workspace.CurrentCamera
    if not camera or (camera.CFrame.Position-at.Position).Magnitude>112 then return end
    local heavy=kind=="Barrel" or kind=="Log"
    local now=time()
    local gain=if now-lastImpact<.12 then .75 else 1.65
    lastImpact=now
    cue(if kind=="Log" then "Wood" else kind,at,gain,if heavy then .91 else 1.12,.24)
    cue("Plunge",at,gain*(if heavy then .72 else .46),1.26,.29)
    play(fibre,"NetHit",at,.25*gain,rng:NextNumber(.74,.90),.06,.18,.018)
end

function audio.release(v)
    fade(v.tug)
    fade(v.grip)
    v.tug,v.grip=nil,nil
    v.pullAt=nil
end
function audio.cast(v,at,charge)
    audio.release(v)
    cue("Cast",at,.80+.24*charge,1.07-.1*charge)
end
function audio.entry(point)
    -- Remain at the entry point even if the player immediately reels in.
    local a=Instance.new("Attachment")
    a.Name="HookEntry"
    a.Position=point
    a.Parent=workspace.Terrain
    cue("Plunge",a,1,1)
    cleanup:AddItem(a,1.6)
end
function audio.stroke(v,at,pullAt,cycle,fraction,load)
    if not pullAt then
        if v.pullAt then audio.release(v) end
        return
    end
    if v.pullAt==pullAt and v.cycle==cycle then return end
    v.pullAt,v.cycle=pullAt,cycle
    -- Skip stale beats after replication stalls, never replay a backlog.
    local now=time()
    if fraction>.55 or now<(v.nextStroke or 0) then return end
    v.nextStroke=now+.34
    local weight=math.min(1,load/3)
    local speed=rng:NextNumber(.65,.78)-weight*.04
    local gain=(1+weight*.12)*rng:NextNumber(.94,1.05)
    v.tug=play(slide,"Slide",at,.30*gain,speed,rng:NextNumber(.052,.09),.26,.033)
    v.soft=not v.soft
    if v.soft then
        v.grip=play(rustle,"Grip",at,.15*gain,rng:NextNumber(.82,1.03),.15,.17,.025)
    else
        v.grip=play(fibre,"Grip",at,.23*gain,rng:NextNumber(.66,.84),.066,.15,.025)
    end
end

-- Drift can confirm up to six different objects on the same heartbeat.
-- One cue per object, irrespective of how many inventory units it awards.
local nextAt=0
function audio.pickup(kind)
    if not takes["Get"..kind] then return end
    local now=time()
    local delay=math.clamp(nextAt-now,0,.50)
    local step=math.round(delay/.10)
    nextAt=now+delay+.10
    local function receive()
        if bank.Parent then
            cue("Get"..kind,nil,if step==0 then 1 else .73,1+.035*step)
        end
    end
    if step==0 then receive() else task.delay(delay,receive) end
end
return audio
