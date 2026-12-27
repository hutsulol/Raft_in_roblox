// node sim.js && node build.js → index.html
const fs=require("fs"),r=f=>fs.readFileSync(__dirname+"/"+f,"utf8"),j=f=>JSON.stringify(JSON.parse(r(f)));
fs.writeFileSync(__dirname+"/index.html",r("page.html").replace("__DATA__",()=>j("data.json")).replace("__SIM__",()=>j("sim.json")).replace("__STORY__",()=>j("story.json")));
