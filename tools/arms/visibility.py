"""Видимая площадь проекции с включённым тестом глубины, вид строго справа."""
import json
import bpy
import numpy as np


def measure(root, sc, cam, body, dummy, weapons, clips, transform, face):
    out = root/"out"
    old = json.loads((root/"tools/arms/side-before.json").read_text(encoding="utf-8"))
    sc.render.image_settings.file_format = "PNG"
    sc.render.resolution_x,sc.render.resolution_y = 960,480
    sc.render.filepath = str(out/"key.png")
    cam.location = (10,1.66,.47)
    cam.data.type,cam.data.ortho_scale = "ORTHO",8.5
    face(cam,(0,1.66,.47))
    sh = sc.display.shading
    sc.display.render_aa = "OFF"
    sc.world.color = (.01,.02,.025)
    def render():
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(sc.render.filepath,check_existing=False)
        pixels = np.empty(960*480*4,np.float32)
        im.pixels.foreach_get(pixels)
        bpy.data.images.remove(im)
        return pixels.reshape(480,960,4)
    for o in sc.objects:
        o.hide_render = o!=cam
        o.color = (0,0,0,1)
    def place(rig,frame,hide):
        for name,part in rig.items():
            part.matrix_world=transform(frame["parts"][name])
            for o in (part,*part.children):
                o.hide_render=hide
    sheet=np.ones((len(clips)*160,3*320,4),np.float32)
    result = {}
    for i,c in enumerate(clips):
        key = c["id"]
        pre = old[key]
        now = c["frames"][c["events"][0][0]-1]
        scores = []
        for j,(rig,frame) in enumerate([(dummy,pre),(dummy,now),(body,now)]):
            for obj,group,rest in weapons[key]:
                if group=="Old" or frame["hide"].get(group): continue
                obj.matrix_world=transform(frame["groups"].get(group,frame["gun"])) @ rest
                obj.color=(1,1,1,1)
                obj.hide_render=False
            sh.light,sh.color_type = "FLAT","OBJECT"
            base=render()[:,:,0]>.8
            assert base.any() and not (base[0].any() or base[-1].any() or base[:,0].any() or base[:,-1].any())
            place(rig,frame,False)
            visible=render()[:,:,0]>.8
            scores.append(round(float((visible & base).sum()/base.sum()*100),2))
            sh.light,sh.color_type = "STUDIO","TEXTURE"
            sc.display.render_aa="FXAA"
            y=(len(clips)-1-i)*160
            sheet[y:y+160,j*320:(j+1)*320]=render().reshape(160,3,320,3,4).mean(axis=(1,3))
            sc.display.render_aa="OFF"
            place(rig,frame,True)
        result[key]=dict(zip(("before","after","watch"),scores))
        print("SIDE",key,*scores,flush=True)
        for obj,_,_ in weapons[key]: obj.hide_render=True
    im=bpy.data.images.new("Боковая проекция",width=960,height=len(clips)*160)
    im.pixels.foreach_set(sheet.ravel())
    im.filepath_raw=str(out/"visibility.jpg")
    im.file_format="JPEG"
    im.save()
    (out/"visibility.json").write_text(json.dumps(result,indent=2)+"\n",encoding="utf-8")
    report = """# Сколько оружия видно сбоку

Последний кадр прицеливания перед первым выстрелом. Камера строго справа, ортографическая проекция 960 × 480. Для каждой позы Blender дважды отрисовывает белый силуэт GLB на чёрном фоне без сглаживания. В первом проходе персонаж скрыт. Во втором он перекрывает оружие по глубине. Процент равен доле пикселей исходного силуэта, оставшихся видимыми. Вспышки, подписи и дым отключены.

Два первых столбца сравнивают хват на одном блочном R6. Последний показывает результат на Watch в новой версии. Масштаб исходных моделей не изменялся. Во время перезарядки руки намеренно закрывают часть деталей. Эти проценты описывают боковой вид при прицеливании, а не все кадры или вид из-за плеча.

|Оружие|R6 до|R6 после|Watch после|
|---|---:|---:|---:|
"""
    for clip in clips:
        row = result[clip["id"]]
        cells = [f"{v:.2f}%".replace(".",",") for v in row.values()]
        report += "|"+clip["title"]+"|"+"|".join(cells)+"|\n"
        if clip["id"] in ("PPSh","AK","M4","Rem","SVD","PKM"):
            assert min(row["after"],row["watch"])>=70
    report += "\nНа листе те же строки и порядок столбцов.\n\n![Сравнение трёх видов](visibility.jpg)\n"
    (out/"visibility.md").write_text(report,encoding="utf-8",newline="\n")
