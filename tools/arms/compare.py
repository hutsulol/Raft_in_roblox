"""Сопоставление на одном риге, без подмены клипа Watch перезарядкой."""
import struct
import xml.etree.ElementTree as ET
import bpy
import numpy as np
from mathutils import Matrix


def rifle(root, basis):
    path = next((root / "ref_arms/watch").rglob("DuskTide.mesh"))
    return read_mesh(path, path.with_suffix(".png"), basis)


def read_mesh(path, texture, basis):
    data = path.read_bytes()
    assert data.startswith(b"version 2.00\n")
    h, stride, index, vertices, faces = struct.unpack_from("<HBBII", data, 13)
    v = np.ndarray((vertices, 8), "<f4", buffer=data, offset=13+h, strides=(stride, 4))
    tri = np.ndarray((faces, 3), "<u4", buffer=data, offset=13+h+vertices*stride, strides=(index, 4))
    mesh = bpy.data.meshes.new(path.stem)
    mesh.from_pydata(v[:, :3].tolist(), [], tri.tolist())
    mesh.transform(basis)
    uv = mesh.uv_layers.new()
    for loop in mesh.loops:
        u, y = v[loop.vertex_index, 6:8]
        uv.data[loop.index].uv = (u, 1-y)
    mat = bpy.data.materials.new("Watch")
    mat.use_nodes = True
    image = mat.node_tree.nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.load(str(texture), check_existing=True)
    mat.node_tree.nodes.active = image
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(path.stem, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def character(root, basis, transform):
    source = ET.parse(root / "ref_arms/baypistol/review/EnemyMotion/EnemyMotion_Studio.rbxlx")
    def name(o):
        return o.findtext("Properties/string[@name='Name']")
    def world(o):
        return transform([float(v.text) for v in o.find("Properties/CoordinateFrame[@name='CFrame']")])
    model = next(o for o in source.iter("Item") if o.get("class")=="Model" and name(o)=="Watch")
    bones = {}
    runtime = root / "ref_arms/watch/runtime"
    for part in model.iter("Item"):
        if part.get("class")!="MeshPart" or name(part) in ("DuskTide","MouthOpen"):
            continue
        key = name(part)
        bone = key[4:].replace("Arm"," Arm").replace("Leg"," Leg") if key.startswith("RPC_") else "Head"
        base = next(o for o in model.findall("Item") if name(o)==bone)
        if bone not in bones:
            bones[bone] = bpy.data.objects.new(bone,None)
            bpy.context.collection.objects.link(bones[bone])
        def asset(field):
            uri = part.findtext(f"Properties/Content[@name='{field}']/uri")
            return runtime / uri.removeprefix("rbxasset://")
        obj = read_mesh(asset("MeshContent"),asset("TextureContent"),basis)
        obj.parent = bones[bone]
        obj.matrix_local = world(base).inverted() @ world(part)
    return bones


def compare(root, sc, cam, face, label, phase, body, weapons, show, transform, basis, timeline):
    doc = ET.parse(root / "ref_arms/baypistol/review/EnemyMotion/EnemyMotion_Studio.rbxlx")
    def name(o):
        return o.findtext("Properties/string[@name='Name']")
    def watch(kind):
        return next(o for o in doc.iter("Item") if o.get("class")==kind and name(o)=="Watch")
    def cf(o, key):
        return transform([float(v.text) for v in o.find(f"Properties/CoordinateFrame[@name='{key}']")])
    joints = {name(o): o for o in watch("Model").iter("Item") if o.get("class")=="Motor6D"}
    keys = watch("KeyframeSequence").findall("Item")
    gun = rifle(root, basis)
    start = next(i for i, (clip, _) in enumerate(timeline) if clip["id"]=="AK")
    frames = timeline[start][0]
    sheet = np.empty((1080, 1920, 4), dtype=np.float32)
    sc.render.resolution_percentage = 50
    for row, (idx, t, text) in enumerate([(2, 14, "ВЫСТРЕЛ"), (4, 15, "ОТДАЧА"), (5, 16, "ВОЗВРАТ")]):
        for col in range(3):
            n = t+1 if col<2 else frames["keys"][[1, 2, 5][row]]
            sc.frame_set(start+n)
            show(sc)
            for obj in bpy.context.scene.objects:
                if obj.type=="MESH" and obj.data.name.startswith("Icosphere"):
                    obj.hide_render = True
            gun.hide_render = col!=0
            if col==0:
                for obj, _, _ in weapons["AK"]:
                    obj.hide_render = True
                poses = {name(o): cf(o,"CFrame") for o in keys[idx].iter("Item") if o.get("class")=="Pose"}
                for part,joint in [("Torso","RootJoint"),("Head","Neck"),("Left Arm","Left Shoulder"),
                                   ("Right Arm","Right Shoulder"),("Left Leg","Left Hip"),("Right Leg","Right Hip")]:
                    parent = Matrix.Identity(4) if part=="Torso" else body["Torso"].matrix_world
                    j = joints[joint]
                    # В сцене стенда C0 уже содержит стойку. Ключи записаны для нейтрального R6.
                    offset = {"Torso":(0,0,0), "Head":(0,1.5,0), "Left Arm":(-1.5,0,0),
                              "Right Arm":(1.5,0,0), "Left Leg":(-.5,-2,0), "Right Leg":(.5,-2,0)}
                    c1 = cf(j,"C1")
                    c0 = transform([*offset[part],1,0,0,0,1,0,0,0,1]) @ c1
                    body[part].matrix_world = parent @ c0 @ poses[part] @ c1.inverted()
                j = joints["StageGrip"]
                gun.matrix_world = body["Right Arm"].matrix_world @ cf(j,"C0") @ cf(j,"C1").inverted()
            label.data.body = ["DUSKTIDE  /  WATCH", "АК  /  ОГОНЬ", "АК  /  ПЕРЕЗАРЯДКА"][col]
            phase.data.body = text if col<2 else ["СНЯТИЕ", "ПОЯС", "ЗАТВОР"][row]
            cam.location = (9, 3.6, 2.1)
            face(cam, (.1, 1.65, .21))
            sc.render.filepath = str(root / "out/key.jpg")
            bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(sc.render.filepath, check_existing=False)
            y = (2-row)*360
            sheet[y:y+360, col*640:col*640+640] = np.asarray(im.pixels[:]).reshape((360,640,4))
            bpy.data.images.remove(im)
    im = bpy.data.images.new("Сравнение", width=1920, height=1080)
    im.pixels.foreach_set(sheet.ravel())
    im.filepath_raw = str(root / "out/comparison.jpg")
    im.file_format = "JPEG"
    im.save()
