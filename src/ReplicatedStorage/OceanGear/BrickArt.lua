-- Shared, locally-built models. Core remains the only physical part on the raft.
local assets=game:GetService("AssetService")
local tags=game:GetService("CollectionService")
local V=Vector3.new
local function bake(dry)
    local mesh=assert(assets:CreateEditableMesh(),"mesh budget")
    local rng=Random.new(if dry then 812 else 817)
    local colors={}
    local function vertex(p,hex,normal)
        if not colors[hex] then colors[hex]=mesh:AddColor(Color3.fromHex(hex),1) end
        return {mesh:AddVertex(p),colors[hex],mesh:AddNormal(normal)}
    end
    local function tri(a,b,c)
        local f=mesh:AddTriangle(a[1],b[1],c[1])
        mesh:SetFaceColors(f,{a[2],b[2],c[2]})
        mesh:SetFaceNormals(f,{a[3],b[3],c[3]})
    end
    local function quad(a,b,c,d)
        tri(a,b,c)
        tri(c,d,a)
    end
    -- Perimeter walks clockwise from the back left. Independent edge
    -- radii keep the hand-packed lip wider than the dry, chipped corners.
    local profile=if dry then {
        {-.41,.074,-1,"B35129"},{-.344,.006,-.38,"D77136"},{.302,0,0,"EF863D"},
        {.379,.028,.47,"FFB764"},{.41,.092,1,"FFB863"}
    } else {
        {-.41,.136,-1,"AE6140"},{-.32,.026,-.34,"CE7654"},{-.215,0,0,"EE895E"},
        {.136,.031,.07,"DE7751"},{.269,0,.14,"F39371"},{.366,.05,.65,"FFC095"},
        {.41,.129,1,"FFB588"},{.373,.209,1,"F3976A"}
    }
    local prev
    for row,r in profile do
        local y,inset,ny,hex=table.unpack(r)
        local ring={}
        local rad=if dry then .118 else .218
        for corner=0,3 do
            local sx=if corner<2 then 1 else -1
            local sz=if corner==0 or corner==3 then -1 else 1
            for j=0,7 do
                local angle=(corner-1+math.min(j,4)/4)*math.pi/2
                local dx,dz=math.cos(angle),math.sin(angle)
                local x=sx*(1.24-inset-rad)+dx*rad
                local z=sz*(.64-inset-rad)+dz*rad
                if j>4 then
                    if corner%2==0 then z*=1-(j-4)*.5 else x*=1-(j-4)*.5 end
                end
                local cut=dry and corner==1 and j<=4 and row>2
                local bevel=if cut then (.72+.28*math.sin(j*.79))*(row-2)*.037 else 0
                local wobble=if dry then .006 else .022
                local edge=if row==1 or row==#profile then 0 else rng:NextNumber(-wobble,wobble)
                local yy=if row==1 or row==#profile then y else math.min(.41,y+edge)
                local p=V(x+dx*(math.min(edge,0)-bevel),yy,z+dz*(math.min(edge,0)-bevel))
                local scale=1-math.abs(ny)
                table.insert(ring,vertex(p,if cut then "FEC47B" else hex,V(dx*scale,ny,dz*scale).Unit))
            end
        end
        if prev then
            for i=1,#ring do
                local j=i%#ring+1
                quad(prev[i],ring[i],ring[j],prev[j])
            end
        end
        if row==1 or row==#profile then
            local pole=vertex(V(0,y,0),if row==1 then hex elseif dry then "FFA052" else "E68A68",V(0,ny,0))
            for i=1,#ring do
                local j=i%#ring+1
                if row==1 then tri(pole,ring[i],ring[j]) else tri(pole,ring[j],ring[i]) end
            end
        end
        prev=ring
    end
    local function top(x,z,hex)
        return vertex(V(x,if dry then .412 else .377,z),hex,Vector3.yAxis)
    end
    local function streak(x,z,rx,rz,a,b,width,hex,n)
        local outer,inner
        for i=0,n do
            local angle=a+(b-a)*i/n
            local dx,dz=math.cos(angle),math.sin(angle)
            local w=width*(.12+.88*math.sin(math.pi*i/n))
            local p,q=top(x+rx*dx,z+rz*dz,hex),top(x+(rx-w)*dx,z+(rz-w)*dz,hex)
            if outer then quad(outer,inner,q,p) end
            outer,inner=p,q
        end
    end
    if dry then
        for _=1,47 do
            local x,z=rng:NextNumber(-1.03,1.03),rng:NextNumber(-.45,.45)
            local w=rng:NextNumber(.009,.039)
            local hex=if x*z>0 then "D2763D" else "E38B49"
            quad(top(x-w,z,hex),top(x,z+w*.72,"FFCD82"),top(x+w,z,hex),top(x,z-w*.9,"BF5E2F"))
        end
        -- Fine splits taper into the top surface from the two long edges.
        for _,sign in {1,-1} do
            local function v(x,y,z) return vertex(V(sign*x,y,sign*z),"914327",V(0,1,sign).Unit) end
            local prevL,prevR
            for _,pt in {{.38,.415,.249,.001},{.26,.415,.418,.016},{.29,.415,.473,.012},
                {.22,.415,.555,.029},{.21,.386,.625,.032},{.18,.316,.644,.023},{.25,.182,.645,.018},
                {.20,.086,.644,.011},{.22,.018,.646,.01},{.13,-.142,.646,.001}} do
                local x,y,z,w=table.unpack(pt)
                local l,r=v(x-w,y,z),v(x+w,y,z)
                if prevL then quad(prevL,l,r,prevR) end
                prevL,prevR=l,r
            end
        end
    else
        streak(-.59,-.163,.375,.148,2.78,4.87,.071,"FFF9E6",9)
        streak(.57,.20,.341,.143,-.06,1.41,.064,"FFF5DF",7)
        streak(-.29,.056,.627,.318,.93,2.28,.037,"FFEBC4",10)
    end
    mesh:RemoveUnused()
    local model=assets:CreateMeshPartAsync(Content.fromObject(mesh))
    model.Name=if dry then "DryTerracotta" else "WetTerracotta"
    model.Material=if dry then Enum.Material.Concrete else Enum.Material.SmoothPlastic
    model.Reflectance=if dry then 0 else .024
    model.Anchored,model.CanCollide,model.CanQuery,model.CanTouch=true,false,false,false
    model.Color=Color3.new(1,1,1)
    return model
end

local function start()
    local bricks=require(game.ReplicatedStorage:WaitForChild("Bricks"))
    local cache,live={},{}
    local function add(m)
        if not m:IsDescendantOf(workspace) or m:GetAttribute("PlacementGhost") then return end
        live[m]={}
    end
    local function remove(m)
        local e=live[m]
        if e and e.skin then e.skin:Destroy() end
        if e and e.core then e.core.LocalTransparencyModifier=0 end
        live[m]=nil
    end
    tags:GetInstanceAddedSignal("CraftBrick"):Connect(add)
    tags:GetInstanceRemovedSignal("CraftBrick"):Connect(remove)
    for _,m in tags:GetTagged("CraftBrick") do add(m) end
    local function template(dry)
        if cache[dry]==nil then
            cache[dry]=false
            task.defer(function()
                local ok,result=pcall(bake,dry)
                if ok then cache[dry]=result else warn("[BrickArt]",result) end
            end)
        end
        return cache[dry]
    end
    -- Follow the final hand pose as well as raft welds and dropped cores.
    game:GetService("RunService"):BindToRenderStep("BrickSurfaces",Enum.RenderPriority.Camera.Value+24,function()
        if not next(live) then return end
        local now=workspace:GetServerTimeNow()
        for m,e in live do
            local core=m.PrimaryPart
            if not core then continue end
            local dry=m:GetAttribute("IsDry")==true
            local source=template(dry)
            if not source then continue end
            if e.dry~=dry or e.core~=core then
                if e.skin then e.skin:Destroy() end
                e.skin=source:Clone()
                e.core,e.dry,e.size=core,dry,nil
                core.LocalTransparencyModifier=1
                e.skin.Parent=workspace
            end
            local p=e.skin
            p.CFrame=core.CFrame
            if e.size~=core.Size then
                e.size=core.Size
                p.Size=core.Size
            end
            if not dry then
                local at=m:GetAttribute("DryAt")
                local amount=if at then 1-math.clamp((at-now)/bricks.dryTime,0,1) else 0
                p.Color=Color3.fromRGB(191,137,106):Lerp(Color3.fromRGB(249,231,184),amount)
                p.Reflectance=.024*(1-amount)
                if amount>.7 then template(true) end
            end
        end
    end)
end
return {start=start}