-- Region times are absolute seconds in the uploaded TideMill WAVs.
-- Leave the gaps between takes outside the engine playback regions.
local press="rbxassetid://106887339428360"
local hook="rbxassetid://107540919531102"
local takes={
    FoleyFeed1={press,0.08,0.701361},
    FoleyFeed2={press,0.891361,1.494444},
    FoleyFeed3={press,1.684444,2.271361},
    FoleyHydraulic1={press,2.461361,3.364649},
    FoleyHydraulic2={press,3.554649,4.483946},
    FoleyHydraulic3={press,4.673946,5.577234},
    FoleyStamp1={press,5.767234,6.568594},
    FoleyStamp2={press,6.758594,7.577075},
    FoleyStamp3={press,7.767075,8.536145},
    FoleyWood1={press,8.726145,9.291905},
    FoleyWood2={press,9.481905,10.009728},
    FoleyPlastic1={press,10.199728,10.774966},
    FoleyPlastic2={press,10.964966,11.566281},
    FoleyLeaves1={press,11.756281,12.363401},
    FoleyLeaves2={press,12.553401,13.136803},
    FoleyCompost1={press,13.326803,13.976712},
    FoleyCompost2={press,14.166712,14.816621},
    FoleyBarrel1={press,15.006621,15.844785},
    FoleyBarrel2={press,16.034785,16.841973},
    FoleyLatch1={press,17.031973,17.719819},
    FoleyLatch2={press,17.909819,18.51678},
    FoleyShut1={press,18.70678,19.402268},
    FoleyShut2={press,19.592268,20.257438},
    FoleySpill1={press,20.447438,20.862744},
    FoleySpill2={press,21.052744,21.475918},
    FoleySpill3={press,21.665918,22.089093},
    FoleySpill4={press,22.279093,22.728594},
    FoleyClink1={press,22.918594,23.308821},
    FoleyClink2={press,23.498821,23.902766},
    FoleyClink3={press,24.092766,24.459478},
    FoleyClink4={press,24.649478,25.030204},
    FoleyPickup1={press,25.220204,25.578299},
    FoleyPickup2={press,25.768299,26.126395},
    FoleyPickup3={press,26.316395,26.67449},
    FoleyPurse1={press,26.86449,27.654444},
    FoleyPurse2={press,27.844444,28.598753},
    FoleyPurse3={press,28.788753,29.624785},
    FoleyCast1={hook,0.08,0.704807},
    FoleyCast2={hook,0.894807,1.485306},
    FoleyCast3={hook,1.675306,2.236168},
    FoleyPlunge1={hook,2.426168,3.582449},
    FoleyPlunge2={hook,3.772449,4.843469},
    FoleyGetLog1={hook,5.033469,5.43449},
    FoleyGetLog2={hook,5.62449,6.02551},
    FoleyGetBarrel1={hook,6.21551,6.639773},
    FoleyGetBarrel2={hook,6.829773,7.230794},
    FoleyGetCompost1={hook,7.420794,7.821814},
    FoleyGetCompost2={hook,8.011814,8.412834},
    FoleyGetPlastic1={hook,8.602834,9.027098},
    FoleyGetPlastic2={hook,9.217098,9.618118},
    FoleyGetLeaves1={hook,9.808118,10.209138},
    FoleyGetLeaves2={hook,10.399138,10.823401},
}

local Foley={}
function Foley.bind(sound,name,override)
    if override then
        sound.SoundId=override
        return
    end
    local take=assert(takes[name],"Unknown TideMill sound: "..name)
    sound.SoundId=take[1]
    sound.PlaybackRegion=NumberRange.new(take[2],take[3])
    sound.PlaybackRegionsEnabled=true
end

-- Sound:Stop() resets the cursor. A late start must stay inside this take.
function Foley.play(sound,offset)
    local cursor=offset or 0
    if sound.PlaybackRegionsEnabled then
        local region=sound.PlaybackRegion
        cursor+=region.Min
        if cursor>=region.Max then return end
    end
    sound.TimePosition=cursor
    sound:Play()
end

function Foley.preload(sounds)
    local ok,err=pcall(function()
        game:GetService("ContentProvider"):PreloadAsync(sounds,function(id,status)
            if status~=Enum.AssetFetchStatus.Success then
                warn("[TideMill] Failed to load audio",id,status.Name)
            end
        end)
    end)
    if not ok then warn("[TideMill] Audio preload",err) end
end
return Foley

