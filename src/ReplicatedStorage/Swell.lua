local weather=require(script.Parent:WaitForChild("Weather"))
-- A directional wind sea, a crossing long swell and short shoulder waves.
-- The second harmonic sharpens crests without moving the horizontal waterline.
local terms={}
for i,f in {{.87,113,.42,0},{.53,79,-.56,2.7},{.34,63,1.05,1.4},
    {.205,46,.13,2.4},{.127,34,-1.62,5.1},{.075,21,.89,4.7}} do
    local k=2*math.pi/f[2]
    terms[i]={f[1],k*math.sin(f[3]),-k*math.cos(f[3]),math.sqrt(37*k),f[4]}
end
local epoch=workspace:GetAttribute("SeaEpoch") or 0
if epoch==0 then workspace:GetAttributeChangedSignal("SeaEpoch"):Connect(function()
    epoch=workspace:GetAttribute("SeaEpoch") or 0
end) end
return function(x,z,t,storm)
    storm=storm or weather(t)
    -- Keep a low swell even in calm weather. At full strength the deepest
    -- possible trough is 0.55 studs, inside the 0.65 Terrain clearance.
    local gain=.22+.06*storm
    local time=t-epoch
    -- Long cross-currents bend the fronts. Apply the same coordinate
    -- derivatives to surface normals and to the relative velocity of the hull.
    local u=.017*x+.013*z-.19*time
    local v=.008*x-.024*z+.16*time
    local a,b=10*math.cos(u),7*math.cos(v)
    x+=7*math.sin(v)
    z+=10*math.sin(u)
    local h,dx,dz,vy,c,front=0,0,0,0,0,0
    local edge=.075+.12*storm
    for i,w in terms do
        local phase=x*w[2]+z*w[3]-time*w[4]+w[5]
        local sn=math.sin(phase)
        if i==1 then front=sn end
        local d=w[1]*math.cos(phase)*(1+2*edge*sn)
        h+=w[1]*(sn+edge*(sn*sn-.5))
        vy-=d*w[4]
        dx+=d*w[2]
        dz+=d*w[3]
        c+=w[1]*sn*w[4]*w[4]
    end
    vy+=.16*b*dx-.19*a*dz
    dx,dz=(1+.008*b)*dx+.017*a*dz,(1+.013*a)*dz-.024*b*dx
    return (workspace:GetAttribute("WaterY") or 0)+gain*h,gain*vy,gain*dx,gain*dz,c,front
end
