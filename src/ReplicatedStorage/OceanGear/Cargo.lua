-- Shared rendering and authoritative buoyancy use the same positions and timestamps.
local RS=game:GetService("ReplicatedStorage")
local wave=require(RS:WaitForChild("Swell"))
local models=script.Parent:WaitForChild("CargoModels")
local Cargo={}
Cargo.order={"Log","Leaves","Plastic","Compost","Barrel"}
-- Amount is in raw material units, not number of meshes in the prefab.
Cargo.types={
    Log={name="Бревно",units=1,width=5.38,depth=2,height=2.04,lift=.27,water=.91,drag=.35},
    Leaves={name="Листва",units=2,width=7.88,depth=6.46,height=.80,lift=.24,water=.84,drag=.56},
    Plastic={name="Пластик",units=2,width=2.57,depth=1.64,height=2.44,lift=.45,water=1.04,drag=.44},
    Compost={name="Компост",units=1,width=7.50,depth=5.89,height=1.91,lift=.27,water=.68,drag=.52},
    Barrel={name="Бочка",units=1,width=4.10,depth=2.95,height=2.88,lift=.39,water=.94,drag=.32},
}
function Cargo.model(kind,scale)
    local m=models:WaitForChild("Ocean_"..kind):Clone()
    m.Name=kind
    if scale then m:ScaleTo(scale) end
    return m
end
function Cargo.float(m,t)
    local kind=Cargo.types[m.Name]
    local age=t-m:GetAttribute("Born")
    local phi=m:GetAttribute("Phase")
    local velocity=m:GetAttribute("Velocity")
    local p=m:GetAttribute("Origin")+velocity*age+Vector3.new(.45*math.sin(phi+age*.82),0,.46*math.cos(age*.67+phi))
    local y,_,dx,dz=wave(p.X,p.Z,t)
    local normal=Vector3.new(-dx,1,-dz).Unit
    local right=normal:Cross(Vector3.zAxis).Unit
    local up=y+kind.lift+.05*math.sin(age*2.7+phi)
    return CFrame.fromMatrix(Vector3.new(p.X,up,p.Z),right,normal)
        *CFrame.Angles(.041*math.sin(age*1.6+phi),phi+.20*math.sin(age*.81),.054*math.sin(age*1.4+phi))
end
-- The current collector has no PrimaryPart. Use its cloth, not the rim
-- or the imported model pivot. Older builds used Net or a single part.
function Cargo.netAnchor(net)
    if net:IsA("BasePart") then return net end
    if not net:IsA("Model") then return nil end
    local part=net:FindFirstChild("raft_collector_net",true) or net:FindFirstChild("Net",true)
        or net:FindFirstChild("raft_collector",true) or net.PrimaryPart
    if part and part:IsA("BasePart") then return part end
end
function Cargo.netPose(anchor,deckFrame,offset)
    -- Mesh import axes can differ from the raft's horizontal grid.
    local netFrame=deckFrame.Rotation+anchor.Position
    return netFrame*offset
end
function Cargo.towed(m,pos,dir,i)
    local spec=Cargo.types[m.Name]
    local row=math.floor(i/2)
    local x=if i==1 then 0 elseif i%2==0 then -1.32 else 1.32
    return CFrame.lookAt(pos,pos+dir)*CFrame.new(x,spec.lift-.08+.09*row,.18+row*1.42)
        *CFrame.Angles(-.08,.27*math.sin(m:GetAttribute("Phase")),.04)
end
return Cargo
