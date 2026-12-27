-- Офлайн-копия Пиратской базы: высоты из настоящей сетки острова и твёрдые детали модели. Запуск из корня проекта.
local r,fs,luau=require("@lune/roblox"),require("@lune/fs"),require("@lune/luau")
local S="src/ReplicatedStorage/"
local M={}
local g=luau.load(fs.readFile(S.."BastionAtlas/Geometry.lua"))()
local X0,Z0,N,K=-140,-130,281,281
local hm=table.create(N*K,-60)
for _,f in g.faces do
 local a,b,c=g.vertices[f[1]],g.vertices[f[2]],g.vertices[f[3]]
 local d=(b[3]-c[3])*(a[1]-c[1])+(c[1]-b[1])*(a[3]-c[3])
 if math.abs(d)<1e-9 then continue end
 for z=math.ceil(math.min(a[3],b[3],c[3])),math.floor(math.max(a[3],b[3],c[3])) do
  for x=math.ceil(math.min(a[1],b[1],c[1])),math.floor(math.max(a[1],b[1],c[1])) do
   local u=((b[3]-c[3])*(x-c[1])+(c[1]-b[1])*(z-c[3]))/d
   local v=((c[3]-a[3])*(x-c[1])+(a[1]-c[1])*(z-c[3]))/d
   if u>=-1e-6 and v>=-1e-6 and u+v<=1+1e-6 then
    local i=(z-Z0)*N+(x-X0)+1
    if hm[i] then hm[i]=u*a[2]+v*b[2]+(1-u-v)*c[2] end
   end
  end
 end
end
function M.terrain(x,z)
 local fx,fz=x-X0,z-Z0
 local ix,iz=math.clamp(math.floor(fx),0,N-2),math.clamp(math.floor(fz),0,K-2)
 local tx,tz=fx-ix,fz-iz
 local i=iz*N+ix+1
 return (hm[i]*(1-tx)+hm[i+1]*tx)*(1-tz)+(hm[i+N]*(1-tx)+hm[i+N+1]*tx)*tz
end
local isle=r.deserializeModel(fs.readFile(S.."BastionIsle_SCENE.rbxm"))[1]
M.boxes={} M.floors={}
for _,f in {isle.Blockhouse,isle.Interior,isle.Vegetation} do for _,p in f:GetDescendants() do
 if p:IsA("BasePart") and p.CanCollide then
  local cf,s=p.CFrame,p.Size
  local R,U,L=cf.RightVector,cf.UpVector,cf.LookVector
  local h={(math.abs(R.X)*s.X+math.abs(U.X)*s.Y+math.abs(L.X)*s.Z)/2,(math.abs(R.Y)*s.X+math.abs(U.Y)*s.Y+math.abs(L.Y)*s.Z)/2,(math.abs(R.Z)*s.X+math.abs(U.Z)*s.Y+math.abs(L.Z)*s.Z)/2}
  local c=cf.Position
  local b={c.X-h[1],c.Y-h[2],c.Z-h[3],c.X+h[1],c.Y+h[2],c.Z+h[3],p.Name}
  if p.Name=="MainDeck" or p.Name=="Stair" or p.Name=="Footing" then table.insert(M.floors,b) end
  table.insert(M.boxes,b)
 end end end
function M.ground(x,z)
 local y=M.terrain(x,z)
 for _,b in M.floors do if x>=b[1] and x<=b[4] and z>=b[3] and z<=b[6] then y=math.max(y,b[5]) end end
 return y
end
function M.obstacle(x,y,z) -- body box 3x4x3 above step height; returns top of what is in the way
 local top
 for _,b in M.boxes do
  if b[7]~="MainDeck" and b[7]~="Stair" and b[7]~="Footing" and b[1]<x+1.4 and b[4]>x-1.4 and b[3]<z+1.4 and b[6]>z-1.4 and b[2]<y+5 and b[5]>y+1.4 then top=math.max(top or -99,b[5]) end
 end
 return top
end
function M.los(ax,ay,az,bx,by,bz)
 local dx,dy,dz=bx-ax,by-ay,bz-az
 local n=math.ceil(math.sqrt(dx*dx+dz*dz))
 for i=1,n-1 do local t=i/n if M.terrain(ax+dx*t,az+dz*t)>ay+dy*t then return false end end
 for _,b in M.boxes do
  local lo,hi=0,1
  local function slab(o,d,mn,mx) if math.abs(d)<1e-9 then return o>=mn and o<=mx end local a,c=(mn-o)/d,(mx-o)/d if a>c then a,c=c,a end lo=math.max(lo,a) hi=math.min(hi,c) return lo<=hi end
  if slab(ax,dx,b[1],b[4]) and slab(ay,dy,b[2],b[5]) and slab(az,dz,b[3],b[6]) then return false end
 end
 return true
end
return M
