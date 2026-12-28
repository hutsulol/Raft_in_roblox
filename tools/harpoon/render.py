# Blender 4.5 -b --factory-startup -t 6 -P tools/harpoon/render.py -- Ostroga.glb [кадры]
import bpy, json, math, sys, random, os
from mathutils import Matrix, Vector
from math import sin, cos, pi
args = sys.argv[sys.argv.index('--')+1:]
data = json.load(open('bin/harpoon.json', encoding='utf8'))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
S = Matrix(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1)))
def M(f):
    return Matrix(((*f[3:6],f[0]),(*f[6:9],f[1]),(*f[9:12],f[2]),(0,0,0,1)))
def obj(name, mesh=None, parent=None):
    o=bpy.data.objects.new(name,mesh)
    sc.collection.objects.link(o)
    o.parent=parent
    return o
def rgb(c):
    return tuple((v/255)**2.2 for v in bytes.fromhex(c))+(1,)
mats={}
def mat(c):
    if c not in mats:
        m=bpy.data.materials.new(c)
        m.diffuse_color=rgb(c)
        mats[c]=m
    return mats[c]
def mesh(name,verts,faces,colors,parent):
    geo=bpy.data.meshes.new(name)
    geo.from_pydata(verts,[],faces)
    palette=list(dict.fromkeys(colors))
    for c in palette: geo.materials.append(mat(c))
    ids={c:i for i,c in enumerate(palette)}
    geo.polygons.foreach_set('material_index',[ids[c] for c in colors])
    geo.update()
    return obj(name,geo,parent)
boxes=[]
def box(p,size,c,parent=None,bev=0,angle=0):
    v=[(x*size[0]/2,y*size[1]/2,z*size[2]/2) for x in (-1,1) for y in (-1,1) for z in (-1,1)]
    f=[(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)]
    if parent is None:
        boxes.append(([tuple(Vector(t)+Vector(p)) for t in v],f,c))
        return
    o=mesh(c,v,f,[c]*6,parent)
    o.location=p
    o.rotation_euler.z=angle
    if bev:
        b=o.modifiers.new('Кромка','BEVEL')
        b.width=bev
        b.segments=2
    return o
def disc(parent,p,r,h,c,n=24,top=1):
    v=[(r*s*cos(i*2*pi/n),y,r*s*sin(i*2*pi/n)) for y,s in ((-h/2,1),(h/2,top)) for i in range(n)]
    f=[tuple(range(n)),tuple(reversed(range(n,n*2)))]
    for i in range(n):
        j=(i+1)%n
        f.append((i,i+n,j+n,j))
    o=mesh(c,v,f,[c]*len(f),parent)
    o.location=p
    return o
world=obj('Море')
world.matrix_world=S
rng=random.Random(44)
pick=rng.choice
# Палуба из поперечных досок, стыки, нагели и швартовные тумбы.
for z in range(-38,49):
    x=pick([-2,0,2])
    for a,b in [(-5,x),(x,5)]:
        wood=pick(['bd8052','c88c56','d19964','b87a4c','d89b60','c38756'])
        box(((a+b)/2,-.18,z),(b-a-.032,.36,.968),wood)
        for k in (a+.16,b-.16): box((k,.004,z),(.066,.012,.066),'725240')
        for _ in range(3):
            box((rng.uniform(a+.7,b-.7),.002,z+rng.uniform(-.42,.42)),(rng.uniform(.24,1.3),.005,.014),pick(['ac734c','dba672']))
    if z%6==0:
        for x in (-5,5):
            box((x,-.06,z),(.46,1.35,.46),'774633')
            box((x,.35,z),(.51,.21,.51),'dcc193')
            box((x,.63,z),(.45,.04,.45),'ae7344')
for x in (-4.65,4.65): box((x,-.54,5),(.6,.5,87),'754430')
# Низкополигональная вода и блики вдали.
v=[]; f=[]; cols=[]
for i in range(101):
    for j in range(101):
        v.append(((i-50)*3+rng.random(),-.95+rng.uniform(-.13,.13),(j-50)*3+rng.random()))
        if i and j:
            k=i*101+j
            f.extend([(k,k-1,k-102),(k-102,k-101,k)])
            cols.extend(rng.choices(['1486a0','238da5','2196ac','319db1','228da8'],k=2))
mesh('Волна',v,f,cols,world)
for i in range(650):
    box((rng.uniform(-65,65),-.80,rng.uniform(-72,72)),(rng.uniform(.2,2),.012,.09),'92e1df')
for x,z in [(-34,-46),(-43,12),(-52,47),(29,-66),(-13,-76),(-60,-20)]:
    disc(world,(x,0,z),8,2.1,'edd1a0',9,.83)
    for i in range(8):
        h=rng.uniform(1,6)
        disc(world,(x+rng.uniform(-4,4),h/2+1,z+rng.uniform(-4,4)),2.3,h,'537878',7,.64)
    for dx in [-3,2,4]:
        palm=obj('Пальма',None,world)
        palm.location=(x+dx,1,z+4)
        palm.rotation_euler.z=dx*.08
        disc(palm,(0,3,0),.32,6,'945935',8,.55)
        for i in range(7):
            a=2*pi*i/7
            leaf=box((cos(a)*1.25,6,sin(a)*1.25),(3,.22,.85),pick(['479452','61a653','87ba56']),palm)
            leaf.rotation_euler=(0,-a,-.25)
for i in range(38):
    a=rng.random()*2*pi
    h=rng.uniform(12,26)
    for j in range(4):
        box((85*cos(a)+rng.uniform(-5,5),h+rng.random()*2,85*sin(a)+rng.uniform(-5,5)),(rng.uniform(6,14),rng.uniform(1,4),6),'f4ffff')
v=[];f=[];cols=[]
for points,faces,c in boxes:
    f.extend([tuple(i+len(v) for i in face) for face in faces])
    v.extend(points)
    cols.extend([c]*6)
mesh('Плот',v,f,cols,world)
def actor(key):
    enemy=key=='pirate'
    parts={}
    skin=data[key]['Head']['color']
    ink='262334'
    shirt='9c3133' if enemy else '176579'
    gold='f2b74e'
    for name,p in data[key].items():
        o=parts[name]=obj(name)
        if name=='Head':
            disc(o,(0,0,0),.608,1.08,skin,32)
            for x in (-.226,.226):
                box((x,.01,-.569),(.075,.16,.038),ink,o,.018)
                box((x,.17,-.55),(.198,.046,.048),'553022',o,.012,.21 if x<0 else -.21)
            for i in range(-3,4):
                box((i*.052,-.235+.008*i*i,-.609+.002*i*i),(.061,.039,.028),ink,o,.01)
            if enemy:
                disc(o,(0,.38,0),.66,.25,shirt)
                disc(o,(0,.58,0),.98,.14,ink,8)
                disc(o,(0,.89,0),.77,.57,ink,8,.75)
                box((.21,.04,-.59),(.31,.31,.06),ink,o,.07)
                box((0,.83,-.756),(.34,.32,.045),'fff1cc',o,.08)
                for x in [-.076,.076]: box((x,.87,-.79),(.065,.07,.02),ink,o)
            else:
                disc(o,(0,.43,0),.668,.23,'513327')
                disc(o,(0,.53,0),1.25,.085,'dbaf62',32,.96)
                disc(o,(0,.79,0),.78,.5,'e4bc70',24,.81)
                disc(o,(0,.657,0),.781,.16,'a54933',24,.945)
        elif name=='Torso':
            box((0,0,0),p['size'],shirt,o,.059)
            for z in [-.519,.519]:
                box((0,.04,z),(.205,2.33,.047),'53362c',o,.018,-.63)
                box((.016,.03,z*1.05),(.26,.26,.05),gold,o,.02,-.63)
            box((0,-.736,0),(2.05,.29,1.06),'d14032' if enemy else '543730',o,.027)
            box((0,-.736,-.536),(.42,.27,.055),gold,o,.02)
            box((0,.862,0),(2.01,.213,1.03),'f6dfb4',o,.02)
        elif 'Arm' in name:
            box((0,0,0),p['size'],skin,o,.064)
            box((0,.59,0),(1.04,.86,1.04),shirt,o,.052)
            box((0,.205,0),(1.055,.15,1.055),'fff1cd',o,.03)
            box((0,-.66,0),(1.015,.15,1.015),'753e2c',o,.024)
        else:
            box((0,0,0),p['size'],'382d3a' if enemy else '203f53',o,.046)
            box((0,-.71,-.032),(1.017,.605,1.09),'57392b',o,.055)
            box((0,-.45,0),(1.03,.14,1.05),'72462f',o,.024)
    return parts
hero=actor('hero')
pirate=actor('pirate')
bpy.ops.import_scene.gltf(filepath=os.path.abspath(args[0]))
weapon=next(o for o in bpy.context.selected_objects if o.type=='MESH')
for m in weapon.data.materials:
    m.node_tree.nodes.active=next(n for n in m.node_tree.nodes if n.type=='TEX_IMAGE')
rope=bpy.data.curves.new('Линь','CURVE')
rope.dimensions='3D'
rope.bevel_depth=.042
rope.bevel_resolution=1
rope.materials.append(mat('f3ca87'))
points=rope.splines.new('POLY').points
points.add(24)
line=obj('Линь',rope,world)
cam=obj('Камера',bpy.data.cameras.new('Камера'))
sc.camera=cam
cam.data.sensor_fit='VERTICAL'
cam.data.clip_start=.025
cam.data.clip_end=220
# Титры в плоскости камеры.
font=bpy.data.fonts.load('C:/Windows/Fonts/arialbd.ttf')
def title(x,y,size,c):
    curve=bpy.data.curves.new('Титр','FONT')
    curve.font=font
    curve.size=size
    curve.materials.append(mat(c))
    ob=obj('Титр',curve,cam)
    ob.location=(x,y,-.99)
    return curve
box((-.458,-.286,-1),(.317,.092,.002),'102c42',cam)
box((-.613,-.286,-.997),(.006,.092,.002),'ffbb45',cam)
label=title(-.589,-.307,.038,'ffffff')
view=title(-.589,-.263,.016,'ffcd64')
def update(scene,*_):
    f=data['frames'][scene.frame_current-1]
    for name,o in hero.items(): o.matrix_world=S@M(f['parts'][name])
    for name,o in pirate.items(): o.matrix_world=S@M(f['pirate'])@M(data['pirate'][name]['cf'])
    w=M(f['weapon'])
    weapon.matrix_world=S@w@S.inverted()
    line.hide_render=not f['rope']
    if f['rope']:
        start=Vector(f['grip'])
        end=w@Vector(data['butt'])
        for i,p in enumerate(points):
            u=i/24
            sag=.2 if f['label']=='Возврат' else min((end-start).length*.12,4)
            p.co=(*(start.lerp(end,u)-Vector((0,sag*3*u*(1-u)**2,0))),1)
    cam.matrix_world=S@M(f['camera'])
    cam.data.angle=math.radians(f['fov'])
    label.body=f['label']
    view.body=('СБОКУ' if f['side'] else 'ИЗ-ЗА ПЛЕЧА')+('    /    ×0,4' if f['slow'] else '    /    R6')
bpy.app.handlers.frame_change_pre.append(update)
sc.render.engine='BLENDER_WORKBENCH'
sh=sc.display.shading
sh.light='STUDIO'
sh.studio_light='paint.sl'
sh.color_type='TEXTURE'
sh.show_specular_highlight=False
sh.show_shadows=True
sh.shadow_intensity=.36
sh.show_cavity=True
sh.cavity_type='WORLD'
sc.display.matcap_ssao_samples=4
sc.display.matcap_ssao_distance=.32
sc.display.render_aa='8'
sc.world=bpy.data.worlds.new('Небо')
sc.world.color=rgb('96d5f3')[:3]
sc.view_settings.view_transform='Standard'
sc.render.resolution_x=1280
sc.render.resolution_y=720
sc.render.fps=30
sc.frame_start=1
sc.frame_end=len(data['frames'])
os.makedirs('out',exist_ok=True)
if len(args)>1:
    sc.render.image_settings.file_format='JPEG'
    sc.render.image_settings.quality=96
    for i in args[1:]:
        sc.frame_set(int(i)+1)
        sc.render.filepath=os.path.abspath('bin/show'+i+'.jpg')
        bpy.ops.render.render(write_still=True)
else:
    sc.render.image_settings.file_format='FFMPEG'
    sc.render.ffmpeg.format='MPEG4'
    sc.render.ffmpeg.codec='H264'
    sc.render.ffmpeg.constant_rate_factor='HIGH'
    sc.render.ffmpeg.ffmpeg_preset='GOOD'
    sc.render.filepath=os.path.abspath('out/harpoon.mp4')
    bpy.ops.render.render(animation=True)
