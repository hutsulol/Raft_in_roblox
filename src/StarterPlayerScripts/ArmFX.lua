-- Локальная графика по уже подтверждённым сервером лучам. Пулы ограничены:
-- при перегрузке пропускаем декоративный эффект, не прерывая клиентский кадр.
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local mobile = game:GetService("UserInputService").TouchEnabled
local Cues = require(RS:WaitForChild("ArmCues"))
local Defs = require(RS:WaitForChild("ArmDefs"))
local Ids = require(RS:WaitForChild("ArmSoundIds"))
local Watch = require(RS:WaitForChild("WatchSounds"))
local FX = {}
local C, V, rgb = CFrame.new, Vector3.new, Color3.fromRGB
local pools = {}
local function acquire(kind, limit, build)
	local pool = pools[kind]
	if not pool then pool = {made=0} pools[kind]=pool end
	local slot = table.remove(pool)
	if not slot then
		if pool.made >= limit then return end
		pool.made += 1
		local p = Instance.new("Part")
		p.Name, p.Size, p.Transparency = "ArmFX", V(.05,.05,.05), 1
		p.Anchored, p.CanTouch, p.CanCollide, p.CanQuery, p.CastShadow = true,false,false,false,false
		slot = {part=p,pool=pool}
		build(slot,p)
	end
	return slot
end
local function release(slot)
	slot.part.Parent = nil
	table.insert(slot.pool,slot)
end
local function show(slot,pos,life)
	slot.part.CFrame,slot.part.Parent = C(pos),workspace
	if life then task.delay(life,release,slot) end
end

local function audio(slot,p)
	local sound = Instance.new("Sound")
	sound.RollOffMode,sound.Parent = Enum.RollOffMode.InverseTapered,p
	slot.sound = sound
end
local fallback = {click="Clink",out="Cloth",["in"]="Step",bolt="Clink",case="Clink",pump="Cloth",
	open="Clink",close="Step",feed="Clink",flight="Surf",boom="Shot6"}
local variants = {}
function FX.sound(id,key,pos)
	local cam = workspace.CurrentCamera
	if not cam then return end
	local distance = (pos-cam.CFrame.Position).Magnitude
	local loud = key=="fire" or key=="boom" or key=="flight"
	local spec = Defs.byId[id].sounds
	local range = loud and spec.range or spec.mechanical
	if distance>range then return end
	local far = key=="fire" and distance>spec.far
	local alt = fallback[key]
	if key=="fire" then
		local n = spec.variants
		local i = (variants[id] or math.random(0,n-1))+math.random(1,n-1)
		variants[id] = i%n
		key = far and "far" or "fire"..(1+i%n)
		alt = "Shot"..math.random(1,6)
	end
	local code = Ids[spec.bank][key]
	local uri = code and "rbxassetid://"..code or Watch[alt]
	if not uri then return end
	local slot = acquire("sound",mobile and 26 or 56,audio)
	if not slot then return end
	local s = slot.sound
	s.SoundId,s.RollOffMaxDistance,s.RollOffMinDistance = uri,range,loud and 19 or 6
	s.Volume = far and .53 or loud and .73 or key=="case" and .18 or .38
	s.PlaybackSpeed = code and 1 or far and .82 or 1
	show(slot,pos)
	s:Play()
	task.delay(code and 2.15 or .65,function() s:Stop() release(slot) end)
end

local function beam(slot,p)
	local a,b = Instance.new("Attachment"),Instance.new("Attachment")
	a.Parent,b.Parent = p,p
	local line = Instance.new("Beam")
	line.Attachment0,line.Attachment1,line.FaceCamera = a,b,true
	line.LightEmission,line.LightInfluence,line.Segments = 1,0,1
	line.Transparency = NumberSequence.new(.08)
	line.Parent = p
	slot.line,slot.tip = line,b
end
local function streak(from,to,width,life,star)
	local slot = acquire("beam",mobile and 36 or 88,beam)
	if not slot then return end
	slot.tip.Position = to-from
	slot.line.Width0,slot.line.Width1 = width,star and .005 or width*.48
	slot.line.Color = ColorSequence.new(rgb(255,251,198),rgb(255,148,42))
	show(slot,from,life)
end
local function lamp(slot,p)
	slot.light=Instance.new("PointLight")
	slot.light.Color,slot.light.Parent = rgb(255,179,93),p
end
local function flash(cf,k,n,duration)
	local pos = cf.Position
	local slot = acquire("light",mobile and 5 or 12,lamp)
	if slot then
		slot.light.Range,slot.light.Brightness = 11*k,2.4*k
		show(slot,pos,duration)
	end
	local angle = math.random()*math.pi
	for i=1,n do
		local a = angle+i*math.pi/n
		local axis = (cf.RightVector*math.cos(a)+cf.UpVector*math.sin(a))*.39*k
		local center = pos+cf.LookVector*.13*k
		for _, sign in {-1,1} do streak(center,center+axis*sign,.14*k,duration,true) end
	end
	streak(pos,pos+cf.LookVector*.89*k,.32*k,duration,true)
end

-- Цвет, размер, скорость, гравитация и вытянутость частиц.
local style = {
	smoke={0xbac7cd,.29,2.4,1,0}, wood={0xc58a4d,.09,13,-37,-.7},
	sand={0xeac88d,.21,6,-14,0}, water={0xd2f1ff,.15,18,-48,-.64},
	metal={0xffca57,.083,23,-25,-.87}, cloth={0xb5a798,.19,4,-3,0},
	dust={0xbab5a8,.17,6,-12,0}, flame={0xff912e,.86,13,-5,0}, column={0xe2faff,.49,30,-44,-.64},
}
local fade = NumberSequence.new({NumberSequenceKeypoint.new(0,.1),NumberSequenceKeypoint.new(.62,.42),NumberSequenceKeypoint.new(1,1)})
local smokeFade = NumberSequence.new({NumberSequenceKeypoint.new(0,.56),NumberSequenceKeypoint.new(.38,.72),NumberSequenceKeypoint.new(1,1)})
local smokeSize = NumberSequence.new({NumberSequenceKeypoint.new(0,.14),NumberSequenceKeypoint.new(.48,.58),NumberSequenceKeypoint.new(1,.96)})
local function emitter(slot,p)
	local e = Instance.new("ParticleEmitter")
	e.Enabled,e.Rate,e.Parent = false,0,p
	e.EmissionDirection = Enum.NormalId.Front
	slot.emitter=e
end
local function puff(pos,dir,kind,n)
	if n<=0 then return end
	local slot = acquire("particle",mobile and 48 or 112,emitter)
	if not slot then return end
	local st,e = style[kind],slot.emitter
	local color = st[1]
	local bright = kind=="metal" or kind=="flame"
	local size = st[2]
	e.Color = ColorSequence.new(rgb(math.floor(color/65536),math.floor(color/256)%256,color%256))
	e.Texture = "rbxasset://textures/particles/"..(bright and "fire_main.dds" or "smoke_main.dds")
	e.LightEmission = bright and 1 or 0
	e.Squash = NumberSequence.new(st[5])
	e.Orientation = st[5]~=0 and Enum.ParticleOrientation.VelocityParallel or Enum.ParticleOrientation.FacingCamera
	e.Transparency = kind=="smoke" and smokeFade or fade
	e.Size = kind=="smoke" and smokeSize or NumberSequence.new(size,st[5]~=0 and size*.25 or size*2.7)
	e.Speed,e.Acceleration = NumberRange.new(st[3]*.4,st[3]),V(0,st[4],0)
	local angle = kind=="column" and 15 or kind=="smoke" and 26 or 52
	e.SpreadAngle = Vector2.new(angle,angle)
	e.Lifetime = kind=="column" and NumberRange.new(.58,.93) or kind=="smoke" and NumberRange.new(.32,.49) or NumberRange.new(.18,.42)
	show(slot,pos)
	slot.part.CFrame = CFrame.lookAt(pos,pos+dir,math.abs(dir.Y)>.95 and Vector3.xAxis or Vector3.yAxis)
	e:Emit(n)
	task.delay(e.Lifetime.Max+.05,function() e:Clear() release(slot) end)
end

local kick = 0
Run:BindToRenderStep("ArmRecoil",Enum.RenderPriority.Camera.Value+1,function(dt)
	if kick<.001 then return end
	local cam = workspace.CurrentCamera
	local step = kick*(1-math.exp(-46*dt))
	if cam then cam.CFrame *= CFrame.Angles(math.rad(step),0,0) end
	kick -= step
end)

local function rocket(id,from,hit,fx)
	local length = (hit.pos-from).Magnitude
	local duration = math.clamp(length/125,.05,3.6)
	FX.sound(id,"flight",from)
	for i=1,fx.trail do
		task.delay(duration*i/fx.trail,function()
			local p = from:Lerp(hit.pos,i/fx.trail)
			puff(p,Vector3.yAxis,"smoke",1)
			streak(from:Lerp(hit.pos,(i-1)/fx.trail),p,.16,.095,false)
		end)
	end
	if not hit.kind then return end
	task.delay(duration,function()
		local half = fx.impact/2
		flash(CFrame.new(hit.pos),2.3,3,.11)
		puff(hit.pos,Vector3.yAxis,"flame",half)
		puff(hit.pos,Vector3.yAxis,hit.kind=="water" and "column" or hit.kind,half)
		FX.sound(id,"boom",hit.pos)
	end)
end

function FX.fire(trace,muzzle,owner)
	local id = trace.id
	local fx = Cues.effect(id,mobile)
	if owner then kick = math.min(.9,kick+.41*fx.scale) end
	local pos = muzzle.Position
	FX.sound(id,"fire",pos)
	flash(muzzle,fx.scale,fx.flash,fx.duration)
	puff(pos,muzzle.LookVector,"smoke",fx.smoke)
	for _,hit in trace.hits do
		if id=="RPG" then rocket(id,pos,hit,fx) continue end
		streak(pos,hit.pos,.033*fx.scale,.062,false)
		if hit.kind then
			puff(hit.pos,hit.kind=="water" and Vector3.yAxis or hit.normal,hit.kind,fx.impact)
		end
	end
end

return FX
