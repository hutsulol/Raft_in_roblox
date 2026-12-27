-- Follow the rendered water, using the existing Niagara splash adapter,
-- two tapered foam ridges and short ballistic sprays beside the blade.
local scripts=game:GetService("Players").LocalPlayer.PlayerScripts
local wash=require(scripts:WaitForChild("Wash"))
local surf=require(scripts:WaitForChild("Wake"))
local swell=require(game.ReplicatedStorage.Swell)
local maps=require(game.ReplicatedStorage.SeaMaps)
local up=Vector3.yAxis
local flat=Vector3.new(1,0,1)
local Wake={}
Wake.__index=Wake
local rng=Random.new()
local function part(name,size)
    local p=Instance.new("Part")
    p.Name=name
    p.Anchored=true
    p.CanCollide,p.CanQuery,p.CanTouch,p.CastShadow=false,false,false,false
    p.Size=size
    return p
end
local function ridge(p,side)
    local a,b=Instance.new("Attachment",p),Instance.new("Attachment",p)
    local foam=Instance.new("Beam")
    foam.Name="Cut"
    foam.Attachment0,foam.Attachment1=a,b
    foam.FaceCamera=false
    foam.LightInfluence=.66
    foam.LightEmission=.13
    foam.Color=ColorSequence.new(Color3.fromRGB(220,252,255),Color3.fromRGB(162,226,240))
    foam.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.29),NumberSequenceKeypoint.new(.26,.06),
        NumberSequenceKeypoint.new(.61,.46),NumberSequenceKeypoint.new(1,1)})
    foam.Segments=10
    foam.Texture=maps.Foam
    foam.TextureMode=Enum.TextureMode.Stretch
    foam.TextureLength=1.25
    foam.TextureSpeed=.72*side
    foam.Enabled=false
    foam.Parent=p
    return {start=a,tail=b,beam=foam,side=side}
end
function Wake.new()
    local hub=part("BladeWash",Vector3.one*.08)
    hub.Transparency=1
    return setmetatable({hub=hub,wings={ridge(hub,-1),ridge(hub,1)},drops={},idx=0,lastKick=0,lastSpray=0},Wake)
end
function Wake:emit(t,pos,dir,entry)
    local k=if entry then 9 else 2
    for _,sign in {-1,1} do
        for _=1,k do
            self.idx=self.idx%36+1
            local drop=self.drops[self.idx]
            if not drop then
                local p=part("Spindrift",Vector3.one*.08)
                p.Shape=Enum.PartType.Ball
                p.Material=Enum.Material.Neon
                p.Color=Color3.fromRGB(192,238,251)
                drop={part=p}
                self.drops[self.idx]=drop
            end
            drop.at=t
            drop.p=pos
            drop.v=dir:Cross(up)*rng:NextNumber(2.4,6.6)*sign+up*rng:NextNumber(2.8,if entry then 9 else 5.2)
                +dir*rng:NextNumber(-2,if entry then 3 else 6)
            drop.r=rng:NextNumber(.055,.122)
        end
    end
end
function Wake:step(parent,t,cut,dir,entry)
    if cut then
        self.hub.Parent=parent
        if entry then
            surf.impact(cut,10)
            self.lastKick=t
        elseif t-self.lastKick>.116 then
            surf.kick(cut)
            self.lastKick=t
        end
        if entry or t-self.lastSpray>.04 then
            self:emit(t,cut,dir,entry)
            self.lastSpray=t
        end
        if not entry then
            self.origin,self.dir,self.at=cut,dir,t
        end
    end
    local strength=if self.at then math.clamp(1-(t-self.at)/.22,0,1) else 0
    if strength>0 then
        local pos=self.origin
        local back=-self.dir
        self.hub.CFrame=CFrame.new(pos)
        for _,w in self.wings do
            local side=back:Cross(up)*w.side
            local jitter=math.sin(t*26+w.side)
            local length=4.8+.47*jitter
            local edge=(pos+back*length+side*2.15)*flat
            local height=if wash.heightAt then wash.heightAt(edge) else swell(edge.X,edge.Z,t)
            local startAxis=(back+side*.86).Unit
            local b=w.beam
            w.start.CFrame=CFrame.fromMatrix(up*.064+side*.07,startAxis,startAxis:Cross(up))
            w.tail.CFrame=CFrame.fromMatrix(edge+up*(height+.14)-pos,back,back:Cross(up))
            b.CurveSize0=1.62
            b.CurveSize1=1.36
            b.Width0=.58*strength
            b.Width1=(1.68+.21*jitter)*strength
            b.Enabled=true
        end
    elseif self.at then
        for _,w in self.wings do w.beam.Enabled=false end
        self.at=nil
    end
    for _,drop in self.drops do
        if not drop.at then continue end
        local age=t-drop.at
        local pos=drop.p+drop.v*age-up*(21*age*age)
        local p=drop.part
        if age>.34 or pos.Y<drop.p.Y-.03 then
            p.Parent=nil
            drop.at=nil
        else
            local v=drop.v-up*(42*age)
            p.CFrame=CFrame.lookAlong(pos,v)
            p.Size=Vector3.new(drop.r,drop.r,drop.r*(1+v.Magnitude*.2))
            p.Transparency=.21+1.86*age
            p.Parent=parent
        end
    end
end
function Wake:destroy()
    self.hub:Destroy()
    for _,d in self.drops do d.part:Destroy() end
end
return Wake
