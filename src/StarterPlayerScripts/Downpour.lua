-- Niagara NS_Squall. Shared sprite, measured lifetime/speed and opacity envelope.
local rs=game:GetService("ReplicatedStorage")
local cfg=require(rs:WaitForChild("Squall"))
local maps=require(rs:WaitForChild("SeaMaps"))
return function()
    local holder=Instance.new("Part")
    holder.Name="Rain"
    holder.Transparency=1
    holder.Size=Vector3.new(2*cfg.radius,.45,2*cfg.radius)
    holder.Anchored=true
    holder.CanQuery=false
    holder.CanTouch=false
    holder.CanCollide=false
    holder.CastShadow=false
    local layers={}
    local axis=(cfg.slow+cfg.fast).Unit
    local right=axis:Cross(Vector3.zAxis).Unit
    local rot=CFrame.fromMatrix(Vector3.zero,right,-axis)
    -- Split the rate over two velocity distributions. In Roblox the velocity
    -- is in world space after birth, so falling drops don't orbit with the camera.
    for i,velocity in {cfg.slow,cfg.fast} do
        local emitter=Instance.new("ParticleEmitter")
        emitter.Name="Squall"..i
        emitter.Enabled=false
        emitter.Texture=maps.Rain
        emitter.LightInfluence=0
        emitter.LightEmission=.15
        emitter.Size=NumberSequence.new(cfg.size*(if i==1 then .57 else .84))
        emitter.Shape=Enum.ParticleEmitterShape.Box
        emitter.EmissionDirection=Enum.NormalId.Bottom
        emitter.ShapeInOut=Enum.ParticleEmitterShapeInOut.Outward
        emitter.ShapeStyle=Enum.ParticleEmitterShapeStyle.Volume
        emitter.Orientation=Enum.ParticleOrientation.VelocityParallel
        emitter.Rotation=NumberRange.new(90)
        emitter.Lifetime=cfg.life
        emitter.Speed=NumberRange.new(velocity.Magnitude-1.6,velocity.Magnitude+1.6)
        emitter.SpreadAngle=Vector2.new(1.1,1.1)
        emitter.Acceleration=cfg.force
        emitter.Transparency=NumberSequence.new({
            NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.1,.84),
            NumberSequenceKeypoint.new(.84,.84),NumberSequenceKeypoint.new(1,1)})
        emitter.Parent=holder
        layers[i]=emitter
    end
    holder.Parent=workspace
    local on=false
    return function(camera,_,under,storm)
        local active=not under and storm>.025
        if not active and not on then return end
        local p=camera.CFrame.Position
        local aim=camera.CFrame.LookVector*Vector3.new(1,0,1)
        local offset=math.min(35,math.max(22,51-p.Y))
        holder.CFrame=CFrame.new(p+aim*14-axis*offset)*rot
        for _,emitter in layers do
            emitter.Rate=cfg.rate*storm/#layers * (1-.7*math.clamp((p.Y-70)/230,0,1))
            emitter.Enabled=active
            if not active then emitter:Clear() end
        end
        on=active
    end
end
