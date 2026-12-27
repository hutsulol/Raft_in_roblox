-- The saved clock counts seconds from sunrise. Night has its own speed.
local Clock = { day = 380, night = 120 }
Clock.duration = Clock.day + Clock.night

-- Sleep acceleration ends exactly at sunrise, including a frame spanning it.
-- Return unwrapped seconds so the server can count completed days.
function Clock.advance(seconds, elapsed, rate)
    if rate > 1 and seconds >= Clock.day then
        local asleep = math.min(elapsed, (Clock.duration - seconds) / rate)
        return seconds + asleep * rate + (elapsed - asleep)
    end
    return seconds + elapsed * rate
end

function Clock.hourAt(seconds)
    seconds %= Clock.duration
    if seconds < Clock.day then
        return 6 + seconds * 12 / Clock.day
    end
    return (18 + (seconds - Clock.day) * 12 / Clock.night) % 24
end

function Clock.secondsAt(hour)
    if hour >= 6 and hour < 18 then
        return (hour - 6) * Clock.day / 12
    end
    return Clock.day + (hour - 18) % 24 * Clock.night / 12
end

return Clock
