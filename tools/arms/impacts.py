"""Врезки попаданий для длинной версии. Скорости и ускорения из ArmFX."""
from pathlib import Path
from math import sin, cos, pi
import bpy
import numpy as np
from mathutils import Vector

out = Path(__file__).resolve().parents[2]/"out"/"hits"
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.world = bpy.data.worlds.new("Мир")
sc.world.color = (.047,.135,.17)
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.render_aa = "FXAA"
sh = sc.display.shading
sh.color_type, sh.light, sh.studio_light = "MATERIAL", "STUDIO", "paint.sl"
sh.show_specular_highlight = False
sc.view_settings.view_transform = "Standard"
sc.render.resolution_x,sc.render.resolution_y,sc.render.resolution_percentage = 352,198,100
sc.render.image_settings.file_format="JPEG"
sc.render.image_settings.quality=95
bpy.ops.object.camera_add(location=(4,-9,4))
cam=sc.camera=bpy.context.object
cam.data.type,cam.data.ortho_scale="ORTHO",6.4
cam.rotation_euler = (Vector((0,0,.24))-cam.location).to_track_quat("-Z","Y").to_euler()
def mat(col):
    m=bpy.data.materials.new(str(col))
    m.diffuse_color=(*col,1)
    return m
def box(pos,size,m,parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1)
    o=bpy.context.object
    o.parent,o.location,o.dimensions=parent,pos,size
    o.data.materials.append(m)
    return o
navy,gold,white=mat((.018,.06,.086)),mat((1,.52,.094)),mat((.94,.97,.92))
for y in (-1.78,1.78): box((0,y,-.92),(6.4,.046,.02),gold,cam)
for x in (-3.18,3.18): box((x,0,-.92),(.046,3.56,.02),gold,cam)
box((0,-1.52,-1.05),(6.4,.54,.04),navy,cam)
bpy.ops.object.text_add()
label=bpy.context.object
label.parent,label.location=cam,(-2.95,-1.63,-1)
label.data.size=.34
label.data.materials.append(white)
panel=mat((.15,.22,.26))
target=box((0,.24,0),(17,.4,14),panel)
floor=box((0,0,-.21),(50,50,.4),panel)
accent=mat((.04,.1,.15))
seams=[box((0,.03,i*.8-.4),(17,.03,.025),accent) for i in range(-4,5)]
waves=[box((i*.72-3.3,sin(i*3)*2.1,.005),(.43+.28*cos(i),.085,.024),white) for i in range(10)]
colors=[mat((1,1,1)) for i in range(3)]
particles=[]
for i in range(32):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2,radius=1)
    o=bpy.context.object
    o.data.materials.append(colors[i%3])
    particles.append(o)
styles={
 "wood":("ДЕРЕВО",(.32,.147,.052),(.97,.57,.21),13,-37,.09),
 "metal":("МЕТАЛЛ",(.09,.13,.175),(1,.75,.19),23,-25,.073),
 "sand":("ПЕСОК",(.48,.27,.12),(.96,.75,.41),6,-14,.21),
 "cloth":("ТКАНЬ",(.22,.035,.015),(.71,.64,.52),4,-3,.19),
 "water":("ВОДА",(.018,.21,.34),(.78,.93,1),18,-48,.15),
 "pellet":("ДРОБЬ   /   8 ЛУЧЕЙ",(.32,.147,.052),(.97,.57,.21),13,-37,.09),
 "column":("РПГ   /   ВОДА",(.018,.21,.34),(.78,.93,1),30,-44,.49)}
for key,(title,bg,col,speed,gravity,size) in styles.items():
    label.data.body=title
    panel.diffuse_color=(*bg,1)
    water=key in ("water","column")
    flat=water or key=="sand"
    target.hide_render,floor.hide_render=flat,not flat
    for o in waves: o.hide_render=not water
    for o in seams: o.hide_render=key not in ("wood","pellet","metal")
    for i,m in enumerate(colors):
        m.diffuse_color=(*(np.array(col)*(.78+.18*i)),1)
    n=32 if key=="pellet" else 24 if key=="column" else 14
    for frame in range(23 if key=="column" else 15):
        t=frame/24
        for i,o in enumerate(particles):
            flame=key=="column" and i<12
            life=.18+.24*((i*17)%19)/18 if key!="column" or flame else .58+.35*(i%7)/6
            o.hide_render=i>=n or t>life
            if o.hide_render: continue
            o.data.materials[0]=gold if flame else colors[i%3]
            a=i*2.4
            theta=(.15+.76*((i*37)%17)/16) * (.28 if key=="column" and not flame else 1)
            v=(13 if flame else speed)*(.4+.6*((i*23)%13)/12)
            unit=Vector((cos(a)*sin(theta),sin(a)*sin(theta),cos(theta))) if flat else Vector((cos(a)*sin(theta),-cos(theta),sin(a)*sin(theta)))
            origin=Vector((0,0,0))
            if key=="pellet":
                j=i//4
                origin=Vector((.95*cos(j*2.4),0,.53*sin(j*2.4)))
            scale={"column":.23,"water":.62,"wood":.76,"metal":.69,"pellet":.73}.get(key,1)
            origin.z += .65 if not flat else 0
            g=-5 if flame else gravity
            o.location=origin+(unit*(v*t)+Vector((0,0,.5*g*t*t)))*scale
            o.rotation_euler=(unit*v+Vector((0,0,g*t))).to_track_quat("Z","Y").to_euler()
            r=size*(1-.65*t/life)*max(scale,.75 if not water else .38)
            if key in ("cloth","sand") or flame:
                r=(.82 if flame else size)*(1+1.5*t/life)*scale
                o.scale=(r,)*3
            else:
                o.scale=(r*.52,r*.52,r*(5 if key=="metal" else 2.15))
        sc.render.filepath=str(out/f"{key}{frame:02}.jpg")
        bpy.ops.render.render(write_still=True)
