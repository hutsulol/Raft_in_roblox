// Расчёт экономики по игровым дням (1 день = 500 с). node sim.js → sim.json
const fs=require('fs'),D=JSON.parse(fs.readFileSync(__dirname+'/data.json','utf8'));
const rng=s=>()=>((s=Math.imul(s^s>>>15,1|s))^(s+=Math.imul(s^s>>>7,61|s)),((s^s>>>14)>>>0)/4294967296);
const WAGE=8,FOOD=3,CYCLE=[.7,.9,0,1,1.5];                     // ночь 5,6,7(тихо),8,9(большой рейд)
const BASE=n=>9+2.8*(n-5)+.06*(n-5)**2;                  // сила рейда по дню
const raid=(n,r=4)=>n<5?0:Math.min(BASE(n),D.raidCap[r])*CYCLE[(n-5)%5]; // и потолок по званию
const P={'Новичок':{cap:.3,skill:.8,act:35},'Обычный':{cap:.45,skill:1,act:60},'Сильный':{cap:.65,skill:1.2,act:90}};
function run(prof,seed,opt={}){
 const R=rng(seed),o={tribute:1,cozy:1,garrison:1,...opt},pr=P[prof],DAYS=opt.days||60;
 const s={coins:0,rank:0,men:0,beds:0,isl:[],hero:{},gear:0,guns:[],boats:[],b:{scrap:0},cozy:0,own:0};
 const at={},log=[];let lost=0,rebel=0,raids=0,stuck=0,maxStuck=0,spent={};
 const pay=(p,k)=>{s.coins-=p;spent[k]=(spent[k]||0)+p;s.own++};
 const heroDef=()=>10+Object.values(s.hero).reduce((a,x)=>a+x.def,0);
 const need=()=>s.isl.reduce((a,i)=>a+D.islands[i.t-1].guard,0), crew=()=>s.boats.reduce((a,x)=>a+x.crew,0);
 const mul=()=>s.gear?D.men[s.gear-1].mul:1;
 const deck=()=>Math.max(0,s.men-(o.garrison?s.isl.reduce((a,i)=>a+i.g,0):0)-crew());
 const def=()=>heroDef()*pr.skill+deck()*3*mul()+s.guns.reduce((a,x)=>a+x.def,0)+s.boats.reduce((a,x)=>a+x.def,0);
 const food=()=>6+D.buildings.reduce((a,b)=>a+(b.food&&s.b[b.id]!=null?b.food*D.mult[s.b[b.id]]:0),0);
 const income=()=>{const k=1+(o.cozy?Math.min(.2,s.cozy/1000):0);return {b:D.buildings.reduce((a,b)=>a+(s.b[b.id]!=null?b.inc*D.mult[s.b[b.id]]:0),0)*k,
  t:o.tribute*s.isl.reduce((a,i)=>a+D.islands[i.t-1].tribute*(i.o>=70?1:i.o>=40?.6:.2),0)*k}};
 for(let day=1;day<=DAYS;day++){
  if(day==3)s.b.fish=0;
  const inc=income();let g=inc.b+inc.t+pr.act*(1+day/30);
  const hungry=s.men*FOOD>food();
  s.coins+=g-s.men*WAGE;if(s.coins<0)s.coins=0;
  // захват
  const T=Math.min(5,s.rank+1);let capd=0;
  if(day>=3&&s.isl.length<12&&R()<pr.cap){const t=R()<.65?T:Math.max(1,T-1),I=D.islands[t-1];
   const pw=heroDef()*pr.skill*1.6+Math.min(deck(),6)*3*mul()+s.boats.reduce((a,x)=>a+x.def*.5,0);
   if(R()<1/(1+Math.exp(-5*(pw/I.power-.85)))){capd=I.reward;s.coins+=I.reward*(1+day/60);s.isl.push({t,o:60,g:0});s.men+=I.men;}}
  // гарнизоны
  if(o.garrison){let free=Math.max(0,s.men-crew()-Math.ceil(s.men*.25));for(const i of s.isl){const n=D.islands[i.t-1].guard;i.g=Math.min(n,free);free-=i.g}}
  for(const i of s.isl){const n=D.islands[i.t-1].guard;i.o+=(o.garrison?(i.g>=n?8:-5*(n-i.g)):8)+(hungry?-8:2);i.o=Math.max(0,Math.min(100,i.o))}
  const was=s.isl.length;s.isl=s.isl.filter(i=>i.o>0);rebel+=was-s.isl.length;
  // ночь
  const p=raid(day,s.rank)*(.9+R()*.2),d=def();
  if(p){raids++;if(R()<1/(1+Math.exp(7*(d/p-.92)))){lost++;s.coins*=.9;s.coins=Math.max(0,s.coins-30);if(s.men&&R()<.5)s.men--;s.isl.forEach(i=>i.o-=4)}else s.coins+=40*(1+day/15)*CYCLE[(day-5)%5]}
  s.coins=Math.max(0,s.coins-s.boats.reduce((a,x)=>a+x.price*.02,0));
  // звание
  const nx=D.ranks[s.rank+1];
  if(nx&&s.isl.length>=nx.isl&&s.men>=nx.men&&s.boats.length>=nx.boats&&s.cozy>=nx.cozy&&day>=nx.night){s.rank++;at[nx.n]=day}
  // покупки
  let bought=0;
  for(let k=0;k<12;k++){const r=s.rank+1,c=[];
   const add=(w,price,f,key)=>price<=s.coins*1&&c.push([w,price,f,key]);const want=[];
   const defNeed=Math.max(raid(day+1,s.rank),raid(day+2,s.rank),raid(day+3,s.rank))*1.15>def();
   const DL=[...D.hero.filter(x=>x.r<=r&&!(s.hero[x.g]&&s.hero[x.g].def>=x.def)).map(x=>({v:x.def-(s.hero[x.g]?.def||0),p:x.price,f:()=>s.hero[x.g]=x,k:'снаряжение'})),
    ...D.guns.filter(x=>x.r<=r&&s.guns.filter(y=>y.n==x.n).length<3).map(x=>{const q=s.guns.filter(y=>y.n==x.n).length;return{v:x.def,p:Math.round(x.price*(1+.25*q)),f:()=>s.guns.push(x),k:'оборона'}}),
    ...(s.gear<4&&D.men[s.gear].r<=r?[{v:deck()*3*(D.men[s.gear].mul-mul())+.1,p:D.men[s.gear].price,f:()=>s.gear++,k:'бойцы'}]:[]),
    ...(s.b.yard!=null?D.boats.filter(x=>x.r<=r&&(x.n!='Флагман'||!s.boats.some(b=>b.n==x.n))&&s.boats.length<6&&deck()>=x.crew).map(x=>({v:x.def-x.crew*3*mul(),p:x.price,f:()=>s.boats.push(x),k:'флот'})):[])].sort((a,b)=>a.p/a.v-b.p/b.v);
   const bed=D.beds.filter(x=>x.r<=r).sort((a,b)=>a.price/a.places-b.price/b.places||b.places-a.places)[0],small=D.beds[0];
   const inRaft=s.men-(o.garrison?s.isl.reduce((a,i)=>a+i.g,0):0);
   const fb=s.men*FOOD>food()*.95&&D.buildings.filter(b=>b.food&&b.r<=r).map(b=>s.b[b.id]==null?[b.price,()=>s.b[b.id]=0,b.food]:s.b[b.id]<3?[D.up[s.b[b.id]],()=>s.b[b.id]++,b.food*(D.mult[s.b[b.id]+1]-D.mult[s.b[b.id]])]:null).filter(x=>x&&x[0]).sort((a,b)=>a[0]/a[2]-b[0]/b[2])[0];
   if(s.beds<inRaft)want.push((x=>[x.price,()=>s.beds+=x.places,'жильё'])(bed.price<=s.coins?bed:small));
   else if(fb)want.push([fb[0],fb[1],'еда']);
   else if(defNeed&&DL[0])want.push([DL[0].p,DL[0].f,DL[0].k]);
   else{
    if(nx&&s.cozy<nx.cozy&&k%2==0)want.push([s.cozy<24?20:[0,45,75,95,110][s.rank],()=>s.cozy+=s.cozy<24?4:[0,5,8,9,10][s.rank],'уют']);
    else if(s.rank>=1&&s.b.barrack==null)want.push([800,()=>s.b.barrack=0,'здания']);
    else if(s.rank>=2&&s.b.yard==null)want.push([1800,()=>s.b.yard=0,'здания']);
    else if(nx&&s.rank>=2&&s.boats.length<nx.boats&&DL.find(x=>x.k=='флот')){const x=DL.find(x=>x.k=='флот');want.push([x.p,x.f,x.k])}
    else if(nx&&s.b.barrack!=null&&s.men<nx.men+2&&s.men<30)want.push([300+100*(s.hired||0),()=>{s.men++;s.hired=(s.hired||0)+1},'бойцы']);
    else{const eb=D.buildings.filter(b=>b.inc&&b.r<=r).map(b=>s.b[b.id]==null?(b.price?[b.price,()=>s.b[b.id]=0,b.inc]:null):s.b[b.id]<3?[D.up[s.b[b.id]],()=>s.b[b.id]++,b.inc*(D.mult[s.b[b.id]+1]-D.mult[s.b[b.id]])]:null).filter(Boolean).sort((a,b)=>a[0]/a[2]-b[0]/b[2])[0];
     if(eb)want.push([eb[0],eb[1],'здания']);else if(DL[0])want.push([DL[0].p,DL[0].f,DL[0].k]);else if(s.cozy<400)want.push([900,()=>s.cozy+=14,'уют'])}}
   if(!want.length||want[0][0]>s.coins)break;pay(want[0][0],want[0][2]);want[0][1]();bought++}
  if(bought||s.rank>at._r){stuck=0}else maxStuck=Math.max(maxStuck,++stuck);
  log.push({day,inc:Math.round(inc.b+inc.t),t:Math.round(inc.t),coins:Math.round(s.coins),def:Math.round(def()),raid:Math.round(raid(day,s.rank)),rank:s.rank,men:s.men,isl:s.isl.length,boats:s.boats.length,beds:s.beds});
 }
 return{at,log,lostShare:lost/Math.max(1,raids),rebel,maxStuck,spent}}
const med=a=>{a=[...a].sort((x,y)=>x-y);return a[Math.floor(a.length/2)]};
const N=200,out={prof:{},variants:[]};
const sum=(prof,opt)=>{const rs=Array.from({length:N},(_,i)=>run(prof,1000+i*7919,opt));const o={ranks:{},share:{}};
 for(const r of D.ranks.slice(1)){o.ranks[r.n]=med(rs.map(x=>x.at[r.n]??999));o.share[r.n]=rs.filter(x=>x.at[r.n]).length/N}
 o.lost=+(rs.reduce((a,x)=>a+x.lostShare,0)/N).toFixed(3);o.rebel=+(rs.reduce((a,x)=>a+x.rebel,0)/N).toFixed(2);o.stuck=med(rs.map(x=>x.maxStuck));
 o.days=[1,5,10,15,20,30,40,50,60].map(d=>{const L=rs.map(x=>x.log[d-1]);const q={day:d};for(const k of['inc','t','coins','def','raid','men','isl','boats','beds'])q[k]=med(L.map(x=>x[k]));return q});
 const sp={};rs.forEach(x=>Object.entries(x.spent).forEach(([k,v])=>sp[k]=(sp[k]||0)+v/N));o.spent=Object.fromEntries(Object.entries(sp).map(([k,v])=>[k,Math.round(v)]));return o};
for(const p in P)out.prof[p]=sum(p);
for(const [n,o] of [['Как в плане',{}],['Без дани с островов',{tribute:0}],['Острова без гарнизонов',{garrison:0}]])out.variants.push({n,...sum('Обычный',o)});
out.raid=Array.from({length:40},(_,i)=>Math.round(raid(i+1)));
// как в игре сейчас
const h=[...D.hero,...D.men,...D.guns,...D.boats].reduce((a,x)=>a+x.price,0)+D.buildings.reduce((a,b)=>a+b.price,0)+D.buildings.length*2700;
out.shopTotal=h;out.now={fish:Math.round(365/((1.5+7+5.5+2))*.75*1.18*1.25),farm0:Math.round((6*37-25)*24),farm3:Math.round((6*37*3-25)*24)};
fs.writeFileSync(__dirname+'/sim.json',JSON.stringify(out));
if(require.main===module){for(const p in out.prof){const x=out.prof[p];console.log(p,JSON.stringify(x.ranks),JSON.stringify(x.share),'проигр',x.lost,'бунт',x.rebel,'застой',x.stuck,JSON.stringify(x.spent));console.table(x.days)}
out.variants.forEach(v=>console.log(v.n,JSON.stringify(v.ranks),v.lost,v.rebel));console.log(out.shopTotal,out.now,out.raid.join(' '))}
