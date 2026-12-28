// Снимок A не меняется. Собирается только прототип B. Игровые файлы не затрагиваются.
const fs=require('fs');
const read=f=>fs.readFileSync(f,'utf8').replaceAll('\r\n','\n');

let ui=read('tools/ab/A.luau'),client=read('tools/ab/A.client.luau');
function patch(group,before,after,cli=false){

 let src=cli?client:ui;
 if(!src.includes(before))throw Error(before);
 src=src.replace(before,()=>after);
 if(cli)client=src;else ui=src;
}
patch("defence","local problem=a.issue[key]",`local problem=a.issue[key]
		if problem=="нет стрелка" and s.items[key] then
			n.action={"crewPick",s.items[key].place}
		end`);
patch("defence",'text(label,0,16,w,16,problem,12,"FFDE69")',`text(label,0,16,w,16,problem=="нет стрелка" and "+ Стрелок" or problem,12,"FFDE69")`);
patch("defence",'local center=btn(sea,198,98,56,89,nil,{"store"},"wood")',`local center=btn(sea,198,98,56,89,nil,{"fleet"},"navy")`);
patch("defence",'text(center,0,3,56,41,"Твой\\nплот",13)',`text(center,0,3,56,41,"Катера",12)`);
patch("defence",'text(center,0,46,56,39,"пушек\\n"..a.count,12)',`text(center,0,46,56,39,#a.boats,23)`);
patch("defence",'btn(root,426,7,96,46,"Катера · "..#a.boats,{"fleet"},"navy",13)',`btn(root,426,7,96,46,"Экипаж +",{"hire"},"navy",13)`);
patch("side",'for _,uid in a.sides[u.arg] do','for i,uid in a.sides[u.arg] do');
patch("side",'row(l,gun(item.id),a.issue[uid] or who and who.name or "нет стрелка","g_"..item.id,{"select",uid})',`local y=2+math.floor((i-1)/2)*80
			local n=btn(l,2+(i-1)%2*122,y,116,73,nil,{"select",uid},"blue")
			art(n,40,0,36,32,"g_"..item.id)
			text(n,1,32,114,19,gun(item.id),12)
			text(n,1,51,114,21,a.issue[uid] or who and who.name or "нет стрелка",12,a.issue[uid] and "FFE480" or "B7FFDF")
			l.canvas=math.max(l.canvas,y+76)`);
patch("orders",'for i,ord in orders do row(l,ord[1],ord[2],ord[3],{"command",key,B.commands[i]},(s.orders[key] or 1)==i,54) end',`for i,ord in orders do
			local n=btn(l,2+(i-1)%2*122,2+math.floor((i-1)/2)*121,116,114,nil,
				{"command",key,B.commands[i]},(s.orders[key] or 1)==i and "chosen" or "blue")
			art(n,37,4,42,38,ord[3])
			text(n,2,43,112,23,ord[1],15)
			text(n,4,67,108,43,ord[2],12,"DBEEFF")
		end`);
patch("stars",'row(l,"Спасти бойца","В воде ★, в лагерях ★★ и ★★★","q_cagei",nil,false,66)\n\t\trow(l,"Торговый город","За монеты ★, после 8-го дня также ★★ и ★★★","q_tenti",nil,false,68)',`row(l,"Наём · торговый город","Закрой окно. У бойца в городе выбери «Нанять».", "q_tenti",nil,true,76)
		row(l,"За монеты","★ "..S.hire[1].."   ★★ "..S.hire[2].."   ★★★ "..S.hire[3].." · со дня "..(S.cityAfter+1).." для 2–3★","q_person",nil,false,70)
		row(l,"Спасти бойца","В воде ★, в лагерях ★★ и ★★★","q_cagei",nil,false,64)`);
patch("stars",'local n=btn(p,(i-1)%2*127,51,121,66,nil,{"crewPick",slot},"blue")',`local n=btn(p,(i-1)%2*127,51,121,66,nil,{"crewPick",slot},"navy")`);
patch("stars",'art(n,2,2,39,42,who.portrait)',`art(n,2,1,38,44,who.portrait)`);
patch("stars",'text(n,42,0,77,15,title,12,"DAEFFF",true)','text(n,42,0,77,15,title.." ›",12,"99F8ED",true)');
patch("picker",'local l=list(true)\n\t\tif s.crew[u.arg] then row(l,"Освободить","снять с поста","q_person",{"crew",u.arg},false,46) end',`local l=scroll(p,0,51,p.w,185,v)
		local wide=p.w>248
		if s.crew[u.arg] then
			if wide then btn(p,262,0,175,46,"Снять с поста",{"crew",u.arg},"navy")
			else row(l,"Освободить","снять с поста","q_person",{"crew",u.arg},false,46) end
		end`);
patch("picker",'for _,uid in ids do\n\t\t\tlocal who=state.roster[uid]',`local shown=0
		for _,uid in ids do
			local who=state.roster[uid]
			if wide then
				if u.arg=="master" and who.soldier then continue end
				local y=2+math.floor(shown/3)*91
				local n=btn(l,2+shown%3*237,y,230,84,nil,not who.down and {"crew",u.arg,uid} or nil,
					s.crew[u.arg]==uid and "chosen" or a.where[uid] and "navy" or "blue")
				art(n,4,8,62,64,who.portrait or "q_person")
				text(n,68,1,158,22,who.name,15,nil,true)
				text(n,68,23,158,18,string.rep("★",who.level),13,"FFDC56",true)
				text(n,68,41,158,20,who.short or "Команда плота",12,nil,true)
				text(n,68,61,158,20,who.down and "Без сознания" or a.where[uid] or "Свободен",12,
					who.down and "FFB5A1" or a.where[uid] and "DBEEFF" or "9BFFBC",true)
				shown+=1
				l.canvas=math.max(l.canvas,y+88)
				continue
			end`);
patch("picker",'scheme(root,u,state,a)\n\t\tpanel(rect(root,474,60,248,295),u,state,a)',`if u.view=="crew" then
			panel(rect(root,10,60,712,295),u,state,a)
		else
			scheme(root,u,state,a)
			panel(rect(root,474,60,248,295),u,state,a)
		end`);
patch("workshop",'local recipes=kind=="boat" and B.order or D.order',`local recipes=kind=="boat" and B.order or D.order
	local need,low
	for _,key in D.order do
		local first=a.users[key] and a.users[key][1]
		if first and (not low or first.left/first.max<low.left/low.max) then need,low=key,first end
	end
	if low and low.left<low.max and not s.queue[1] then
		btn(root,327,7,193,46,"Меньше всего · "..low.left.."/"..low.max.."\\n"..ammo[need],{"category","ammo",need},"gold",13)
	end
	if kind=="ammo" then
		recipes=table.clone(recipes)
		table.sort(recipes,function(x,y)
			local f,g=a.users[x] and a.users[x][1],a.users[y] and a.users[y][1]
			local left,right=f and f.left/f.max or 2,g and g.left/g.max or 2
			return left<right or left==right and x<y
		end)
	end`);
patch("workshop",'local h=math.max(138,#users*34+12)','local h=math.max(88,#users*34+12)');
patch("workshop",'art(n,6,12,81,75,k==','art(n,18,3,55,49,k==');
patch("workshop",'text(n,1,89,92,42,ammo[k],14)','text(n,1,52,92,34,ammo[k],13)');
patch("paid",'if v=="side" then',`if v=="paid" then
		header(p,"Цены в Robux")
		local l=list()
		for _,id in D.paid do
			local def=G.byId[id]
			row(l,def.title.." · "..def.robux.." R$",def.productId==0 and "Пока не продаётся" or "Только просмотр","g_"..id,nil,false,54)
		end
	elseif v=="side" then`);
patch("paid",'text(root,525,6,146,47,u.notice or (state.owner and "" or "Управляет капитан"),12,"FFF4BA")',`if u.tab==1 and not u.notice then
		btn(root,529,7,137,46,"Пушки · R$",{"paid"},"navy",14)
	else
		text(root,525,6,146,47,u.notice or (state.owner and "" or "Управляет капитан"),12,"FFF4BA")
	end`);
patch("paid","local pages={store=true","local pages={paid=true,store=true",true);
fs.writeFileSync('tools/ab/B.luau',ui);
fs.writeFileSync('tools/ab/B.client.luau',client);
