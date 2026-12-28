# Запускается в конце build.py. Общий масштаб в шестом кадре.
sc.render.engine='CYCLES'
sc.cycles.samples=3
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.world=bpy.data.worlds.new('Studio')
sc.world.color=(.68,.78,1)
sc.view_settings.view_transform='Khronos PBR Neutral'
sc.render.image_settings.file_format='JPEG'
sc.render.image_settings.quality=95
sc.render.resolution_percentage=100
bpy.ops.object.light_add(type='SUN',rotation=(.54,.34,-.16))
bpy.context.object.data.energy=2.15
bpy.context.object.data.angle=.3
bpy.ops.mesh.primitive_plane_add(size=500,location=(0,0,-1.43))
ground=bpy.data.materials.new('SeaGlass')
ground.diffuse_color=(.36,.62,.7,1)
bpy.context.object.data.materials.append(ground)
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
cam.data.clip_end=400
cam.location=(85,-76,53)
cam.rotation_euler=(-cam.location).to_track_quat('-Z','Y').to_euler()
right=cam.rotation_euler.to_matrix()@X
def layout(items,idx):
    copies=[]
    x=0
    bounds=[]
    for key,angle in items:
        pts=[R(angle)@v.co for o in models[key] for v in o.data.vertices]
        xs=[v.dot(right) for v in pts]
        dx=x-min(xs)
        for obj in models[key]:
            o=obj.copy()
            sc.collection.objects.link(o)
            copies.append(o)
            o.hide_render=False
            o.rotation_euler.z=angle
            o.location=right*dx
            if key=='R6': o.location.z=-1.42
        x=dx+max(xs)+2
        bounds.extend([v+right*dx for v in pts])
    up=cam.rotation_euler.to_matrix()@Y
    ys=[v.dot(up) for v in bounds]
    w=x+1
    h=max(15,max(ys)-min(ys)+4)
    cam.location=V((85,-76,53))+right*(x/2-1)+up*((max(ys)+min(ys))/2)
    cam.data.ortho_scale=w
    sc.render.resolution_x=2300 if idx==6 else 1520
    sc.render.resolution_y=int(sc.render.resolution_x*h/w)
    sc.render.filepath=str(out/('0%d.jpg'%idx))
    bpy.ops.render.render(write_still=True)
    for o in copies: bpy.data.objects.remove(o,do_unlink=True)
for j,items in enumerate(models.values()):
    for o in items:
        o.location.x=j*20
        o.hide_render=False
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out/'AllyBoats.blend'))
for items in models.values():
    for o in items: o.hide_render=True
layout([(k,-.24) for k in ['R6',*specs]],6)
for idx,k in enumerate(specs,1): layout([(k,0),(k,pi)],idx)
