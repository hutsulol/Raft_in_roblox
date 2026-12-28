// Чёрный ящик для наблюдателей. Права, действия и критерии успеха не выводятся.
const fs=require('fs'),cp=require('child_process'),path=require('path'),crypto=require('crypto');
const dir='out/ab/work', cmd=(name,args)=>cp.execFileSync(name,args,{encoding:'utf8',maxBuffer:1e7});
function get(v,paths,render=true){
 fs.mkdirSync(dir,{recursive:true});
 const tmp=dir+'/'+process.pid+'.json';
 cmd('bin/lune.exe',['run','tools/ab/run.luau',v,tmp,...paths]);
 const data=JSON.parse(fs.readFileSync(tmp)),images={};
 for(let obj of Object.values(data)){
  if(!obj.root)continue;
  const hash=crypto.createHash('sha256').update(JSON.stringify(obj.root)).digest('hex').slice(0,14);
  obj.image=path.resolve(dir,hash);
  if(!fs.existsSync(obj.image+'-1920.png'))images[hash]=obj.root;
 }
 if(render&&Object.keys(images).length){
  fs.writeFileSync(tmp,JSON.stringify(images));
  const result=cmd('powershell.exe',['-NoProfile','-NonInteractive','-Command',
   "& ([scriptblock]::Create((Get-Content -Raw -Encoding UTF8 tools/ab/paint.ps1))) '"+tmp+"' '"+path.resolve(dir)+"'"]);
  if(result.trim())fs.appendFileSync('out/ab/work/paint.log',result);
 }
 fs.unlinkSync(tmp);return data;
}
module.exports=get;
if(require.main===module){
 const [token,w,...args]=process.argv.slice(2);
 const v={oak:"A",elm:"B",ash:"F"}[token],width=Number(w),height={812:375,844:390,1920:1080}[width],s={812:1,844:750/732,1920:1.65}[width];
 const data=get(v,args),groups={};
 for(const k of args){
  const o=data[k],file=o.image?o.image+'-'+w+'.png':'game';
  if(!groups[file])groups[file]={file,seq:[],zones:Object.values(o.zones).map(([x,y,a,b],i)=>
     (i+1)+'@'+[x*s+(width-732*s)/2,y*s+(height-363*s)/2,a*s,b*s].map(Math.round).join(',')).join(' '),
     scroll:(o.more?'d':'')+(o.up?'u':'')};
  groups[file].seq.push(k);
 }
 console.log(JSON.stringify(Object.values(groups)));
}
