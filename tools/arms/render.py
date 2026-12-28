"""blender -b --factory-startup --python tools/arms/render.py [-- sheet]"""
import json
import os
import subprocess
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).parent))
from compare import character
from puffs import overlay
SRC = Path(os.environ.get("ARSENAL", ROOT / "ref_arms/exports"))
OUT = ROOT / "out"
IDS = "PM Orel Piton Uzi PPSh AK M4 Rem SVD PKM RPG".split()
r15 = "r15" in sys.argv
suffix = "_r15" if r15 else ""
if r15:
    IDS.append("Ostroga")
GROUPS = "Magazine Slide Bolt Hammer Cylinder Pump Shell Cover Rocket Belt".split()
MARKS = "Muzzle Eject Palm Grip2".split()
# Roblox -> Blender. Вперёд -Z переходит в +Y.
B = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
R = B.inverted()


def transform(a):
    mat = Matrix((a[3:6], a[6:9], a[9:12])).to_4x4()
    mat.translation = a[:3]
    return B @ mat @ R


def xyz(v):
    if isinstance(v, dict):
        v = v.get("pivot", v.get("position", v.get("pos", v)))
    if isinstance(v, dict):
        v = [v[k] for k in "xyz"]
    if len(v) != 3:
        raise ValueError(v)
    return list(map(float, v))


def named(entries):
    return entries if isinstance(entries, dict) else {e["name"]: e for e in entries}


def load_weapon(key):
    info = json.loads((SRC / (key + ".json")).read_text(encoding="utf-8-sig"))
    old = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(SRC / (key + ".glb")))
    bpy.context.view_layer.update()
    objs = set(bpy.data.objects) - old
    points, meshes, boxes, centers = {}, [], [], {"Magazine": [], "Cylinder": []}
    names = {o: o.name.split(".")[0] for o in objs}
    scale = 1 if key=="Ostroga" else .74 if key in ("PM","Orel","Piton","Uzi") else .68
    for k, v in named(info.get("marks", info.get("markers", {}))).items():
        if k in MARKS:
            points[k] = list(R @ Vector(xyz(v)) * scale)
    for k, v in named(info.get("parts", {})).items():
        if k in GROUPS and isinstance(v, dict) and "pivot" in v:
            x,y,z = xyz(v["pivot"])
            # В real.py часть осей задана вдоль ствола первой компонентой.
            if k not in ("Cylinder", "Rocket"):
                x,y = y,x
            points[k] = [x*scale,z*scale,-y*scale]
    for o in objs:
        o.hide_render = True
        if o.type != "MESH" or names[o] in MARKS:
            continue
        node = o
        while node and names.get(node) not in GROUPS:
            node = node.parent
        group = names[node] if node else "Body"
        rest = Matrix.Scale(scale,4) @ o.matrix_world
        for mat in o.data.materials:
            for n in mat.node_tree.nodes:
                if n.type == 'TEX_IMAGE':
                    mat.node_tree.nodes.active = n
                    break
        bounds = [R @ rest @ Vector(corner) for corner in o.bound_box]
        if group == "Body":
            lo, hi = np.min(bounds, axis=0), np.max(bounds, axis=0)
            boxes.append(dict(cf=list((lo + hi) / 2) + [1,0,0,0,1,0,0,0,1], half=list((hi - lo) / 2)))
        if group in centers:
            centers[group].extend(bounds)
        meshes.append((o, group, rest))
    for o, group, rest in list(meshes):
        o.parent = None
        o.matrix_world = rest
        if group == "Magazine":
            copy = o.copy()
            bpy.context.collection.objects.link(copy)
            meshes.append((copy, "Old", rest))
    for group, pts in centers.items():
        if pts:
            points["magGrip" if group == "Magazine" else "cylinderCenter"] = list(
                (np.min(pts, axis=0) + np.max(pts, axis=0)) / 2)
    required = {"Piton": ["Cylinder"], "RPG": ["Rocket"], "Rem": ["Pump", "Shell"],
                "PKM": ["Cover", "Bolt", "Magazine"]}.get(key, ["Magazine", "Slide" if key in ("PM", "Orel") else "Bolt"])
    if key=="Ostroga":
        required = []
        points["Muzzle"] = list(R @ Vector(info["marks"]["Tip"]))
    missing = (set(required + ["Palm", "Muzzle"]) - points.keys()) | (set(required) - {m[1] for m in meshes})
    if missing:
        raise ValueError(f"{key} — проверьте имена групп, метки и JSON: {missing}")
    return meshes, dict(points=points, boxes=boxes)


for key in IDS:
    for ext in (".glb", ".json"):
        if not (SRC / (key + ext)).is_file():
            raise FileNotFoundError(SRC / (key + ext))
OUT.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
weapons, models = {}, {}
for key in IDS:
    weapons[key], models[key] = load_weapon(key)
(OUT / ("arms"+suffix+"-input.json")).write_text(json.dumps(models), encoding="utf-8")
demo = "reload" not in sys.argv
subprocess.run([str(ROOT / "bin/lune.exe"), "run", "tools/arms/Bake.luau", "demo" if demo else "reload",suffix.lstrip("_")], cwd=ROOT, check=True)
baked = json.loads((OUT / ("arms"+suffix+"-poses.json")).read_text(encoding="utf-8"))
clips = baked["clips"]


def material(name, rgb, metal=0, glow=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb,1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*rgb, 1)
    shader.inputs["Metallic"].default_value = metal
    if glow:
        shader.inputs["Emission Color"].default_value = (*rgb, 1)
        shader.inputs["Emission Strength"].default_value = glow
    return mat


def block(size, mat, pos=(0, 0, 0), parent=None, bevel=.04):
    bpy.ops.mesh.primitive_cube_add(size=1)
    obj = bpy.context.object
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.parent, obj.location = parent, pos
    obj.data.materials.append(mat)
    mod = obj.modifiers.new("Кромка", "BEVEL")
    mod.width, mod.segments = bevel, 3
    return obj


def face(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


sc.world = bpy.data.worlds.new("Сумерки")
sc.world.color = (.026, .054, .085)
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.render_aa = "FXAA"
sh = sc.display.shading
sh.color_type, sh.light = "TEXTURE", "STUDIO"
sh.studio_light = "paint.sl"
sh.show_cavity = False
sh.show_specular_highlight = False
sc.view_settings.view_transform = "Standard"
sc.cycles.samples = 8
sc.cycles.max_bounces = 3
sc.cycles.use_denoising = True
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = 1280, 720, 100
sc.render.fps = baked["fps"]
sc.render.use_persistent_data = True
for pos, rgb, power, size in [((-4, 5, 6), (1, .84, .64), 950, 4), ((3, -4, 4), (.35, .76, 1), 1400, 3),
                               ((4, 3, 2), (.62, .78, 1), 300, 5)]:
    bpy.ops.object.light_add(type="AREA", location=pos)
    light = bpy.context.object
    light.data.energy, light.data.color, light.data.size = power, rgb, size
    face(light, (0, 1, 0))
bpy.ops.object.camera_add(location=(-7.4, 6.2, 2.45))
cam = sc.camera = bpy.context.object
cam.data.type, cam.data.ortho_scale = "ORTHO", 9.7
face(cam, (0, 1, -.25))
navy = material("Сукно", (.025, .078, .11))
skin = material("Кожа", (.62, .325, .145))
dark = material("Сапоги", (.027, .022, .02))
red = material("Пояс", (.54, .058, .026))
gold = material("Латунь", (.81, .43, .09), .65)
wood = material("Доска", (.103, .052, .034))
chalk = material("Подпись", (.94, .89, .71), glow=1.6)
sea = material("Море",(.035,.21,.31))
block((250,250,.1),sea,(0,0,-3.85))
for i in range(-5, 6):
    block((11, .984, .24), wood, (0, i, -3.12))
body = {"Head": block((1.68, 1, 1), skin, bevel=.18), "Torso": block((2, 1, 2), navy)}
block((2.02, 1.03, .25), red, (0, 0, -.77), body["Torso"])
block((.36, .08, .27), gold, (0, .52, -.77), body["Torso"])
block((1.76, 1.06, .37), navy, (0, 0, .4), body["Head"], .14)
for side, sign in [("Left", -1), ("Right", 1)]:
    arm = body[side + " Arm"] = block((1, 1, 2), skin)
    block((1.03, 1.03, 1.15), navy, (0, 0, .45), arm)
    block((1.035, 1.035, .13), red, (0, 0, -.14), arm)
    leg = body[side + " Leg"] = block((1, 1, 2), navy)
    block((1.02, 1.08, .58), dark, (0, .04, -.71), leg)
    block((.08, .04, .15), dark, (.29*sign, .5, .015), body["Head"])
dummy = body
for part in dummy.values():
    for obj in [part,*part.children]:
        obj.hide_render = True
body = character(ROOT,B,transform)
if r15:
    for name,obj in body.items():
        if name!="Head":
            for piece in obj.children_recursive:
                piece.hide_render=True
    body={"Head":body["Head"]}
    body["UpperTorso"]=block((1.84,.9,1.58),navy,bevel=.23)
    body["LowerTorso"]=block((1.61,.8,.54),red,bevel=.13)
    block((1.66,.84,.19),dark,(0,0,.03),body["LowerTorso"])
    block((.34,.08,.23),gold,(0,.44,.03),body["LowerTorso"])
    for z in [.38,.02,-.34]:
        block((.085,.06,.085),gold,(0,.46,z),body["UpperTorso"])
    for side,sign in [("Right",1),("Left",-1)]:
        arm=body[side+"UpperArm"]=block((.67,.67,.95),navy,bevel=.22)
        block((.54,.59,.09),gold,(0,0,.413),arm)
        fore=body[side+"LowerArm"]=block((.57,.57,.87),navy,bevel=.17)
        block((.59,.59,.14),red,(0,0,-.24),fore,.06)
        block((.58,.58,.046),gold,(0,0,-.32),fore,.02)
        hand=body[side+"Hand"]=block((.37,.37,.45),skin,bevel=.12)
        block((.145,.21,.23),skin,(-sign*.155,.11,.015),hand,.064)
        body[side+"UpperLeg"]=block((.87,.85,1.04),navy,bevel=.15)
        body[side+"LowerLeg"]=block((.78,.74,1),dark,bevel=.14)
        body[side+"Foot"]=block((.8,1,.34),dark,bevel=.1)
brass = []
for _ in range(12):
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=.033, depth=.18, rotation=(0, np.pi/2, 0))
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    obj = bpy.context.object
    obj.data.materials.append(gold)
    brass.append(obj)
bpy.ops.object.light_add(type="POINT")
flash = bpy.context.object
flash.data.color, flash.data.energy = (1, .43, .09), 105
bpy.ops.object.text_add()
label = bpy.context.object
label.parent, label.location = cam, (-4.48, -2.37, -1.7)
label.data.size = .245
label.data.materials.append(chalk)
block((9.75,.54,.04),navy,(0,-2.30,-1.84),cam,0)
block((.08,.22,.04),gold,(-4.61,-2.29,-1.78),cam,0)
phase = label.copy()
phase.data = label.data.copy()
bpy.context.collection.objects.link(phase)
phase.location.x = 4.52
phase.data.align_x = "RIGHT"
phase.data.size = .19
phase.data.materials[0] = material("Мята",(.38,.85,.77))
cam.data.ortho_scale = 8.45
for child in cam.children:
    child.location.x *= 8.45/9.7
    child.location.y *= 8.45/9.7
    child.scale *= 8.45/9.7

def ball(mat):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2,radius=1)
    obj = bpy.context.object
    obj.data.materials.append(mat)
    return obj

sun = material("Искры",(1,.61,.09))
fire = material("Свет",(1,.96,.58))
cloud = material("Дым",(.53,.65,.68))
foam = material("Пена",(.67,.92,1))
jets = [ball(fire if i%2 else sun) for i in range(9)]
smoke = []
rope = ball(gold) if r15 else None
spray = [ball(foam) for _ in range(24)]
lines = [ball(sun) for _ in range(8)]
def streak(o,a,b,r):
    o.location = (a+b)*.5
    o.rotation_euler = (b-a).to_track_quat("Z","Y").to_euler()
    o.scale = (r,r,(a-b).length*.5)
    o.hide_render = False

def effects(f,key,clip):
    from math import cos,sin,pi
    for obj in jets+smoke+spray+lines:
        obj.hide_render = True
    age = f["age"]
    if age > 1.28:
        return
    rocket = key=="RPG"
    fx = clip["fx"]
    g = transform(f["gun"])
    m = g @ B @ Vector(models[key]["points"]["Muzzle"])
    axis = g.to_3x3() @ Vector((0,1,0))
    radius = fx["scale"]
    if f["flash"]:
        for i,o in enumerate(jets):
            a = i*pi/4 + f["shot"]*.68
            tip = Vector((cos(a), .5, sin(a))) * (.25 if i%2 else .46)
            streak(o,m,m+(tip if i<8 else axis*.84)*radius,.041*radius if i<8 else .112*radius)
    if age < .087 and not rocket:
        for i in range(fx["pellets"]):
            delta = Vector((.1*sin(i*2),0,.085*cos(i*2))) if i else Vector()
            streak(lines[i],m,m+5*(axis+delta),.012 if i else .021)
    if rocket:
        end = m+axis*2.7
        if age<.37:
            streak(lines[0],m,end.lerp(m,1-age/.37),.038)
        if .37<=age<1.17:
            dt = age-.37
            for i,o in enumerate(spray):
                a = i*2.4
                o.hide_render = False
                o.location = end+Vector((cos(a)*dt*1.6,sin(a)*dt*1.3,dt*(3+i%6)-10*dt*dt))
                o.scale = (.083,.083,.32 if i%2 else .15)
            for i,o in enumerate(jets):
                if dt<.22:
                    o.hide_render = False
                    o.location = end+Vector((sin(i)*dt*2,cos(i)*dt*2,dt*1.6))
                    o.scale = (.12+.36*sin(dt*14),)*3
timeline = [(clip, frame) for clip in clips for frame in clip["frames"]]
active = None


def show(scene, *_):
    global active
    clip, f = timeline[scene.frame_current-1]
    key = clip["id"]
    if key != active:
        for obj, _, _ in weapons.get(active, []):
            obj.hide_render = True
        active = key
    side = -1 if key=="Piton" or key=="Rem" and f["elapsed"]>=-.23 else 1
    zoom = np.clip((f["elapsed"]+.28)*1.6,0,1)
    zoom = zoom**2*(3-2*zoom)
    third = f.get("third",False)
    cam.data.type = "PERSP" if third else "ORTHO"
    if third:
        cam.location = (5.38,-3.85,3.54)
        cam.data.lens = 31
        face(cam,(.48,1.22,.27))
    else:
        cam.location = (side*9, .35+zoom*(5.6 if key=="Piton" else 3.4), .45+zoom*(2.2 if key in ("AK","SVD","PKM","Piton") else .73))
        if key=="RPG": cam.location = (9,.35,1.42)
        face(cam, (.15, 1.73 if key!="RPG" else 1.22, .25))
    if r15:
        if not third:
            cam.location.y+=.32 if key!="Ostroga" else 0
            if key=="Rem" and side==-1:
                cam.location.y+=4*zoom
            cam.location.z+=.52
            face(cam,(.12,.89 if key!="Ostroga" else 1.31,.4))
        else:
            cam.location=(5.02,-3.15,3.54)
            cam.data.lens=36
            face(cam,(.5,1.29,.35))
            if key=="Ostroga":
                cam.location=(6.1,-4.8,3.3)
                cam.data.lens=29
                face(cam,(.42,3.5,.4))
        rope.hide_render=True
        if "rope" in f:
            streak(rope,transform(f["rope"]).translation,transform(f["gun"]).translation,.015)
    for child in cam.children:
        pos,s = titles[child]
        factor = -pos.z*cam.data.sensor_width/cam.data.lens/cam.data.ortho_scale if third else 1.
        child.location = (pos.x*factor,pos.y*factor,pos.z)
        child.scale = s*factor
    label.data.body = f"{IDS.index(key)+1:02}   /   {clip['title']}"
    phase.data.body = "ОТ ТРЕТЬЕГО ЛИЦА" if third else "ПЕРЕЗАРЯДКА" if f.get("reload") is not None else "ОГОНЬ" if f["age"]<.65 else "ГОТОВ"
    if key=="Ostroga":
        phase.data.body="БРОСОК" if f["elapsed"]<.6 else "ВОЗВРАТ" if f["elapsed"]<2.17 else "ЛОВЛЯ"
    effects(f,key,clip)
    if "puffs" in sys.argv:
        overlay(cam,clip,f,transform,B @ Vector(models[key]["points"]["Muzzle"]),
                OUT/("puffs"+suffix)/f"F{scene.frame_current:04d}.png")
    for name, a in f["parts"].items():
        body[name].matrix_world = transform(a) @ Matrix.Scale(.78,4) if r15 and name=="Head" else transform(a)
    for obj, group, rest in weapons[key]:
        cf = f.get("old") if group == "Old" else f["groups"].get(group, f["gun"])
        obj.hide_render = not cf or bool(f["hide"].get(group))
        if cf:
            obj.matrix_world = transform(cf) @ rest
    for i, obj in enumerate(brass):
        obj.hide_render = i >= len(f["brass"])
        if not obj.hide_render:
            obj.matrix_world = transform(f["brass"][i])
    flash.hide_render = not f["flash"]
    flash.location = transform(f["gun"]) @ B @ Vector(models[key]["points"]["Muzzle"])


titles = {child:(child.location.copy(),child.scale.copy()) for child in cam.children}
if "puffs" in sys.argv:
    (OUT/("puffs"+suffix)).mkdir(exist_ok=True)
    for clip in clips:
        for i,frame in enumerate(clip["frames"]):
            frame["index"] = i
    for i in range(1,len(timeline)+1):
        sc.frame_set(i)
        show(sc)
    sys.exit(0)
sc.frame_start, sc.frame_end = 1, len(timeline)
bpy.app.handlers.frame_change_pre.append(show)
sc.render.use_lock_interface = True
sc.render.image_settings.file_format = "JPEG"
sc.render.image_settings.quality = 94
if "visibility" in sys.argv:
    bpy.app.handlers.frame_change_pre.remove(show)
    from visibility import measure
    measure(ROOT,sc,cam,body,dummy,weapons,clips,transform,face)
    sys.exit(0)
if "compare" in sys.argv:
    sys.path.insert(0, str(Path(__file__).parent))
    from compare import compare
    bpy.app.handlers.frame_change_pre.remove(show)
    compare(ROOT, sc, cam, face, label, phase, body, weapons, show, transform, B, timeline)
    sys.exit(0)
sheet = np.zeros((180*len(IDS), 320*6, 4), dtype=np.float32)
offset = 0
for row, clip in enumerate(clips):
    keys = [clip["events"][0][0],clip["events"][0][0]+2, 45 if clip["id"]!="RPG" else 121,
            *clip["keys"][2::1][:3]] if "proof" in sys.argv else clip["keys"]
    if clip["id"]=="Ostroga": keys=clip["keys"]
    for col, key in enumerate(keys):
        sc.frame_set(offset + key)
        sc.render.filepath = str(OUT / "key.jpg")
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(sc.render.filepath, check_existing=False)
        im.scale(320, 180)
        y = (len(IDS)-row-1)*180
        sheet[y:y+180, col*320:col*320+320] = np.asarray(im.pixels[:]).reshape((180,320,4))
        bpy.data.images.remove(im)
    offset += len(clip["frames"])
image = bpy.data.images.new("Фазы", width=1920, height=len(IDS)*180)
image.pixels.foreach_set(sheet.ravel())
image.filepath_raw = str(OUT / (("proof" if "proof" in sys.argv else "sheet")+suffix+".jpg"))
image.file_format = "JPEG"
image.save()
if "sheet" not in sys.argv and "proof" not in sys.argv:
    sc.render.filepath = str(OUT / (("frames" if demo else "short")+suffix) / "F")
    sc.render.image_settings.quality = 92
    bpy.ops.render.render(animation=True)
