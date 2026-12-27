// Расчёт 30 дней: node sim.js -> sim.json. День 500 с (380 день + 120 ночь).
const fs=require('fs'),D=JSON.parse(fs.readFileSync(__dirname+'/data.json','utf8'));
const rng=s=>()=>((s=Math.imul(s^s>>>15,1|s))^(s+=Math.imul(s^s>>>7,61|s)),((s^s>>>14)>>>0)/4294967296);
const P={'Новичок':{hook:.26,skill:.72,isl:.6},'Обычный':{hook:.36,skill:1,isl:.85},'Сильный':{hook:.46,skill:1.25,isl:1}};
const MULT=[1,1.5,2,3],UP=[400,700,1600],hpK=n=>Math.max(.6,1+.06*(n-5)),dmK=n=>Math.max(1,1+.04*(n-5));
const ZONE=[5,10,15,20,25,30]; // дни очистки зон
// ночной бой по секундам
function fight(n,s,R,skill,o={}){const pl=o.players||1,ps=1+.35*(pl-1);
 const N=D.nights[n-1],boss=[10,20,30].includes(n),lim=boss?300:120,k=hpK(n)*ps,nm=(boss?1:n>11?D.press2:1)*(s.mercy?.75:1);
 const ships=[],men=[];let i=0;const wave=()=>[0,28,56][i++%3]+R()*6;
 for(const t in N.b)for(let q=0;q<N.b[t];q++){const b=D.boats[t],B=t.startsWith('boss');ships.push({t,at:B?20:wave(),hp:b.hull*(B?ps:k)*(s.mercy?.8:1),dps:b.dps*dmK(n)*(B?.75:nm)*(1+.15*(pl-1))})}
 for(let q=0;q<N.p;q++)men.push({at:wave()+6,hp:100*k});
 const total=ships.length+men.length;if(!total)return null;
 let raft=s.tiles*10+s.iron*15,max=raft,hero=100,down=0,sold=s.men.map(()=>100+s.gear*35),fleet=s.fleet.map(b=>({...b,hp:b.hull})),t=0,dead=0;
 const w=s.wpn,hd=w.dmg*w.rps*w.up*skill*(1+.15*s.wlv)*(1+.8*(pl-1));
 for(;t<lim;t++){
  const S=ships.filter(x=>x.hp>0&&t>=x.at+7),M=men.filter(x=>x.hp>0&&t>=x.at);
  if(ships.every(x=>x.hp<=0)&&men.every(x=>x.hp<=0))break;
  // игрок: сначала абордаж, иначе пушка/пулемёт по катерам
  if(down>0){down--;if(!down)hero=100}
  else if(M.length)M[0].hp-=hd;else if(S.length)S[0].hp-=Math.max(hd*.6,s.guns?(12+9*s.guns)*(1+.8*(pl-1))*skill:hd*.6);
  const live=sold.filter(h=>h>0).length;let sd=live*12*.6*D.soldierGear[s.gear].k;
  if(M.length){const m=M[M.length-1];m.hp-=sd}else if(S.length&&s.gear)S[S.length-1].hp-=sd*.5;
  for(const b of fleet)if(b.hp>0&&S.length){const e=S[S.length-1];e.hp-=b.dps*(1+.2*s.blv);b.hp-=e.dps*3.2}
  const guard=fleet.filter(b=>b.hp>0).length,busy=Math.min(.6,guard*.12);
  for(const x of S)raft-=x.dps*(1-busy);
  for(const m of M){const h=9.2*dmK(n)*.38;if(live&&R()<.6){const a=sold.findIndex(h=>h>0);if(a>=0){sold[a]-=h*.75;if(sold[a]<=0)dead++}}else if(!down){hero-=h*.8;if(hero<=0)down=12}else raft-=.7}
  if(raft<=0)break}
 return{win:raft>0,loss:Math.max(0,Math.min(1,1-raft/max)),t,dead,sunk:fleet.filter(b=>b.hp<=0).map(b=>b.id),killed:ships.filter(x=>x.hp<=0),km:men.filter(x=>x.hp<=0).length,total}
}
function run(prof,seed,opt={}){
 const R=rng(seed),pr=P[prof],log=[],at={};
 const s={W:0,L:0,Pl:0,I:0,C:0,tiles:9,iron:0,nets:0,col:0,men:[],gear:0,fleet:[],guns:0,wpn:D.weapons[0],wlv:0,blv:0,b:{},res:0,food:0,isl:0,done:{}};
 let lost=0;const sp={},news=new Set();let tw=0;const mark=(k,d)=>at[k]??=d;
 for(let d=1;d<=30;d++){
  const z=ZONE.filter(x=>x<d).length,rich=1+.08*z,hand=pr.hook*(d>10?.75:1)*(d>20?.75:1);
  const co=1+.4*((opt.players||1)-1),auto=Math.min(.55,s.nets*.02+s.col*.1*(1+.25*(s.b.col||0))),share=Math.min(.95,(hand+auto)*co);
  const g={W:D.ocean.Log*rich*share,L:D.ocean.Leaves*rich*share,Pl:D.ocean.Plastic*rich*share};
  // остров: рубка и камень
  const isl=d>=2?co*pr.isl*(18+d*1.1):0;s.W+=g.W+isl;s.L+=g.L;s.Pl+=g.Pl;if(d>=6)s.I+=pr.isl*(1+d*.18);
  // монеты
  const m=k=>s.b[k]!=null?MULT[s.b[k]]:0;
  // пресс: лишнее сверх нужного запаса
  const keep=d<6?50:d<12?90:d<24?150:240;const cap=(d<8?45:70)*(s.b.press!=null?MULT[s.b.press]*1.6:1);let pr0=Math.min(cap,Math.max(0,s.L-keep)+Math.max(0,s.Pl-keep));
  const fromL=Math.min(pr0,Math.max(0,s.L-keep));s.L-=fromL;s.Pl-=pr0-fromL;
  const inc={press:pr0*3,fish:307*m('fish')*.75,farm:240*m('farm')};
  if(d%3==0&&d>=6&&R()<pr.isl){s.isl++;inc.isl=150*(1+d/15);if(s.isl%2==0)s.res++}
  const crew=s.fleet.reduce((a,b)=>a+b.crew,0),wage=(s.men.length+crew)*8+(Object.keys(s.b).length+s.col)*11;
  s.C+=Object.values(inc).reduce((a,b)=>a+b,0)-wage;tw+=wage;if(s.C<0)s.C=0;
  // оружие из добычи
  const wp=D.weapons.filter(w=>w.d+(prof=='Новичок'?1:0)<=d).pop();if(wp!==s.wpn){s.wpn=wp}
  // события сюжета
  if(d==3){s.b.fish=0}if(d>=5&&!s.guns)s.guns=1;if(d>=12)s.guns=2;if(d>=19)s.guns=3;if(d>=25)s.guns=4;
  // покупки
  const fd=()=>(s.b.garden!=null?D.garden[s.b.garden]:0)+(s.b.meat!=null?D.meat[s.b.meat]:0)+12;const ppl=()=>s.men.length+s.fleet.reduce((a,b)=>a+b.crew,0)+s.col+['fish','press','garden','farm','water','meat'].filter(k=>s.b[k]!=null).length;const army=()=>s.men.length+s.fleet.reduce((a,b)=>a+b.crew,0);const beds=()=>s.b.barr!=null?D.beds[s.b.barr]:0;const ok=(n,a)=>(ppl()+n)*3<=fd()&&(!a||army()+n<=beds());const can=c=>s.W>=(c.W||0)&&s.L>=(c.L||0)&&s.Pl>=(c.Pl||0)&&s.I>=(c.I||0)&&s.C>=(c.C||0);
  const pay=c=>{for(const k in c)s[k]-=c[k]};const buy=(name,c,f)=>{if(can(c)){pay(c);f();mark(name,d);const g=/Бой|Казарма/.test(name)?'Бойцы и казарма':/Винт|Гвард/.test(name)?'Снаряжение бойцов':/Сторож|Перехв|Канон|Флаг|катер|Верфь/i.test(name)?'Катера и верфь':/Оружие/.test(name)?'Своё оружие':name=='пол'||name=='железо'?'Палуба и железо':'Хозяйство';(sp[g]??={C:0,W:0}).C+=c.C||0;sp[g].W+=c.W||0;if(name!='пол'&&name!='железо')news.add(d);return 1}return 0};
  const early=()=>{
   if(d>=4&&s.b.barr==null)return buy('Казарма',{W:60,Pl:20,L:24},()=>{s.b.barr=0;s.men.push(1)})||'wait';
   if(d>=6&&s.b.yard==null)return buy('Верфь',{W:90,Pl:30,L:32},()=>s.b.yard=0)||'wait';
   if(s.b.yard!=null&&!s.fleet.length)return buy('Первый катер',{W:60,Pl:20,L:24,C:D.crew},()=>s.fleet.push({...D.myBoats[0]}))||'wait';
   return 0};
  let e;while((e=early())===1);
  const hold=e==='wait';
  for(let q=0;q<60;q++){
   if(!hold&&s.tiles<9+d*2.3&&buy('пол',{W:2,Pl:2,L:4},()=>s.tiles++))continue;
   if(!hold&&d>=5&&s.nets<Math.min(10,d-3)&&buy('Сеть '+(s.nets+1),{L:8},()=>s.nets++))continue;
   const nb=[...D.myBoats].reverse().find(b=>d>=b.from&&(b.id!='flag'||!s.fleet.some(x=>x.id=='flag')));
   const slots=s.b.yard!=null?1+s.b.yard:1;
   if(nb&&s.b.yard!=null&&s.fleet.length<slots&&ok(nb.crew,1)&&buy(nb.n,{C:D.crew*nb.crew,W:nb.log,Pl:nb.plastic,L:nb.rope*4,I:nb.iron},()=>s.fleet.push({...nb})))continue;
   if(!hold&&s.fleet.length>=slots&&slots>1&&nb){const w=s.fleet.findIndex(b=>b.dps<nb.dps);if(w>=0&&nb.id!=='guard'&&ok(nb.crew-s.fleet[w].crew,1)&&buy(nb.n,{C:D.crew*(nb.crew-s.fleet[w].crew),W:nb.log,Pl:nb.plastic,L:nb.rope*4,I:nb.iron},()=>s.fleet[w]={...nb}))continue}
   if(d>=14&&s.iron<s.tiles*Math.min(.6,(d-12)*.05)&&s.W>160&&buy('железо',{W:6,I:.5},()=>s.iron++))continue;
   let hit=0,seen=0;for(const nx of D.plan.filter((x,i)=>!s.done[i]&&x[0]<=d+1)){if(++seen>4)break;const i=D.plan.indexOf(nx),[,k,l]=nx,N={"fish":"Рыбацкое место","press":"Работник пресса","farm":"Ферма овец","garden":"Огород","water":"Очистная станция","meat":"Мясная ферма","barr":"Казарма","yard":"Верфь"};let c,f,nm;
    if(k=='men'){if(s.men.length>=l){s.done[i]=1;hit=1;break}if(!ok(1,1))continue;c={C:200+80*(s.men.length-1)};f=()=>s.men.push(1);nm='Бойцов '+l}
    else if(k=='gear'){const g=D.soldierGear[l];c={C:g.p,I:g.iron};f=()=>s.gear=l;nm=g.n}
    else if(k=='col'){if(!ok(1))continue;c={C:350+150*(l-1),W:15};f=()=>s.col=l;nm='Ловец '+l}
    else if(k=='wlv'){c={C:200+150*l,I:4*l};f=()=>s.wlv=l;nm='Оружие +'+l}
    else if(k=='blv'){c={C:500+400*l,I:8*l};f=()=>s.blv=l;nm='Улучшение катеров '+l}
    else if(l==0){c={press:{C:350,W:20},garden:{C:250,W:40},farm:{C:500,W:48,L:12},water:{C:700,W:60,Pl:40},meat:{C:900,W:80,Pl:20}}[k];f=()=>s.b[k]=0;nm=N[k]}
    else{c={C:UP[l-1],W:D.upWood[l-1]};f=()=>s.b[k]=l;nm=N[k]+' '+l}
    if(buy(nm,c,()=>{f();s.done[i]=1})){hit=1;break}}
   if(hit)continue;break}
  const before={fleet:s.fleet.length};let f=null;
  if(D.nights[d-1].convoy){const c=D.nights[d-1].convoy;if(R()<.55+.3*pr.isl){s.W+=60*c;s.I+=4+3*c;s.C+=60*c}}
  else{const so={...s};if(opt.noboats)so.fleet=[];if(opt.nomen)so.men=[];if(opt.noguns)so.guns=0;if(opt.w1)so.wpn=D.weapons[1];if(opt.w1)so.wlv=0;f=fight(d,so,R,pr.skill,opt);if(f){s.mercy=!f.win;for(const x of f.killed){const b=D.boats[x.t];s.C+=b.pay*(1+(b.pay<100?d/15:0));s.I+=b.iron}s.C+=f.km*3;
   s.men.splice(0,Math.min(s.men.length,Math.round(f.dead*.35)));
   for(const id of f.sunk){const i=s.fleet.findIndex(b=>b.id==id);if(R()<.12)s.fleet.splice(i,1);else s.W-=s.fleet[i].log*.1}
   s.W-=Math.min(s.W,f.loss*(s.tiles*10+s.iron*15)*.15);if(!f.win){lost++;}s.W=Math.max(0,s.W)}}
  log.push({d,wood:Math.round(g.W+isl),coins:Math.round(Object.values(inc).reduce((a,b)=>a+b,0)),wage,auto:Math.round(auto/share*100),tiles:s.tiles,hp:s.tiles*10+s.iron*15,ppl:ppl(),food:fd(),crew:s.fleet.reduce((a,b)=>a+b.crew,0),men:s.men.length,fleet:s.fleet.length,W:Math.round(s.W),C:Math.round(s.C),I:Math.round(s.I),f});
 }
 return{log,at,lost,sp,tw,news}}
const med=a=>{a=a.filter(x=>x!=null).sort((x,y)=>x-y);return a.length?a[a.length>>1]:null},avg=a=>a.reduce((x,y)=>x+y,0)/a.length;
const out={};const NN=400;
for(const p in P){const rs=[...Array(NN)].map((_,i)=>run(p,i*7919+13));
 out[p]={days:[...Array(30)].map((_,i)=>{const q=k=>med(rs.map(r=>r.log[i][k]));const f=rs.map(r=>r.log[i].f).filter(Boolean);
  return{d:i+1,wood:q('wood'),coins:q('coins'),wage:q('wage'),auto:q('auto'),tiles:q('tiles'),hp:q('hp'),men:q('men'),ppl:q('ppl'),food:q('food'),crew:q('crew'),fleet:q('fleet'),W:q('W'),C:q('C'),I:q('I'),win:f.length?Math.round(100*avg(f.map(x=>+x.win))):null,loss:f.length?Math.round(100*med(f.map(x=>x.loss))):null,sec:f.length?med(f.map(x=>x.t)):null}}),
  at:Object.fromEntries([...new Set(rs.flatMap(r=>Object.keys(r.at)))].map(k=>[k,{day:med(rs.map(r=>r.at[k])),share:Math.round(100*rs.filter(r=>r.at[k]).length/NN)}])),news:[...Array(30)].map((_,i)=>Math.round(100*rs.filter(r=>r.news.has(i+1)).length/NN)),spend:Object.fromEntries(['Хозяйство','Бойцы и казарма','Катера и верфь','Снаряжение бойцов','Своё оружие','Палуба и железо'].map(g=>[g,{C:Math.round(avg(rs.map(r=>r.sp[g]?.C||0))),W:Math.round(avg(rs.map(r=>r.sp[g]?.W||0)))}])),wages:Math.round(avg(rs.map(r=>r.tw))),lost:+avg(rs.map(r=>r.lost)).toFixed(1)}}
const ab={};for(const [k,o] of Object.entries({'Всё есть':{},'Без катеров':{noboats:1},'Без бойцов':{nomen:1},'Без пушек':{noguns:1},'С одной острогой':{w1:1},'Один, без помощи':{noboats:1,nomen:1},'2 игрока':{players:2},'3 игрока':{players:3},'4 игрока':{players:4}})){const rs=[...Array(NN)].map((_,i)=>run('Обычный',i*7919+13,o));ab[k]=[10,15,20,25,29,30].map(n=>{const f=rs.map(r=>r.log[n-1].f).filter(Boolean);return{n,win:Math.round(100*avg(f.map(x=>+x.win))),loss:Math.round(100*med(f.map(x=>x.loss)))}})}
out.ab=ab;
fs.writeFileSync(__dirname+'/sim.json',JSON.stringify(out));
if(process.argv[2])for(const p in P){console.log(JSON.stringify([out[p].news,out[p].spend,out[p].wages]));console.log('##',p,'lost',out[p].lost);if(p=='Обычный'||process.argv[2]=='all')console.table(out[p].days);else console.log(out[p].days.map(x=>x.d+':'+x.win+'/'+x.loss).join(' '));console.log(Object.entries(out[p].at).map(([k,v])=>k+' '+v.day+(v.share<90?'('+v.share+'%)':'')).join(', '))}

if(process.argv[2])for(const k in ab)console.log(k,ab[k].map(x=>x.n+':'+x.win+'/'+x.loss).join('  '))
