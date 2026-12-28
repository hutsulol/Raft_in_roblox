# Запуск через defense.py -- --figures. Ортографическая съёмка каждого поста.
import numpy as np
from math import pi
refs=root.parent.parent/'ref/guns/models'
guns={}
for path in sorted(refs.glob('*.blend')):
    if path.stem=='Nest_Base':continue
    with bpy.data.libraries.load(str(path)) as (a,b):b.objects=a.objects
    group=guns[path.stem]=[]
    for o in b.objects:
        if not o:continue
        scene.collection.objects.link(o)
        o.hide_render=True
        if o.type=='MESH' and not re.match('Nest|bullet_|Deck|Turn|Tier|Side|Join|Cover|Bullet|floor|ground',o.name):
            group.append(o)
bpy.context.view_layer.update()
assert len(guns)==11
for o in scene.objects:
    if o.type=='MESH':o.hide_render=True
cam=scene.camera
cam.data.type='ORTHO'
cam.data.ortho_scale=11
scene.render.engine='CYCLES'
scene.cycles.samples=4
scene.cycles.max_bounces=2
scene.cycles.use_denoising=True
scene.render.resolution_percentage=100
w,h=316,272
scene.render.resolution_x=w
scene.render.resolution_y=h
scene.render.image_settings.file_format='PNG'
scene.render.image_settings.color_mode='RGBA'
scene.render.filepath=str(out/'tile.png')
sheet=np.ones((4*h,11*w,4),np.float32)*.05
sheet[:,:,3]=1
mats={}
def block(p,size,color,a=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=p)
    o=bpy.context.object
    o.dimensions=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.rotation_euler.x=a
    bevel=o.modifiers.new('Кромка','BEVEL')
    bevel.width=.055
    bevel.segments=2
    if color not in mats:
        m=mats[color]=bpy.data.materials.new(color)
        m.diffuse_color=[(n/255)**2.2 for n in bytes.fromhex(color)]+[1]
    o.data.materials.append(mats[color])
    return o
def sailor():
    skin,blue,cream='ffa95b','156095','fff5cf'
    yield block((0,0,2.4),(1.7,1,1.7),blue)
    yield block((0,0,3.8),(1.2,1.1,1.15),skin)
    yield block((0,0,4.35),(1.48,1.35,.42),cream)
    yield block((0,0,4.12),(1.3,1.25,.16),'bd3820')
    for s in (-1,1):
        yield block((s*.27,-.56,3.8),(.15,.12,.16),'202333')
        yield block((s*.42,0,.8),(.7,.8,1.6),'26334e')
        yield block((s,-.53,2.75),(.55,1.55,.65),skin)
fig=list(sailor())
for o in fig:o.hide_render=True
bpy.context.view_layer.update()
T=Matrix.Translation
for row,(name,i) in enumerate([('Launch',0),('Cutter',0),('Patrol',0),('Patrol',1)]):
    m=fleet[name]['mounts'][i]
    R=Matrix.Rotation(pi*i,4,'Z')
    origin=V((0,m[1],deck))
    aim=origin+R@V((0,.45,2))
    cam.location=aim+R@V((-16,-8,10))
    cam.rotation_euler=(aim-cam.location).to_track_quat('-Z','Y').to_euler()
    for col,(id,objects) in enumerate(guns.items()):
        mg=id.startswith('Pulemet')
        for o in models[name]:
            o.hide_render=o['Group']=='Pedestal'+str(i+1) and not mg
        copies=[]
        for o in objects+fig:
            q=o.copy()
            q.parent=None
            scene.collection.objects.link(q)
            q.hide_render=False
            if o in fig:
                q.matrix_world=T(origin)@R@T((0,2.28 if mg else 2.79,0))@o.matrix_world
            else:
                q.matrix_world=T(m if mg else origin)@R@Matrix.Scale(.74,4)@T((0,.45,-.685))@o.matrix_world
            copies.append(q)
        bpy.ops.render.render(write_still=True)
        im=bpy.data.images.load(scene.render.filepath)
        sheet[(3-row)*h+2:(4-row)*h-2,col*w+2:(col+1)*w-2]=np.array(im.pixels[:]).reshape(h,w,4)[2:-2,2:-2]
        bpy.data.images.remove(im)
        for q in copies:bpy.data.objects.remove(q,do_unlink=True)
    for o in models[name]:o.hide_render=True
im=bpy.data.images.new('Посты',width=11*w,height=h*4,float_buffer=True)
im.pixels.foreach_set(sheet.ravel())
scene.render.image_settings.file_format='JPEG'
scene.render.image_settings.color_mode='RGB'
scene.render.image_settings.quality=95
scene.view_settings.view_transform='Standard'
im.save_render(str(root/'out/gunners.jpg'))
# Отдельный крупный план крайних состояний одной и той же установки.
detail=bpy.data.images.new('Установка',width=w*3,height=h,float_buffer=True)
detail.pixels.foreach_set(np.concatenate([sheet[2*h:3*h,i*w:(i+1)*w,:] for i in (2,5,9)],axis=1).ravel())
detail.save_render(str(root/'out/mounts.jpg'))
(out/'tile.png').unlink()
