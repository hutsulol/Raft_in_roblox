// node tools/dens_check/export.cjs <exports> из корня проекта. Только чтение GLB и JSON.
const fs = require("node:fs");
const path = require("node:path");
const dir = process.argv[2];
const packs = {DenDefs:[], HomeDefs:[], BusinessDefs:[]};
function lua(x) {
    if (Array.isArray(x)) return "{"+x.map(lua).join(",")+"}";
    if (!x || typeof x !== "object") return JSON.stringify(x);
    return "{"+Object.entries(x).filter(([,v])=>v!=null).map(([k,v])=>k+"="+lua(v)).join(",")+"}";
}
for (const file of fs.readdirSync(dir).sort()) {
    if (!/^(Den|Camp|Home|Biz)_.*\.json$/.test(file)) continue;
    const d = JSON.parse(fs.readFileSync(path.join(dir,file)));
    const b = fs.readFileSync(path.join(dir,d.name+".glb"));
    const g = JSON.parse(b.toString("utf8",20,20+b.readUInt32LE(12)));
    // Центры ограничивающих боксов MeshPart. У подвижных узлов есть ещё translation.
    const centers = {};
    for (const n of g.nodes) {
        if (n.mesh==null) continue;
        if (!d.meshTexture[n.name] || n.rotation || n.scale || n.matrix) throw Error(n.name);
        const a = g.accessors[g.meshes[n.mesh].primitives[0].attributes.POSITION];
        centers[n.name] = a.min.map((x,i)=>+((x+a.max[i])/2+(n.translation?.[i]||0)).toFixed(5));
    }
    if (Object.keys(centers).length!==Object.keys(d.meshTexture).length) throw Error(file);
    const out = d.moves ? packs.BusinessDefs : d.guardPosts ? packs.DenDefs : packs.HomeDefs;
    out.push(d.name+" = {", "\tname="+lua(d.name)+",", "\tcenters="+lua(centers)+",",
        "\tmeshTexture="+lua(d.meshTexture)+",","\tcolliders={");
    for (const c of d.colliders) out.push("\t\t"+lua([ ...c.p,...c.size,c.yawDegrees ])+",");
    out.push("\t},");
    for (const k of ["lights","guardPosts","loot","marks","moves","steps"]) {
        if (d[k]) out.push("\t"+k+"="+lua(d[k])+",");
    }
    out.push("},");
}
for (const [k,v] of Object.entries(packs)) {
    fs.writeFileSync("src/ServerScriptService/"+k+".lua",
        "-- tools/dens_check/export.cjs. Коллайдеры: x,y,z, ширина, высота, глубина, угол Y в градусах.\nreturn {\n"+v.join("\n")+"\n}\n");
}
