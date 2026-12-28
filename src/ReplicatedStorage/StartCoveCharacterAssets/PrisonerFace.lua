-- Prisoner facial animation. Same SurfaceGui/Frame approach as RoseStudio.Face.
-- No uploaded assets, no mesh changes, and no server-side visual animation.
local M = {}
local RunService = game:GetService("RunService")
local INK = Color3.fromRGB(24, 20, 16)
local DIRT = Color3.fromRGB(126, 85, 47)
local function new(class, props, parent)
 local o = Instance.new(class)
 for k,v in pairs(props) do o[k]=v end
 o.Parent=parent
 return o
end
local function shape(parent,name,x,y,w,h,color)
 local o=new("Frame",{Name=name,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),BackgroundColor3=color,BorderSizePixel=0},parent)
 new("UICorner",{CornerRadius=UDim.new(1,0)},o)
 return o
end
local function curve(parent,name,count,width,color)
 local holder=new("Frame",{Name=name,BackgroundTransparency=1,Size=UDim2.fromScale(1,1)},parent)
 for i=1,count do shape(holder,"Segment"..i,0,0,1,width,color) end
 return holder
end
local function bezier(points,t)
 local u=1-t
 return points[1]*(u*u*u)+points[2]*(3*u*u*t)+points[3]*(3*u*t*t)+points[4]*(t*t*t)
end
local function drawCurve(holder,points,width)
 local count=#holder:GetChildren()
 for i=1,count do
  local a,b=bezier(points,(i-1)/count),bezier(points,i/count)
  local d=b-a;local s=holder["Segment"..i]
  s.Position=UDim2.fromOffset((a.X+b.X)*.5,(a.Y+b.Y)*.5)
  s.Size=UDim2.fromOffset(d.Magnitude+width*.35,width)
  s.Rotation=math.deg(math.atan2(d.Y,d.X))
 end
end
-- eye openness, worried brow lift, smile depth, mouth opening, mouth width
local profiles={
 Worried={1,30,19,0,165}, Calm={1,8,15,0,150},
 Hopeful={1,20,28,0,165}, Relieved={.82,4,34,0,180},
 Happy={.80,1,38,0,185}, Fear={1.16,38,-5,39,72},
 Focused={.73,-14,3,0,125}, Effort={.52,-25,-5,17,105},
 Sad={.80,38,-18,0,145}, Tired={.45,24,3,0,140},
 Sleep={0,4,0,13,48}, Surprised={1.20,18,0,62,64},
}
M.Expressions={"Worried","Calm","Hopeful","Relieved","Happy","Fear","Focused","Effort","Sad","Tired","Sleep","Surprised"}
local aliases={Pain="Effort",Idle="Calm",CaptiveIdle="Worried",Freed="Relieved",Talk="Hopeful",Walk="Calm",Run="Focused",WorkSort="Focused",Lift="Effort",CarryWalk="Effort",Place="Focused",WorkLever="Effort",Angry="Effort",Sleeping="Sleep",Confident="Calm"}
M.ClipExpression={CaptiveIdle="Worried",Fear="Fear",Freed="Relieved",Idle="Calm",Talk="Hopeful",Walk="Calm",Run="Focused",WorkSort="Focused",Lift="Effort",CarryWalk="Effort",Place="Focused",WorkLever="Effort"}
function M.Evaluate(emotion,t,talking)
 emotion=aliases[emotion] or emotion
 local p=profiles[emotion] or profiles.Worried
 t=math.max(0,tonumber(t) or 0)
 local phase=(t+1.25)%4.7
 local blink=phase<.20 and (1-.99*math.sin(math.pi*phase/.20)^2) or 1
 if emotion=="Sleep" then blink=1 end
 local open=math.clamp(p[1]*blink,0,1.25)
 local mouth=p[4]
 if talking and emotion~="Sleep" then
  local syll=math.clamp(math.abs(math.sin(t*10.5)+.34*math.sin(t*19.5))-.22,0,1)
  mouth=syll*63
 elseif emotion=="Sleep" then mouth=10+5*(.5+.5*math.sin(t*1.4))
 elseif emotion=="Effort" then mouth=13+5*(.5+.5*math.sin(t*2.2)) end
 return {Emotion=emotion,EyeOpen=open,BrowLift=p[2],Smile=p[3],MouthOpen=mouth,MouthWidth=talking and (115+25*math.sin(t*7)^2) or p[5],Talking=talking==true}
end
function M.Face(head,options)
 options=options or {}
 local old=head:FindFirstChild("PrisonerFace")
 if old then old:Destroy() end
 local f=new("SurfaceGui",{Name="PrisonerFace",Face=options.Face or Enum.NormalId.Front,CanvasSize=Vector2.new(600,600),LightInfluence=.25,AlwaysOnTop=false,ZOffset=.015,SizingMode=Enum.SurfaceGuiSizingMode.FixedSize},head)
 if options.Adornee then f.Adornee=options.Adornee end
 local root=new("Frame",{Name="Artwork",BackgroundTransparency=1,Size=UDim2.fromScale(1,1)},f)
 for i,x in ipairs({202,399}) do
  local eye=shape(root,"Eye"..i,x,292,82,145,INK)
  eye.ClipsDescendants=true
  local glint=shape(eye,"Glint",34,36,28,39,Color3.fromRGB(255,254,244))
  glint.Position=UDim2.fromScale(.415,.245)
  curve(root,"Brow"..i,16,24,INK)
 end
 curve(root,"Smile",24,14,INK)
 shape(root,"MouthOpen",300,449,100,1,INK).Visible=false
 shape(root,"Tongue",300,462,60,1,Color3.fromRGB(145,89,67)).Visible=false
 local marks={{85,395,42,13,-42},{100,423,52,13,-46},{459,395,42,13,-42},{475,423,52,13,-46}}
 for i,v in ipairs(marks) do
  local d=shape(root,"Dirt"..i,v[1],v[2],v[3],v[4],DIRT);d.Rotation=v[5];d.BackgroundTransparency=.17
 end
 M.Expression(f,options.Emotion or "Worried",0,false)
 return f
end
function M.Expression(f,emotion,t,talking)
 if not f or not f.Parent then return end
 local root=f:FindFirstChild("Artwork");if not root then return end
 local v=M.Evaluate(emotion,t,talking)
 for i,x in ipairs({202,399}) do
  local eye=root["Eye"..i];local h=math.max(5,145*v.EyeOpen)
  eye.Size=UDim2.fromOffset(82,h)
  eye.Glint.Visible=v.EyeOpen>.24
  eye.Glint.Size=UDim2.fromOffset(28,math.min(39,h*.28))
  -- Symmetric curved brows: preserve the original inward-raised worried shape.
  local outer=Vector2.new(122,202);local inner=Vector2.new(250,172-v.BrowLift)
  local points={outer,Vector2.new(175,195),Vector2.new(224,184-v.BrowLift),inner}
  if i==2 then for k,p in ipairs(points) do points[k]=Vector2.new(600-p.X,p.Y) end end
  drawCurve(root["Brow"..i],points,24)
 end
 local half=v.MouthWidth*.5
 drawCurve(root.Smile,{Vector2.new(300-half,440),Vector2.new(300-half*.55,440+v.Smile),Vector2.new(300+half*.55,440+v.Smile),Vector2.new(300+half,440)},14)
 local speaking=v.MouthOpen>7
 root.Smile.Visible=not speaking
 root.MouthOpen.Visible=speaking
 root.MouthOpen.Size=UDim2.fromOffset(v.MouthWidth,math.max(1,v.MouthOpen))
 root.MouthOpen.Position=UDim2.fromOffset(300,449)
 root.Tongue.Visible=speaking and v.MouthOpen>35 and v.Emotion~="Surprised"
 root.Tongue.Size=UDim2.fromOffset(v.MouthWidth*.55,math.max(1,v.MouthOpen*.20))
 root.Tongue.Position=UDim2.fromOffset(300,449+v.MouthOpen*.27)
 return v
end
function M.Set(model,emotion,talking)
 model:SetAttribute("FaceEmotionStartedAt",workspace:GetServerTimeNow())
 model:SetAttribute("FaceEmotion",emotion)
 model:SetAttribute("FaceTalking",talking==true)
end
-- Call from a LocalScript only. Prefer one caller; do not also run Expression elsewhere.
function M.Bind(model,options)
 assert(RunService:IsClient(),"PrisonerFace.Bind must run on the client")
 local head=model:WaitForChild("Head",10);assert(head,"Prisoner Head missing")
 local f=M.Face(head,options)
 local connection
 connection=RunService.RenderStepped:Connect(function()
  if not model.Parent or not f.Parent then connection:Disconnect();return end
  local t=workspace:GetServerTimeNow()-(model:GetAttribute("FaceEmotionStartedAt") or 0)
  M.Expression(f,model:GetAttribute("FaceEmotion") or "Worried",t,model:GetAttribute("FaceTalking")==true)
 end)
 return connection,f
end
return M
