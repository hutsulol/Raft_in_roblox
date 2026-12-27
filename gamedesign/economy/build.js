// node sim.js && node build.js → index.html
const fs=require("fs"),r=f=>fs.readFileSync(__dirname+"/"+f,"utf8");
fs.writeFileSync(__dirname+"/index.html",r("page.html").replace("__DATA__",()=>JSON.stringify(JSON.parse(r("data.json")))).replace("__SIM__",()=>r("sim.json")));
