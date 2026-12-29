"""Blender 4.5, EEVEE. Анимация из record.luau, здесь только съёмка."""
import bpy, sys, json, os, math, struct
from pathlib import Path
import numpy as np
from mathutils import Vector,Matrix
from xml.etree import ElementTree as ET
R=Path('E:/Roblox-output')
F=R/'Astra-night-20261227/wt/72-island-plans/out/Fangs'
O=Path('assets_out/island').resolve()
T=Path('assets_out/tmp').resolve()
mode,*rest=sys.argv[sys.argv.index('--')+1:]
# Та же сборка растений, воды и атласа, что в обзоре генератора.
review=(F.parent.parent/'tools/lightkeep/review.py').read_text('utf8').split('for shape in')[0]
sys.argv=['film','--',str(F)]
review=review.replace("out/'landscape.rbxmx'","O/'FangsAlive.rbxmx'").replace(".//Item[@class=\"MeshPart\"]","./Item/Item[Properties/string='Vegetation']/Item[@class=\"MeshPart\"]")
review=review.replace("ET.parse(O/'FangsAlive.rbxmx').findall('./Item/Item[Properties/string='Vegetation']/Item[@class=\"MeshPart\"]')","flora")
flora=next(g for g in ET.parse(O/'FangsAlive.rbxmx').getroot()[0].findall('Item') if g.findtext('Properties/string')=='Vegetation').findall('Item[@class="MeshPart"]')
exec(review)
sc.render.engine='BLENDER_EEVEE_NEXT'
sc.eevee.taa_render_samples=3 if mode in ('film','pickup') else 8 if mode=='still' else 1
sc.render.resolution_x,sc.render.resolution_y=(1920,1080) if mode=='still' else (1280,720)
sc.render.resolution_percentage=100 if mode in ('film','pickup','still') else 45
sc.render.image_settings.file_format='JPEG'
sc.render.image_settings.quality=96
sc.render.fps=30
sc.view_settings.view_transform='Khronos PBR Neutral'
sc.view_settings.look='None'
sc.view_settings.exposure=-.08
sun.energy=3.1
sun.angle=.12
sky.inputs[0].default_value=(.125,.52,.97,1)
sky.inputs[1].default_value=1.2
far.hide_render=True
bpy.ops.object.light_add(type='SUN',rotation=(.48,.65,1.3))
fill=bpy.context.object.data
fill.energy=1.0
fill.use_shadow=False
fill.color=(.78,.91,1)
# Ровная подсветка под навесами.
def texture(path):
    if str(path) in mats:return mats[str(path)]
    m=material(str(path),(1,1,1))
    tree=m.node_tree
    tex=tree.nodes.new('ShaderNodeTexImage')
    tex.image=bpy.data.images.load(str(path),check_existing=True)
    bs=tree.nodes['Principled BSDF']
    bs.inputs['Specular IOR Level'].default_value=.14
    tree.links.new(tex.outputs[0],bs.inputs[0])
    tree.links.new(tex.outputs[0],bs.inputs['Emission Color'])
    bs.inputs['Emission Strength'].default_value=.16
    return m

for title,px,py,pz in [('Den_Shanty',5,17,-120),('Biz_quarry_L0',0,8,-14)]:
    folder=R/'IslandHouses_v2/exports'
    doc=json.loads((folder/(title+'.json')).read_text('utf8'))
    bpy.ops.import_scene.gltf(filepath=str(folder/(title+'.glb')))
    for ob in bpy.context.selected_objects:
        if ob.type!='MESH':continue
        k=ob.name.split('.')[0]
        ob.data.materials.clear()
        ob.data.materials.append(texture(folder/doc['meshTexture'][k]))
        ob.matrix_world=Matrix.Translation(xyz((px,py,pz)))@Matrix.Rotation(math.pi,4,'Z')@ob.matrix_world
        if k=='Body__black':cloth=ob
black=cloth.data.materials[0]
blue=material('Blue banner',(.12,.59,.97))
def rgb(hexcode):return tuple(int(hexcode[i:i+2],16)/255 for i in [0,2,4])
def primitive(k,sz,col,ball=False):
    if ball:bpy.ops.mesh.primitive_uv_sphere_add(segments=16,ring_count=10,radius=.5)
    else:bpy.ops.mesh.primitive_cube_add(size=1)
    ob=bpy.context.object
    ob.name=k
    ob.data.transform(Matrix.Diagonal(Vector((sz[0],sz[2],sz[1],1))))
    ob.data.materials.append(material(col,rgb(col)))
    return ob
def at(p):return Matrix.Translation(xyz(p))
def get(k):return json.loads((T/(k+'.json')).read_text('utf8'))
for k,pos,sz,angle,col,pitch in get('static'):
    ob=primitive(k,sz,col)
    ob.matrix_world=at(pos)@Matrix.Rotation(angle,4,'Z')@Matrix.Rotation(pitch,4,'X')
tools=[]
for k,col,w,h,d,x,y,z,*extra in get('props'):
    for tag in ([k,'Wheel2'] if k=='Wheel' else [k]):
        tools.append((tag,primitive(tag,(w,h,d),col,len(extra)>1),at((x,y,z))@Matrix.Rotation(extra[0] if extra else 0,4,'Y')))
# Геометрия именно из бинарных данных загрузки Roblox, с UV и отдельной пластиной лица.
def skin(path,mat):
    data=path.read_bytes()
    nv,nn,nt,nf=struct.unpack_from('<4I',data)
    verts=np.frombuffer(data,'<f4',nv*3,16).reshape(-1,3)
    uvbase=16+(nv+nn)*12
    uv=np.frombuffer(data,'<f4',nt*2,uvbase).reshape(-1,2).copy()
    uv[:,1]=1-uv[:,1]
    inds=np.frombuffer(data,'<u2',nf*9,uvbase+nt*8).reshape(-1,9)
    ob=mesh(path.stem,[xyz(v) for v in verts],inds[:,:3].tolist(),mat)
    layer=ob.data.uv_layers.new()
    layer.data.foreach_set('uv',uv[inds[:,6:].reshape(-1)].ravel())
    return ob
actors=get('actors')
cast={}
for slot,meta in actors.items():
    i=int(slot)
    directory=R/('PirateMarines_v5_shoulders' if i<=6 else 'PirateCivilians_v1' if i<=10 else 'StarCrew_v1')
    tag=meta['model'].lower().replace('marine_','').replace('crew_','')
    parts=[]
    for k,(bone,x,y,z) in meta['parts'].items():
        gun=bone=='Rifle'
        base=R/'StarCrew_v1' if gun else directory
        filename=('arm_AK' if gun else meta['model'])+'.'+k.replace(' ','_')+'.mesh'
        path=next((base/'upload'/p/filename for p in ['d','keep','b'] if (base/'upload'/p/filename).exists()))
        tex=base/'textures'
        pathtex=tex/(tag+('_head.png' if k=='Head' else '_face.png' if k=='FacePlate' else '_body.png'))
        if gun:pathtex=base/'textures/gun_gun.png'
        if k=='FacePlate' and (tex/tag).is_dir():pathtex=tex/tag/'Idle_0.png'
        mat=texture(pathtex)
        ob=skin(path,mat)
        variants={}
        if k=='FacePlate' and (tex/tag).is_dir():
            for expression in meta['faces']:
                imagefile=tex/tag/(expression+'.png')
                if imagefile.exists():variants[expression]=texture(imagefile)
        parts.append((ob,bone,at((x,y,z)),variants,mat))
    cast[i]=parts
cast[12]=[]
for ob,b,m,v,mat in cast[11]:
    clone=ob.copy()
    sc.collection.objects.link(clone)
    cast[12].append((clone,b,m,v,mat))
frames=get('frames')
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.clip_end=3200
cam.data.clip_start=.07
raft=[]
for j in range(8):
    raft.append((primitive('Raft',[1.7,.45,10],['a96a36','b97c41'][j%2]),(j*1.72-6, -3.9,-6)))
for x in [-5,5]:
    raft.append((primitive('Post',[.48,2.4,.48],'754326'),(x,-3,-10)))
    raft.append((primitive('Line',[.54,.35,.54],'edc379'),(x,-2.1,-10)))
puffs=[primitive('Smoke',[1,1,1],'cec6b8',True) for _ in range(6)]
sparks=[primitive('Flash',[.43,.44,.84],'ffb32c',True) for _ in range(2)]
for ob in sparks:ob.data.materials[0].node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value=4
cuts=[
(0,0,(35,6,171),(17,6,82),(0,14,-28),34,'ДВА КЛЫКА   /   Южный причал'),
(6,6,(120,129,107),(155,148,-83),(0,9,-45),29,'Каменоломня и северный лагерь'),
(11,11,(24,42,-42),(-21,39,-56),(3,24,-110),32,'Лагерь   /   Частокол и дозорная вышка'),
(15,15,(-18,35.6,-92),(-16,35.5,-93),(-18.6,34,-101),32,'Часовой на вышке'),
(18,0,(6,23,-77),(5,22,-77),(5,20,-84),16,'Смена караула'),
(23,23,(38,27,19),(5,23,24),(0,14,-14),31,'Каменоломня   /   Двор'),
(26,0,(31,13,-15),(29,13,-16),(20,11.55,-12),27,'У забоя'),
(30,4,(10,14,1),(13,14,3),(18,10.7,-8),29,'Погрузка камня'),
(34,8,(19,13,6),(6,13,6),None,32,'Тележка идёт к дробилке'),
(38,22,(-10,11,45),(-10,7,58),None,33,'Готовый камень несут к причалу'),
(42,32,(16,39,-78),(0,36,-77),(5,25,-111),27,'Дом капитана'),
(45,35,(1,28,-116),(4,27,-116),(5,26.4,-126),23,'Внутри логова'),
(48,38,(-12.2,12.7,-21.5),(-12.6,12.6,-24),(-18,10.8,-24),17,'Под крышей каменоломни'),
(51,46,None,None,None,25,'Тревога   /   Пленные ищут укрытие'),
(55,52,None,None,None,31,'Бой за ворота'),
(59,56,None,None,None,31,'Последний дозорный'),
(61,58,(32,14,-1),(27,13,-1),(21,11,-11),28,''),
(66,63,(32,17,7),(15,15,11),(14,11,-9),33,'Работа продолжается'),
(70,70,(31,29,-54),(14,30,-78),None,30,'К оружейной стойке'),
(75,79,(-14,25.3,-96),(-15,24,-96),(-7,20,-98),23,'Один из рабочих берёт винтовку'),
(80,84,(-27,30,-115),(-25,36,-114),None,29,'Первый обход'),
(85,89,(-18,35,-93),(-15.8,36,-91),(-18.6,34,-101),33,'Новый защитник'),
(89,93,(-63,99,-61),(-143,111,85),(0,13,-49),25,'ДВА КЛЫКА   /   Остров свободен'),
(95,99,None,None,None,30,'')]
(T/'cuts.json').write_text(json.dumps(cuts,ensure_ascii=False),'utf8')
def update(scene):
    t=(scene.frame_current-1)/30
    j=max(j for j,c in enumerate(cuts[:-1]) if c[0]<=t)
    start,src,eye,end,aim,lens,caption=cuts[j]
    u=(t-start)/(cuts[j+1][0]-start)
    f=frames[min(len(frames)-1,round((t-start+src)*30))]
    locs={}
    for parts in cast.values():
        for ob,*_ in parts:ob.hide_render=True
    trans={k:transform(v) for k,v in f['goods'].items()}
    for key,person in f['people'].items():
        pose={k:transform(v) for k,v in person['pose'].items()}
        locs[int(key)]=pose['Torso'].translation
        for ob,b,m,variants,mat in cast[12 if key=='12' else person['skin']]:
            ob.hide_render=False
            ob.matrix_world=pose[b]@m
            if variants:ob.data.materials[0]=variants.get(person['face'],mat)
        for k in ['Pick','Stone','Sack']:
            if k in pose:trans[k]=pose[k]
    for k,ob,m in tools:
        ob.hide_render=k not in trans
        if k in trans:ob.matrix_world=trans[k]@m
    for ob in sparks:ob.hide_render=True
    for ob,k in zip(sparks,['12',str(f.get('target'))]):
        person=f['people'].get(k)
        if person and person['shot'] and t*10%1<.36:
            ob.hide_render=False
            ob.matrix_world=transform(person['pose']['Rifle'])@at((0,.2,3.2))
    cloth.data.materials[0]=blue if f['free'] else black
    for n,ob in enumerate(puffs):
        a=(n/6+t*.18)%1
        ob.location=xyz((14.6+3*a*a,19+9*a,-99.4+.4*math.sin(5*a)))
        ob.scale=Vector((1.6,1.8,2.3))*(.4+math.sin(a*math.pi)*.76)
    if eye:
        origin=xyz(eye).lerp(xyz(end),u)
        target=xyz(aim) if aim else locs[10 if j==9 else 9 if j==8 else 8]
    else:
        pos=xyz(f['player'])
        origin=pos+xyz((2.6,5.8,5.8))
        target=locs.get(f.get('target'),pos+xyz((-2,4,-14)))
        if j==13 and t>=53:
            origin=xyz((31,14,-4));target=xyz((22,10,-10));lens=32
        if j==14:origin=pos+xyz((2.5,5,3))
        if j==15:origin=pos+xyz((3.2,4,6));target=xyz((-18,29,-101));lens=23
    for ob,offset in raft:
        ob.hide_render=j!=0
        ob.location=origin+xyz(offset)
    cam.location=origin
    cam.rotation_euler=(target-origin).to_track_quat('-Z','Y').to_euler()
    cam.data.lens=lens
for pt in [(4,30,-121),(-15,15,-23),(-6,23,-99),(14.6,20,-99.4)]:
    bpy.ops.object.light_add(type='POINT',location=xyz(pt))
    lamp=bpy.context.object.data
    lamp.energy=750 if pt[0]!=14.6 else 1500
    lamp.color=(1,.72,.44)
    lamp.shadow_soft_size=1.3
bpy.app.handlers.frame_change_pre.append(update)
dest=T/mode
dest.mkdir(exist_ok=True)
sc.render.filepath=str(dest/'f')
sc.render.use_overwrite=False
if mode=='pickup':
    for start,stop in [(18,23),(30,38),(53,55),(66,70),(75,79)]:
        sc.frame_start=30*start+1
        sc.frame_end=30*stop
        bpy.ops.render.render(animation=True)
elif mode=='film' or mode.startswith('sheet'):
    sc.frame_start=int(rest[0]) if rest else 1
    sc.frame_end=int(rest[1]) if rest else 2850
    sc.frame_step=30 if mode.startswith('sheet') else 1
    bpy.ops.render.render(animation=True)
else:
    for second in map(float,rest):
        sc.frame_set(round(second*30)+1)
        sc.render.filepath=str(dest/('%04d.jpg'%round(second*10)))
        bpy.ops.render.render(write_still=True)
