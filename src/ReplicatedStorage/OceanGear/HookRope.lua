-- All lines use the same short length of three-ply hemp. WorldModel
-- supports MeshParts but not Beams. No new mesh allocation on equip.
local assets=game:GetService("AssetService")
local V,C=Vector3.new,CFrame.new
local up=Vector3.yAxis
local Rope={}
Rope.__index=Rope
local function strand()
    local mesh=assert(assets:CreateEditableMesh())
    local shades={}
    for i,hex in {"91502D","C58146","DBA55F","BC7D44"} do shades[i]=mesh:AddColor(Color3.fromHex(hex),1) end
    local uv=mesh:AddUV(Vector2.zero)
    local function face(a,b,c)
        local f=mesh:AddTriangle(a[1],b[1],c[1])
        mesh:SetFaceColors(f,{a[2],b[2],c[2]})
        mesh:SetFaceUVs(f,{uv,uv,uv})
    end
    local prev
    for i=0,5 do
        local ring={}
        for j=1,12 do
            local a=j*math.pi/6+i*math.pi/7.5
            local r=if j%4==0 then .399 else .5
            ring[j]={mesh:AddVertex(V(i/5-.5,math.cos(a)*r,math.sin(a)*r)),shades[j%4+1]}
        end
        if prev then
            for j=1,12 do
                local k=j%12+1
                face(prev[j],prev[k],ring[j])
                face(prev[k],ring[k],ring[j])
            end
        end
        prev=ring
    end
    mesh:RemoveUnused()
    local fixed=assets:CreateEditableMeshAsync(Content.fromObject(mesh),{FixedSize=true})
    if fixed then mesh:Destroy() mesh=fixed end
    local part=assets:CreateMeshPartAsync(Content.fromObject(mesh))
    part.Color=Color3.new(1,1,1)
    return part
end
local ok,source=pcall(strand)
if not ok then
    source=Instance.new("Part")
    source.Shape=Enum.PartType.Cylinder
    source.Color=Color3.fromHex("B77B44")
end
source.Name="Hawser"
source.Material=Enum.Material.SmoothPlastic
source.Anchored=true
source.CanCollide,source.CanTouch,source.CanQuery,source.CastShadow=false,false,false,false
function Rope.new()
    local group=Instance.new("Model")
    group.Name="Line"
    local links={}
    for i=1,15 do
        local part=source:Clone()
        part.Parent=group
        links[i]=part
    end
    return setmetatable({links=links,group=group},Rope)
end
function Rope:draw(parent,from,to,dip,near,far)
    local prev=from
    local delta=to-from
    local side=delta:Cross(up)
    side=if side.Magnitude>.0001 then side.Unit else Vector3.xAxis
    local stretch=math.clamp((delta.Magnitude-3)/12,0,.91)
    for i,link in self.links do
        local f=i/#self.links
        local u=f+stretch*(f*f-f)
        local point=from+delta*u-up*(4*dip*u*(1-u))
        local d=(near+(far-near)*math.min(1,u*2))*2
        local axis=point-prev
        local length=axis.Magnitude
        if length>.0001 then
            axis=axis.Unit
            link.Size=V(length+.005,d,d)
            link.CFrame=CFrame.fromMatrix((prev+point)*.5,axis,side:Cross(axis),side)
        end
        prev=point
    end
    if self.group.Parent~=parent then self.group.Parent=parent end
end
function Rope:destroy()
    self.group:Destroy()
end
return Rope
