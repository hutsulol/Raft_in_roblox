-- Визуальная часть общая у клиента и покадровой записи в Lune.
local Pose = {}
local C,A,V=CFrame.new,CFrame.Angles,Vector3.new
local function grip(p,key,x,hand)
	local axis=(p.Torso*V(x*1.35,.55,0)-hand).Unit
	local right=axis:Cross(Vector3.zAxis)
	if right.Magnitude<.01 then right=Vector3.xAxis end
	p[key]=CFrame.fromMatrix(hand+axis*.78,right.Unit,axis)
end

function Pose.draw(motion,i,a,b,u,free)
	local function lerp(k) return a[k]+(b[k]-a[k])*u end
	local yaw=a[4]+((b[4]-a[4]+math.pi)%(2*math.pi)-math.pi)*u
	local root=C(lerp(1),lerp(2),lerp(3))*A(0,yaw,0)
	local clip,t=a[6],a[7]+u*.2
	local d=lerp(5)
	local walking=b[5]-a[5]>.001
	local base=motion.clips[clip] and clip or walking and "Walk" or "LoaderIdle"
	local length=motion.clips[base].length
	local p=motion.pose(base,base=="Walk" and d/2.5 or t%length,false)
	local armed=i<=6 or a[8]
	if not armed and not free and (base=="Walk" or base=="LoaderIdle" or clip=="Cart") then
		for _,k in {"Torso","Head","Left Arm","Right Arm"} do
			p[k]=C(0,2,0)*A(-.23,0,0)*C(0,-2,0)*p[k]
		end
	end
	if walking and clip~="Climb" then
		local delta=root:VectorToObjectSpace(V(b[1]-a[1],b[2]-a[2],b[3]-a[3]))
		if delta.Magnitude>.001 then motion.stride(p,delta.Unit*250,(d%250)/250,200) end
	end
	local face=motion.clips[base].mood.."_0"
	if clip=="Cart" then
		for _,side in {-1,1} do grip(p,side<0 and "Left Arm" or "Right Arm",side,V(side*.8,2.38,-1.45)) end
	elseif clip=="Hammer" then
		local swing=.5-.5*math.cos(2*math.pi*t/.95)
		local hand=V(.65,4.52-1.6*swing,-.85-swing)
		p.Pick=C(hand)*A(-.12-1.18*swing,0,.13)
		grip(p,"Right Arm",1,hand)
		grip(p,"Left Arm",-1,p.Pick*V(0,-.55,0))
	elseif clip=="Sleep" or clip=="Sit" then
		for _,k in motion.order do
			p[k]=C(0,-1.7,0)*p[k]
			if k:find("Leg") then p[k]=C(p[k].X,.55,-1)*A(1.57,0,0) end
		end
		if clip=="Sleep" then face="Sleeping_3" p.Head*=A(-.52,0,0) end
	elseif clip=="Climb" then
		for _,side in {-1,1} do
			local key=side<0 and "Left " or "Right "
			local phase=math.sin(t*7)*side
			p[key.."Arm"]=C(1.33*side,4+phase*.6,-.6)*A(2.5,0,0)
			p[key.."Leg"]+=V(0,.4-.4*phase,-.32)
		end
	elseif clip=="Salute" then
		p["Right Arm"]=C(1.36,4,-.54)*A(2.69,0,.38)
	end
	if armed then
		local aim=clip=="Aim"
		local gun=C(.53,aim and 3.64 or 3.01,-.97+math.max(0,.16-lerp(12)))*A(aim and 0 or -.28,aim and 0 or .68,0)*A(0,math.pi,0)
		if clip=="Climb" or clip=="Sleep" or clip=="Sit" then
			gun=p.Torso*C(.45,0,.91)*A(1.23,.7,0)
		else
			if clip~="Salute" and clip~="Point" then grip(p,"Right Arm",1,gun*V(0,-.35,-.1)) end
			grip(p,"Left Arm",-1,gun*V(0,.05,1.4))
		end
		p.Rifle=gun
		if aim then face="Angry_0" end
	end
	if a[10] then p[a[10]]=p.Crate end
	local out={}
	for k,v in p do
		if typeof(v)=="CFrame" then out[k]=root*v end
	end
	return out,face
end

-- Все размеры и смещения реквизита заданы относительно точки хвата или оси тележки.
Pose.props={
	{"Pick","935732",.17,3,.17,0,.35,0},
	{"Pick","526478",1.82,.33,.32,0,1.76,0},
	{"Pick","acbbc4",.55,.19,.26,-1.04,1.66,0,.4},
	{"Pick","acbbc4",.55,.19,.26,1.04,1.66,0,-.4},
	{"Stone","868397",1.62,1.33,1.34,0,0,0,.08},
	{"Sack","e8b972",1.66,1.64,1.49,0,0,0,0,true},
	{"Sack","aa703b",.48,.21,.49,0,.73,0},
	{"Sack","f5d69c",.7,.32,.6,0,.94,0},
	{"Cart","834728",3.4,.32,2.6,0,1.21,0},
	{"Cart","ad6634",3.4,1, .2,0,1.76,1.22},
	{"Cart","ad6634",3.4,1, .2,0,1.76,-1.22},
	{"Cart","985028",.2,1,2.5,-1.6,1.76,0},
	{"Cart","985028",.2,1,2.5,1.6,1.76,0},
	{"Cart","805033",2,.2,.2,1.9,2.27,.8},
	{"Cart","805033",2,.2,.2,1.9,2.27,-.8},
	{"Wheel","49392e",1.45,1.45,.32,0,0,0,0,true},
	{"Wheel","d8a663",.73,.73,.38,0,0,0,0,true},
	{"Wheel","745139",1.22,.16,.41,0,0,0},
	{"Cargo","a2a3ae",1.7,1.4,1.48,0,0,0,.15},
	{"Packed","e8b972",1.85,1.74,1.65,0,0,0,0,true},
	{"Load","e8b972",1.85,1.74,1.65,0,0,0,0,true},
}
function Pose.goods(a,b,u)
	local x=a.cart+(b.cart-a.cart)*u
	local props={Cart=C(x,8,-6),Wheel=C(x,8.73,-4.55)*A(0,0,-x/.73),Wheel2=C(x,8.73,-7.45)*A(0,0,-x/.73)}
	if a.stage==2 and a.work<1 then
		local v=math.clamp((a.work+u*.2)/.8,0,1)
		props.Cargo=C(20,10.6-1.88*v*v,-13.6+4*v)
	elseif a.stage==4 then
		props.Cargo=C(x,10.06,-6)
	elseif a.stage==5 then
		local v=math.clamp((a.work+u*.2)/1.8,0,1)
		props.Cargo=C(3-2.6*v,10.06+math.sin(v*math.pi)*1.6,-6-5*v)
	end
	if a.shipped>0 then props.Load=C(-6,3,59) end
	if a.sacks>0 then props.Packed=C(-1.5,8.87,-8) end
	return props
end
return Pose
