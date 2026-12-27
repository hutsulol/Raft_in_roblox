-- Phase in shared server seconds, including clients which join during a front.
local function smooth(x)
    x=math.clamp(x,0,1)
    return x*x*(3-2*x)
end
local function auto(t)
    local s=(t-(workspace:GetAttribute("SeaEpoch") or t))%240
    return smooth((s-130)/24)*(1-smooth((s-210)/24))
end
return function(t)
    local mode=workspace:GetAttribute("SeaWeather")
    local target=if mode=="Storm" then 1 elseif mode=="Calm" then 0 else auto(t)
    -- Only automatic fronts fade at night. Keep the explicit Studio storm test.
    if mode~="Storm" then
        local hour=game.Lighting.ClockTime
        local day=smooth((hour-5)/2)*(1-smooth((hour-17.5)/2))
        target*=.055+.945*day
    end
    local a=smooth((t-(workspace:GetAttribute("FrontAt") or 0))/5)
    return target*a+(workspace:GetAttribute("FrontFrom") or 0)*(1-a)
end
