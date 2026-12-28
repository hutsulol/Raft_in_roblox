const fs=require('fs'),path=require('path'),cp=require('child_process'),get=require('./play');
const scenes=[
 ['defence','Оборона','1','1'],
 ['workshop','Мастерская','3','3'],
 ['ammo','Запас снарядов','3:5','3:4'],
 ['side','Передний борт','2:8','2:8'],
 ['picker','Выбор стрелка','1:6:16','1:6'],
 ['orders','Приказы','4:22','4:22'],
 ['soldier','Смена бойца','6:18','6:18'],
 ['hire','Наём','5:15','5:15'],
 ['paid','Платные пушки · склад и справочник','7:4','7:23']
];
const a=get('A',scenes.map(s=>s[2])),b=get('B',scenes.map(s=>s[3]));
const rows=[];
for(const [id,title,x,y] of scenes)for(const w of [812,844,1920]){
 rows.push({title,a:a[x].image+'-'+w+'.png',b:b[y].image+'-'+w+'.png',output:path.resolve('out/ab/'+id+'-'+w+'.png')});
}
fs.writeFileSync('out/ab/work/pairs.json',JSON.stringify(rows));
cp.execFileSync('powershell.exe',['-NoProfile','-NonInteractive','-Command',"& ([scriptblock]::Create((Get-Content -Raw -Encoding UTF8 tools/ab/pairs.ps1))) out/ab/work/pairs.json"],{stdio:'inherit'});
console.log(rows.length+' пар');
