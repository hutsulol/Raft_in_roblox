-- Shared on the server and all viewing clients. Distance is a continuous
-- integral so repeated button presses and low FPS cannot increase haul speed.
local cycle=.73
local function ease(t) return t*t*(3-2*t) end
return function(seconds)
    local n=math.max(0,seconds)/cycle
    local whole=math.floor(n)
    local t=n-whole
    local effort=ease(math.min(1,t/.55))
    local recover=ease(math.max(0,(t-.55)/.45))
    local hand=effort-recover
    return hand,cycle*34*(whole+.38*t+.62*effort),whole,t
end
