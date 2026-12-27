-- One server-owned hook per fisher. The only client input is aim and button edges.
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local hookCatch=game:GetService("ServerScriptService"):WaitForChild("ToolDurabilitySystem"):WaitForChild("HookLandedCatch")
local wave=require(RS.Swell)
local current=require(RS.Current)
local stroke=require(RS.OceanGear.HaulStroke)
local cargo=require(RS.OceanGear.Cargo)
local raft=workspace.Raft
local deck=raft.OceanDeck
local mill=RS.OceanGear
local trade=mill.Trade
local flat=Vector3.new(1,0,1)
local up=Vector3.yAxis
local hooks=require(mill.HookStats)
local function unit(v)
    return if v.Magnitude>.01 then v.Unit else Vector3.zAxis
end
local function wet(x,t)
    return x*flat+up*(wave(x.X,x.Z,t)+.12)
end
local function near(a,b,pos,r)
    local d=(b-a)*flat
    local offset=(pos-a)*flat
    local u=math.clamp(offset:Dot(d)/math.max(.0001,d:Dot(d)),0,1)
    return (offset-d*u).Magnitude<=r
end

return function(user,floating,collect,onShore,msg)
    local group=Instance.new("Folder")
    group.Name="FishingLines"
    group.Parent=workspace
    local lines,locks={},{}
    local function fisher(p)
        local root=user(p)
        local hook=root and p.Character:FindFirstChildOfClass("Tool")
        if hook and hooks[hook.Name] and p:GetAttribute("HookEquipped")
           and not root:FindFirstChild("SwimLift") then return root,hook end
    end
    local function finish(p,deliver)
        local line=lines[p]
        if not line then return end
        lines[p]=nil
        local now=workspace:GetServerTimeNow()
        local received=false
        for _,m in line.catch do
            local d=floating[m]
            if not d or not m.Parent or not m.PrimaryPart or d.owner~=p then continue end
            if deliver then
                local handled,added=collect(p,m,p)
                received=received or added
                if handled then continue end
            end
            d.owner=nil
            d.prev=nil
            d.born=now
            m:SetAttribute("Origin",m.PrimaryPart.Position*flat)
            m:SetAttribute("Born",now)
            m:SetAttribute("HookedBy",nil)
            d.button.Enabled=true
        end
        line.marker:Destroy()
        if received then hookCatch:Fire(line.hook) end
    end
    Players.PlayerRemoving:Connect(function(p) finish(p,false) locks[p]=nil end)
    trade.OnServerEvent:Connect(function(p,action,aim)
        if action~="Line" then return end
        local root,hook=fisher(p)
        local line=lines[p]
        local t=workspace:GetServerTimeNow()
        if not root or (line and line.hook~=hook) or aim=="Cancel" then finish(p,false) return end
        if aim=="Wind" and not line and not p:GetAttribute("ReefMining") and t>=(locks[p] or 0) then
            locks[p]=t+.25
            local marker=Instance.new("Part")
            marker.Name=tostring(p.UserId)
            marker.Anchored=true
            marker.Size=Vector3.one*.12
            marker.Transparency=1
            marker.CanCollide=false
            marker.CanTouch=false
            marker.CanQuery=false
            marker.Position=root.Position
            marker:SetAttribute("WindAt",t)
            marker.Parent=group
            lines[p]={marker=marker,wind=t,catch={},hook=hook,stats=hooks[hook.Name]}
        elseif line and typeof(aim)=="Vector3" and not line.start then
            local delta=(aim-root.Position)*flat
            if not (delta.Magnitude>.05 and delta.Magnitude<5000) then finish(p,false) return end
            local reach=15+(line.stats.reach-15)*math.clamp((t-line.wind)/1.05,0,1)
            local length=math.min(math.max(delta.Magnitude,6),reach)
            local dir=delta.Unit
            -- A short tap from the middle of the deck must still clear the rail.
            local launch=deck.CFrame:PointToObjectSpace(root.Position)
            if math.max(math.abs(launch.X),math.abs(launch.Z))<15.9 and launch.Y>1 and launch.Y<10 then
                local d=deck.CFrame:VectorToObjectSpace(dir)
                local allowance=18.4+math.clamp(deck.AssemblyLinearVelocity:Dot(dir),0,12)*.88
                local function rail(x,dx)
                    if math.abs(dx)<.001 then return math.huge end
                    return (math.sign(dx)*allowance-x)/dx
                end
                length=math.max(length,math.min(rail(launch.X,d.X),rail(launch.Z,d.Z)))
            end
            line.start=t
            line.origin=root.Position+up*1.52+dir*1.4
            line.target=(root.Position*flat)+dir*length
            line.flight=.34+.014*length
            line.arc=1.35+.116*length
            line.pos=line.origin
            line.marker:SetAttribute("Target",line.target)
            line.marker:SetAttribute("Origin",line.origin)
            line.marker:SetAttribute("Duration",line.flight)
            line.marker:SetAttribute("Height",line.arc)
            line.marker:SetAttribute("Start",t)
        elseif line and line.start and (aim=="Reel" or aim=="Stop") then
            line.reel=aim=="Reel"
        end
    end)
    local function step(p,line,now,dt)
        local root,hook=fisher(p)
        if not root or hook~=line.hook or not line.marker.Parent or (not line.start and now-line.wind>45) then finish(p,false) return end
        if not line.start then return end
        local elapsed=now-line.start
        local a=math.min(1,elapsed/line.flight)
        if a<1 then
            line.pos=line.origin:Lerp(wet(line.target,now),a)+up*(4*a*(1-a)*line.arc)
            line.marker.Position=line.pos
            return
        end
        if not line.landed then
            line.pos=wet(line.target,now)
            line.landed=true
            line.marker:SetAttribute("Landed",true)
        end
        local prev=line.pos
        local toHand=(root.Position-prev)*flat
        local dir=unit(toHand)
        -- Only a button edge starts a stroke. At the end of the line the
        -- raft can tow the hook silently without winding in or collecting.
        local pulling=line.reel==true
        local travel=0
        if pulling then
            if not line.pullAt then
                line.pullAt=now-dt
                line.distance=0
                line.marker:SetAttribute("PullAt",line.pullAt)
            end
            local _,distance=stroke((now-line.pullAt)*line.stats.rate)
            travel=math.max(0,distance-line.distance)
            line.distance=distance
        elseif line.pullAt then
            line.pullAt=nil
            line.marker:SetAttribute("PullAt",nil)
        end
        local pos=if pulling then prev+dir*math.min(toHand.Magnitude,travel)
            else prev+current.at(prev)*(.39*dt)
        local span=(pos-root.Position)*flat
        if span.Magnitude>line.stats.line then pos=root.Position*flat+span.Unit*line.stats.line end
        pos=wet(pos,now)
        local ashore=onShore(pos)
        if toHand.Magnitude>line.stats.line+29 or ashore then
            if ashore then msg(p,"Забрось крюк в воду") end
            finish(p,false)
            return
        end
        -- A return over the gunwale should slide onto the boards, not through the deck.
        local q=deck.CFrame:PointToObjectSpace(pos)
        -- Let an idle line drift along the rail if the moving raft overtakes it.
        -- Do not pull loot onto the deck until the player reels in.
        if not pulling and math.max(math.abs(q.X),math.abs(q.Z))<17.85 then
            local x,z=q.X,q.Z
            if math.abs(x)>math.abs(z) then x=if x>=0 then 17.85 else -17.85
            else z=if z>=0 then 17.85 else -17.85 end
            pos=wet(deck.CFrame*Vector3.new(x,q.Y,z),now)
            q=deck.CFrame:PointToObjectSpace(pos)
        end
        local above=math.clamp((17.8-math.max(math.abs(q.X),math.abs(q.Z)))/2.9,0,1)
        pos+=up*above*math.max(0,1.52-q.Y)
        if pulling then pos=pos:Lerp(root.Position+up*.48,math.clamp(1-toHand.Magnitude/5,0,1)) end
        line.pos=pos
        line.marker.Position=pos
        local count=#line.catch
        if above<.65 then
            for m,d in floating do
                if #line.catch>=6 then break end
                if m.Parent and m.PrimaryPart and not d.slot and not d.owner and not d.berth and not d.claiming and near(prev,pos,m.PrimaryPart.Position,
                    1.65+cargo.types[m.Name].width*.32) then
                    d.owner=p
                    d.button.Enabled=false
                    table.insert(line.catch,m)
                    m:SetAttribute("HookIndex",#line.catch)
                    m:SetAttribute("HookedBy",p.UserId)
                end
            end
        end
        if count~=#line.catch then line.marker:SetAttribute("Count",#line.catch) end
        for i,m in line.catch do
            if floating[m] and m.Parent and m.PrimaryPart then m:PivotTo(cargo.towed(m,pos,dir,i)) end
        end
        if pulling and (pos-root.Position).Magnitude<=3.35 then finish(p,true) end
    end
    return function(now,dt)
        for p,line in lines do step(p,line,now,dt) end
    end
end
