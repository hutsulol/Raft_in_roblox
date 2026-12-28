-- Single source for the selected collection, shared by the Lune build and QA scripts.
local fs,serde=require("@lune/fs"),require("@lune/serde")
local pirate=table.find(require("@lune/process").args,"--pirates")~=nil
local file = if pirate then "pirates.json" else "design.json"
local islands,ids={},{}
for _,entry in serde.decode("json",fs.readFile("tools/wild_isles/"..file)) do
    islands[entry.key]=entry
    table.insert(ids,entry.key)
end
return {
    pirate=pirate, ids=ids, islands=islands,
    file=if pirate then "OceanPirateCoasts.rbxl" else "OceanWildIsles.rbxl",
    preview=if pirate then "PirateCoastsPreview" else "WildIslesPreview",
}
