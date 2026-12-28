// Пересчёт по сохранённым нажатиям, без чтения оценок наблюдателем.
const fs=require("fs"),get=require("./play");
const trace=JSON.parse(fs.readFileSync("out/ab/traces.json","utf8"));
const screens={812:[1,375],844:[750/732,390],1920:[1.65,1080]};
const results=[];
function testPoint(z,x,y){return x>=z[0]&&y>=z[1]&&x<z[0]+z[2]&&y<z[1]+z[3]}
function scatter(z,scale,seed){
 let hits=0,blank=0;
 const rand=()=>((seed=(Math.imul(seed,1664525)+1013904223)>>>0)/4294967296);
 function disk(radius){const t=rand()*Math.PI*2,r=Math.sqrt(rand())*radius;return [r*Math.cos(t),r*Math.sin(t)]}
 const [x,y,w,h]=z.box;
 if(w<=0||h<=0||x<0||y<0||x+w>732||y+h>363)throw Error('outside: '+z.act);
 if(Object.values(z.near).some(r=>testPoint(r,x+w/2,y+h/2)))throw Error('overlap: '+z.act);
 if(scale===1.65)return [0,0];
 for(let i=0;i<1000;i++){
  const a=disk(22),b=disk(6),px=x+w/2+(a[0]+b[0])/scale,py=y+h/2+(a[1]+b[1])/scale;
  if(!testPoint(z.box,px,py)){
   if(Object.values(z.near).some(r=>testPoint(r,px,py))) hits++;
   else blank++;
  }
 }
 return [hits,blank]
}
const valid=[
 /^(auto\/|select\/g3|crewPick\/raft\/g3|crew\/raft\/g3\/(soldier:[34]|mate\w+)|side\/1)$/,
 /^(side\/1|select\/g5)$/,
 /^(category\/ammo(\/Pulemet_lvl_1)?|item\/Pulemet_lvl_1|order\/ammo\/Pulemet_lvl_1)$/,
 /^(select\/Patrol|orders|command\/Patrol\/Ко мне)$/,
 /^(hire|close|prompt|crewPick\/Patrol\/(driver|gunner))$/,
 /^(select\/Patrol|crewPick\/Patrol\/gunner|crew\/Patrol\/gunner\/soldier:3)$/,
 /^(paid|close)$/,
 /^close$/
];
for(const v of ['A','B','F']){
 const rows=trace.filter(r=>r[v]);
 if(!rows.length)continue;
 const lines=[...new Set(rows.flatMap(r=>r[v].paths))], data=get(v,lines,false);
 for(const r of rows){
  const paths=r[v].paths;
  if(paths.length!==8)throw Error('Missing tasks '+r.role);
  paths.forEach((key,i)=>{
   const step=data[key],acts=Object.values(step.path);
   if(+key.split(':')[0]!==i+1||key.split(':').length!==acts.length+1)throw Error(v+' '+r.role+' invalid '+key);
   const answer=i===1?r[v].why:i===6?r[v].price:'';
   const done=!!step.done&&(i!==1||answer==='ko')&&(i!==6||answer===899);
   let wrong=0,taps=0,scroll=0,hits=0,empty=0;
   const [scale]=screens[r.width];
   for(const z of acts){
    if(z.act==='city')continue;
    if(z.act==='d'||z.act==='u'){scroll++;continue}
    const [near,miss]=scatter(z,scale,(1+trace.indexOf(r))*49157+i*673+taps*71);
    hits+=near;empty+=miss;taps++;
    if(!valid[i].test(z.act))wrong++;
   }
   results.push({role:r.role,width:r.width,order:r.order,version:v,task:i+1,key,done,taps,scroll,wrong,dead:!done,thumbTrials:r.width===1920?0:1000*taps,neighbour:hits,empty,answer,points:acts.filter(z=>z.box).map(z=>{
    const [x,y,w,h]=z.box;
    return Math.round((r.width-732*scale)/2+(x+w/2)*scale)+':'+Math.round((screens[r.width][1]-363*scale)/2+(y+h/2)*scale);
   }).join(' '),actions:acts.map(z=>z.act).join(' → ')});
  });
 }
}
const columns=Object.keys(results[0]);
fs.writeFileSync('out/ab/results.csv',[columns,...results.map(r=>columns.map(k=>r[k]))].map(row=>row.map(x=>JSON.stringify(x)).join(',')).join('\n')+'\n');
for(const t of [0,1,2,3,4,5,6,7,8]){
 const sums=[];
 for(const v of ['A','B','F']){
  const rows=results.filter(x=>x.version===v&&(!t||x.task===t));
  if(!rows.length)continue;
  const sum=k=>rows.reduce((s,x)=>s+Number(x[k]),0);
  sums.push(v+': '+['done','taps','scroll','wrong','dead','neighbour','empty','thumbTrials'].map(sum).join('/'))
 }
 console.log(t,...sums);
}
for(const r of trace){
 console.log(r.role,results.filter(x=>x.role===r.role).map(x=>x.version+x.task+(x.done?'+':'-')+(x.taps+x.scroll)).join(' '));
}
