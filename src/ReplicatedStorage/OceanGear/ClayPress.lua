-- Shared clock for the piston, die, feed, foley and clay. Seconds from Started.
local Press = {hits=4, spacing=1.55, first=.98, flight=.255, pack=.115}
function Press.impact(index)
    return Press.first+(index-1)*Press.spacing
end
Press.last = Press.impact(Press.hits)
Press.duration = Press.last+1.42

-- Each stroke gets one opening. Keep the chute clear until the plug lands.
function Press.hatchWindow(index)
    local hit=Press.impact(index)
    return hit-.21,hit+Press.flight
end

local function smooth(t)
    t = math.clamp(t,0,1)
    return t*t*(3-2*t)
end
function Press.motion(t)
    local down,turn,hatch=0,0,0
    for i=1,Press.hits do
        local dt=t-Press.impact(i)
        local descent=math.clamp(1+dt/.64,0,1)
        down+=smooth(descent^1.8)-smooth((dt-.22)/.63)
        turn+=smooth((dt+.64)/1.50)
        local opens,closes=Press.hatchWindow(i)
        hatch+=smooth((t-opens)/.19)-smooth((t-closes)/.205)
    end
    return down,turn,hatch
end
function Press.level(t)
    local fill=0
    for i=1,Press.hits do
        fill+=smooth((t-Press.impact(i)-Press.flight)/Press.pack)
    end
    return fill/Press.hits
end
function Press.spread(age)
    local dt=age-Press.flight
    return smooth(dt/.065)-smooth((dt-.065)/.15)
end
function Press.feed(t)
    local hit,spread=0,0
    for i=1,Press.hits do
        local dt=t-Press.impact(i)
        hit+=smooth((dt+.085)/.31)
        spread+=smooth((dt+.18)/.16)-smooth((dt-.14)/.32)
    end
    return (1-hit/Press.hits)^.68,spread
end

-- All offsets are measured above the deck. The solid and the preview use
-- the same contours so the last stage can settle without swapping silhouettes.
Press.height=.79
function Press.model()
    local m=Instance.new("Model")
    m.Name="PressedClay"
    m.ModelStreamingMode=Enum.ModelStreamingMode.Atomic
    local function lump(name,x,y,z,w,h,d,yaw,color)
        local p=Instance.new("Part")
        p.Name=name
        p.Anchored,p.Massless,p.CanCollide,p.CanTouch=true,true,false,false
        p.CanQuery=name=="Clay"
        p.Color=Color3.fromHex(color)
        p.Material=Enum.Material.SmoothPlastic
        p.Size=Vector3.new(w,h,d)
        p.CFrame=CFrame.new(x,y,z)*CFrame.Angles(0,yaw,0)
        p.Transparency=1
        local mesh=Instance.new("SpecialMesh")
        mesh.MeshType=Enum.MeshType.Sphere
        mesh.Parent=p
        p.Parent=m
        return p
    end
    m.PrimaryPart=lump("Clay",0,.225,0,1.53,.48,1.24,0,"AB4E32")
    lump("Fold",-.06,.381,0,1.39,.51,1.14,.29,"BA5738")
    lump("Lip",.135,.49,.11,1.08,.38,.84,-.43,"C46340")
    lump("Crown",-.08,.601,-.055,.94,.378,.87,.23,"C96943")
    lump("Drop",.49,.17,.25,.6,.35,.55,.3,"B15234")
    lump("Ripple",-.29,.38,.42,.71,.22,.33,-.18,"C56543")
    return m
end
return Press
