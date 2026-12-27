local C=CFrame.new
local UP=Vector3.yAxis
local zero=Vector3.zero
local drawnUpper=Vector3.new(.80,-.48,.36).Unit
local drawnLower=Vector3.new(.52,-.30,-.80).Unit
local drawnPalm=CFrame.Angles(.71,-.24,.17)*CFrame.Angles(math.pi/2,0,-.48)
local function pivots(j)
 if not j then return end
 if j:IsA("Motor6D") then return j.C0,j.C1 end
 if j:IsA("AnimationConstraint") and j.Attachment0 and j.Attachment1 then
  return j.Attachment0.CFrame,j.Attachment1.CFrame
 end
end
local function bendArm(torso,side,handFrame,chest,saved,mineHold,stroke)
 local rig=torso.Parent
 local upper=rig:FindFirstChild(side.."UpperArm")
 local lower=rig:FindFirstChild(side.."LowerArm")
 local hand=rig:FindFirstChild(side.."Hand")
 if not upper or not lower or not hand then return end
 local s=upper:FindFirstChild(side.."Shoulder") or rig:FindFirstChild(side.."Shoulder",true)
 local e=lower:FindFirstChild(side.."Elbow") or rig:FindFirstChild(side.."Elbow",true)
 local w=hand:FindFirstChild(side.."Wrist") or rig:FindFirstChild(side.."Wrist",true)
 local s0,s1=pivots(s)
 local e0,e1=pivots(e)
 local w0,w1=pivots(w)
 if not (s0 and e0 and w0) then return end
 local start=chest*s0.Position
 local upperAxis,lowerAxis=e0.Position-s1.Position,w0.Position-e1.Position
 local a,b=upperAxis.Magnitude,lowerAxis.Magnitude
 if math.min(a,b)<.001 then return end
 local outward=chest.RightVector*(side=="Right" and .48 or -.48)-UP
 -- Keep both elbow guides in the swimmer's frame for the whole series.
 -- Changing guides mid-swing can send the elbow across the wrist.
 local mining=mineHold and mineHold>0
 if mining then
  local guide=if side=="Right" then Vector3.new(.94,-.86,.74) else Vector3.new(-.85,-.75,.6)
  outward=outward:Lerp(chest:VectorToWorldSpace(guide),mineHold)
 end
 local function basis(dir,ref)
  local x=ref-dir*dir:Dot(ref)
  if x.Magnitude<.001 then x=dir:Cross(math.abs(dir.Y)<.85 and UP or Vector3.zAxis) end
  return CFrame.fromMatrix(zero,x.Unit,-dir)
 end
 local function segment(dir,axis)
  local ref=chest.RightVector
  if mining and side=="Right" then
   -- Transport the chest's right axis along the shortest rotation from
   -- forward to the bone. Projecting right directly flips at a sideways reach.
   local forward=chest.LookVector
   local denom=1+forward:Dot(dir)
   if denom>1e-4 then ref-=(forward+dir)*(mineHold*ref:Dot(dir)/denom) end
  end
  return basis(dir,ref)*basis(axis.Unit,Vector3.xAxis):Inverse()
 end
 local function solve(goal)
  local to=(goal*w1.Position)-start
  if to.Magnitude<.001 then return end
  local along=to.Unit
  local length=math.clamp(to.Magnitude,math.abs(a-b)+.001,a+b-.001)
  local reach=(length*length+a*a-b*b)/(2*length)
  local lateral=outward-along*outward:Dot(along)
  if lateral.Magnitude<.001 then lateral=along:Cross(chest.LookVector) end
  if lateral.Magnitude<.001 then lateral=along:Cross(chest.RightVector) end
  local elbow=along*reach+lateral.Unit*math.sqrt(math.max(0,a*a-reach*reach))
  return segment(elbow.Unit,upperAxis),segment((along*length-elbow).Unit,lowerAxis)
 end
 local u,l=solve(handFrame)
 if not u then return end
 local palm=handFrame.Rotation
 if stroke then
  -- Solve endpoints only. A straight line from the raised hand to the
  -- deposit folds through the shoulder and then snaps the arm straight.
  local h=stroke.strike
  local wind=math.clamp(stroke.wind/math.max(1-h,.0001),0,1)
  if wind>0 then
   local raised=segment(chest:VectorToWorldSpace(drawnUpper),upperAxis)
   local fore=segment(chest:VectorToWorldSpace(drawnLower),lowerAxis)
   u,l=u:Lerp(raised,wind),l:Lerp(fore,wind)
   palm=palm:Lerp(chest.Rotation*drawnPalm,wind)
  end
  if h>0 then
   -- Let the target retreat with the torso on release. Otherwise the
   -- forearm can lock at full extension a second time during recovery.
   local hitUpper,hitLower=solve(stroke.hitHand-(stroke.retreat or zero))
   if hitUpper then
    u,l=u:Lerp(hitUpper,h),l:Lerp(hitLower,h)
    palm=palm:Lerp(stroke.hitHand.Rotation,h)
   end
  end
 end
 local ua=C(start)*u*C(-s1.Position)
 local la=C(ua*e0.Position)*l*C(-e1.Position)
 if saved then saved[s],saved[e],saved[w]=s.Transform,e.Transform,w.Transform end
 s.Transform=(chest*s0):ToObjectSpace(ua*s1)
 e.Transform=(ua*e0):ToObjectSpace(la*e1)
 w.Transform=(la*w0).Rotation:ToObjectSpace(palm*w1.Rotation)
end

-- Compute the reach once with the swimmer's own limb lengths. Put the
-- visual offset into the root joint, never move the physical root or camera.
local function braceSwimmer(upper,root,stroke,saved)
 local rig=upper.Parent
 local lower=rig:FindFirstChild("LowerTorso")
 local joint=lower and (lower:FindFirstChild("Root") or root:FindFirstChild("Root"))
 local base,hip=pivots(joint)
 local waist,spine=pivots(upper:FindFirstChild("Waist"))
 if not base or not waist then return end
 local socket=root.CFrame*base
 local chest=socket*joint.Transform*hip:Inverse()*waist*upper.Waist.Transform*spine:Inverse()
 if not stroke.approach then
  local arm,forearm,palm=rig:FindFirstChild("RightUpperArm"),rig:FindFirstChild("RightLowerArm"),rig:FindFirstChild("RightHand")
  local s0,s1=pivots(arm and arm:FindFirstChild("RightShoulder"))
  local e0,e1=pivots(forearm and forearm:FindFirstChild("RightElbow"))
  local w0,w1=pivots(palm and palm:FindFirstChild("RightWrist"))
  if not (s0 and e0 and w0) then return end
  local length=(s1.Position-e0.Position).Magnitude+(e1.Position-w0.Position).Magnitude
  local to=stroke.hitHand*w1.Position-chest*s0.Position
  local excess=math.clamp(to.Magnitude-length+.12,0,2.4)
  stroke.approach=if excess>0 then socket:VectorToObjectSpace(to.Unit*excess) else zero
 end
 local shift=stroke.approach*stroke.hold
 saved[joint]=joint.Transform
 joint.Transform+=shift
 local offset=socket:VectorToWorldSpace(shift)
 stroke.retreat=socket:VectorToWorldSpace(stroke.approach-shift)
 return chest+offset,offset
end
return {bendArm=bendArm,braceSwimmer=braceSwimmer}
