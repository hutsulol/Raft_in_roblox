"""Blender 4.5 -b --factory-startup --python-exit-code 1 -P tools/gun_range/build/convert.py -- <ref/guns>"""
import json
import math
import shutil
import struct
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

ref = Path(sys.argv[sys.argv.index("--")+1])
paid = ref.parent/"donate_guns"
out = Path(__file__).resolve().parents[3] / "out/gun_range"
content = out / "content/RaftGunsLocal"
for folder in ("icons", "textures", "mesh"):
    (content / folder).mkdir(parents=True, exist_ok=True)
for texture in ("Fleet.png", "Emission.png"):
    assert (paid/"textures"/texture).read_bytes() == (ref/"textures"/texture).read_bytes()
    shutil.copyfile(ref/"textures"/texture, content/"textures"/texture)

header = b"version 2.00\n"
vertex = struct.Struct("<8f4x")


def read_mesh(file, count, size):
    data = file.read_bytes()
    assert data.startswith(header)
    h, v, f, nv, nf = struct.unpack_from("<HBBII", data, len(header))
    assert (h,v,f,nf) == (12,36,12,count) and nv > 0
    start = len(header)+h
    rows = np.array(list(vertex.iter_unpack(data[start:start+v*nv])))
    faces = np.array(list(struct.iter_unpack("<III", data[start+v*nv:])))
    assert faces.shape == (nf,3) and faces.max() < nv and np.isfinite(rows).all()
    assert np.allclose(np.ptp(rows[:,:3], axis=0), size, atol=1e-5)
    assert np.allclose(np.linalg.norm(rows[:,3:6],axis=1), 1, atol=.001)
    assert (rows[:,6:] >= -.001).all() and (rows[:,6:] <= 1.001).all(), file
    a,b,c = rows[faces,:3].transpose(1,0,2)
    cross = np.cross(b-a,c-a)
    assert (np.linalg.norm(cross,axis=1)>1e-10).all(), file
    assert (np.sum(cross * rows[faces,3:6].mean(axis=1),axis=1) > -1e-6).all(), file
    return rows,faces


def roblox(v):
    return v.x, v.z, v.y


def convert(name, obj, spec):
    mesh = obj.to_mesh()
    world = obj.matrix_world
    assert np.allclose(world, spec["matrix"], atol=.0001), obj.name
    normal = world.to_3x3().inverted().transposed()
    points = np.array([roblox(world @ v.co) for v in mesh.vertices])
    center = (points.min(0)+points.max(0))/2
    size = np.ptp(points,axis=0)
    uv = mesh.uv_layers.active.data
    mesh.calc_loop_triangles()
    vertices, faces = {}, []
    for tri in mesh.loop_triangles:
        ids = []
        # Перестановка Y и Z меняет ориентацию треугольника.
        for i in reversed(tri.loops) if world.determinant()>0 else tri.loops:
            pos = points[mesh.loops[i].vertex_index]-center
            n = roblox((normal @ mesh.corner_normals[i].vector).normalized())
            u,v = uv[i].uv
            key = vertex.pack(*pos,*n,u,1-v)
            ids.append(vertices.setdefault(key,len(vertices)))
        faces.append(struct.pack("<III",*ids))
    path = f"mesh/{name}_{obj.name}.mesh"
    (content/path).write_bytes(header+struct.pack("<HBBII",12,36,12,len(vertices),len(faces))
                               + b"".join(vertices)+b"".join(faces))
    read_mesh(content/path, spec["tri"], size)
    obj.to_mesh_clear()
    return dict(name=obj.name, path=path, center=center.tolist(), size=size.tolist(), triangles=len(faces))


models = {}
for path in sorted(p for root in (ref,paid) for group in ("models","shells") for p in (root/group).glob("*.json")):
    spec = json.loads(path.read_bytes())
    name = path.stem
    bpy.ops.wm.open_mainfile(filepath=str(path.with_suffix(".blend")), load_ui=False, use_scripts=False)
    parts = models[name] = [convert(name,bpy.data.objects[k],v) for k,v in spec["objects"].items() if v["tri"]]
    lo,hi = [[np.array(p["center"])+s*np.array(p["size"])/2 for p in parts] for s in (-1,1)]
    bounds = np.max(hi,axis=0)-np.min(lo,axis=0)
    assert np.allclose(bounds,np.array(spec["size"])[[0,2,1]],atol=.001), (name,bounds,spec["size"])
    assert sum(p["triangles"] for p in parts)==spec["tri"]
    print("OK",name,len(parts),bounds)
    if name!="Nest_Base" and not name.startswith("Bullet_"):
        shutil.copyfile(path.parents[1]/"icons"/(name+".png"),content/"icons"/(name+".png"))
for icon in (paid/"icons").glob("*_shell.png"):
    shutil.copyfile(icon,content/"icons"/icon.name)
assert len(models)==31
(out/"models.json").write_text(json.dumps(models,indent=2),encoding="utf-8")

# Контрольный кадр строится только из файлов поставки.
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 8
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = 2048, 1920
scene.render.resolution_percentage = 100
scene.world = bpy.data.worlds.new("Sky")
scene.world.color = (.55,.66,.85)
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
mat = bpy.data.materials.new("Fleet")
mat.use_nodes = True
nodes = mat.node_tree.nodes
bsdf = nodes.get("Principled BSDF")
for image, socket in (("Fleet", "Base Color"), ("Emission", "Emission Color")):
    node = nodes.new("ShaderNodeTexImage")
    node.image = bpy.data.images.load(str(content/"textures"/(image+".png")))
    if image == "Emission":
        node.image.colorspace_settings.name = "Non-Color"
    mat.node_tree.links.new(node.outputs["Color"],bsdf.inputs[socket])
bsdf.inputs["Emission Strength"].default_value = .7
bsdf.inputs["Roughness"].default_value = .68
bpy.ops.object.camera_add()
cam = scene.camera = bpy.context.object
cam.data.type, cam.data.ortho_scale = "ORTHO", 62
cam.location = (0,-86,50)
cam.rotation_euler = (-cam.location).to_track_quat("-Z","Y").to_euler()
rotation = cam.rotation_euler.to_matrix()
bpy.ops.object.light_add(type="SUN")
sun = bpy.context.object
sun.rotation_euler = (.55,-.6,-.3)
sun.data.energy, sun.data.angle = 3, .25
bpy.ops.mesh.primitive_plane_add(size=350)
floor = bpy.context.object
floor.location.z = -.1
bg = bpy.data.materials.new("Ocean")
bg.diffuse_color = (.018,.056,.092,1)
floor.data.materials.append(bg)
order = ["Cannon","MagmaCannon","Big_Magma_Cannon","Ballista","Pulemet_lvl_1","Pulemet_lvl_2",
         "Mortar","IceCannon","FireworkBattery","StormBeacon","Deffender","Nest_Base","Bofors","Rockets","Phalanx","Battleship"]
for index, name in enumerate(order):
    x,y = (index%4-1.5)*15.45,(1.5-index//4)*14.25
    base = Vector((x,(y-1.55)/rotation[1][1],0))
    for model in (["Nest_Base",name] if name!="Nest_Base" else [name]):
        for p in models[model]:
            if p["name"]=="Turntable" and name not in ("Pulemet_lvl_1","Pulemet_lvl_2","Nest_Base"): continue
            if p["name"].startswith(("Cover","Join_","bullet_","Tier_")): continue
            rows, faces = read_mesh(content/p["path"],p["triangles"],p["size"])
            xyz = (rows[:,:3]+p["center"])[:,[0,2,1]]
            mesh = bpy.data.meshes.new(p["name"])
            mesh.from_pydata(xyz.tolist(),[],faces[:,::-1].tolist())
            mesh.update()
            uv = mesh.uv_layers.new()
            for loop in mesh.loops:
                u,v = rows[loop.vertex_index,6:]
                uv.data[loop.index].uv = (u,1-v)
            mesh.polygons.foreach_set("use_smooth",np.ones(len(mesh.polygons),dtype=bool))
            mesh.normals_split_custom_set_from_vertices(rows[:,[3,5,4]].tolist())
            obj = bpy.data.objects.new(p["name"],mesh)
            scene.collection.objects.link(obj)
            obj.location, obj.rotation_euler.z = base, -.53
            if model!="Nest_Base" and not name.startswith("Pulemet"): obj.location.z -= .325
            mesh.materials.append(mat)
    bpy.ops.object.text_add(location=rotation @ Vector((x,y-6.2,45)))
    label = bpy.context.object
    label.rotation_euler = cam.rotation_euler
    label.data.body, label.data.align_x, label.data.size = name, "CENTER", .84
    label.visible_shadow = False
scene.render.image_settings.file_format = "JPEG"
scene.render.image_settings.quality = 94
scene.render.filepath = str(out/"guns.jpg")
bpy.ops.render.render(write_still=True)
