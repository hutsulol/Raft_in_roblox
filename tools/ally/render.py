# Отдельные демонстрационные макеты орудий. Не попадают в экспорт или в корпус.
def weapon(key):
    global name,groups
    groups={}
    name=key
    g='Preview'
    tube((0,0,0),(0,0,.33),1.02,'ink',g,16)
    tube((0,0,.3),(0,0,1.71),.58,'metal',g)
    tube((0,0,1.51),(0,0,1.79),.91,'rubber',g)
    p=Z*1.93
    if key=='Ballista':
        box(p,(.64,3.8,.52),'wood',g=g)
        for side in [-1,1]:
            tip=p+V((side*2.7,.3,0))
            beam(p-Y,tip,.31,.31,'dark',g)
            tube(tip,p+Y*1.48,.047,'rope',g,6,0)
        tube(p+Z*.33+Y,p+Z*.33-Y*2.7,.097,'steel',g)
    else:
        mg=key.startswith('Pulemet')
        big=key=='MagmaCannon'
        r=.29 if mg else .61 if big else .49
        box(p,(1.59 if mg else 2.26,1.8,1.31),'shade' if mg else 'metal',bv=.2,g=g)
        for start,end,rad,c in [(.69,2.38,r,'ink'),(1,1.25,r*1.24,'red' if big else 'steel'),
                                (2.12,2.55,r*1.21,'metal'),(2.54,2.58,r*.79,'ink')]:
            tube(p-Y*start,p-Y*end,rad,c,g,12)
        if mg:
            box(p+X*.94,(.52,1.1,.69),'wood',g=g)
            if key.endswith('2'):
                for x in [-.53,.53]: tube(p+X*x-Y*.78,p+X*x-Y*2.77,.172,'ink',g)
    models[key]=finish()

sc.render.engine='CYCLES'
sc.cycles.samples=4
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.world=bpy.data.worlds.new('Гавань')
sc.world.color=(.61,.71,.83)
sc.view_settings.view_transform='Khronos PBR Neutral'
sc.render.image_settings.file_format='JPEG'
sc.render.image_settings.quality=96
sc.render.resolution_percentage=100
bpy.ops.object.light_add(type='SUN',rotation=(.56,.36,-.16))
bpy.context.object.data.energy=2.65
bpy.context.object.data.angle=.24
bpy.ops.mesh.primitive_plane_add(size=500,location=(0,0,0))
sea=bpy.data.materials.new('Вода')
sea.use_nodes=True
t=sea.node_tree
bs=t.nodes.get('Principled BSDF')
bs.inputs['Base Color'].default_value=(.028,.168,.226,1)
bs.inputs['Roughness'].default_value=.21
tex=t.nodes.new('ShaderNodeTexNoise')
tex.inputs['Scale'].default_value=163
tex.inputs['Detail'].default_value=3
normal=t.nodes.new('ShaderNodeBump')
normal.inputs['Strength'].default_value=.38
normal.inputs['Distance'].default_value=.26
t.links.new(tex.outputs['Fac'],normal.inputs['Height'])
t.links.new(normal.outputs['Normal'],bs.inputs['Normal'])
bpy.context.object.data.materials.append(sea)
bpy.ops.object.camera_add()
cam=sc.camera=bpy.context.object
cam.data.type='ORTHO'
cam.data.clip_end=400
eye=V((91,-94,72))
cam.rotation_euler=(-eye).to_track_quat('-Z','Y').to_euler()
right=cam.rotation_euler.to_matrix()@X
up=cam.rotation_euler.to_matrix()@Y
def layout(items,filename):
    copies=[]
    x=0
    bounds=[]
    def add(key,p,angle=0):
        for obj in models[key]:
            o=obj.copy()
            sc.collection.objects.link(o)
            copies.append(o)
            o.hide_render=False
            o.rotation_euler.z=angle
            o.location=p
            bounds.extend([p+R(angle)@v.co for v in o.data.vertices if v.co.z+p.z>0])
    for key,weapon in items:
        xs=[v.co.dot(right) for o in models[key] for v in o.data.vertices]
        dx=x-min(xs)
        p=right*dx
        add(key,p)
        if key=='OpenBoat': add('R6',p+V((.81,1.82,1.11)),.35)
        if weapon:
            for i,point in enumerate(fleet[key]['mounts']): add(weapon,p+V(point),i*pi)
        x=dx+max(xs)+2.25
    ys=[v.dot(up) for v in bounds]
    w=x+2.85
    h=max(ys)-min(ys)+6
    cam.location=eye+right*(x/2-1.125)+up*((max(ys)+min(ys))/2)
    cam.data.ortho_scale=w
    sc.render.resolution_x=3300 if len(items)==6 else 2800
    sc.render.resolution_y=int(sc.render.resolution_x*h/w)
    sc.render.filepath=str(out/(filename+'.jpg'))
    bpy.ops.render.render(write_still=True)
    for o in copies: bpy.data.objects.remove(o,do_unlink=True)

for j,items in enumerate(models.values()):
    for o in items: o.location.x=j*20
bpy.context.preferences.filepaths.save_version=0
cam.location=eye+X*42
cam.data.ortho_scale=111
bpy.ops.wm.save_as_mainfile(filepath=str(out/'AllyBoats.blend'))
armed=[('OpenBoat','Pulemet_lvl_1'),('RIB','Pulemet_lvl_2'),('Launch','Cannon'),
       ('Launch','Ballista'),('Cutter','MagmaCannon'),('Patrol','Cannon')]
for _,key in armed:
    if key not in models: weapon(key)
for items in models.values():
    for o in items: o.hide_render=True
layout([(k,None) for k in specs],'boats')
layout(armed,'boats_guns')
