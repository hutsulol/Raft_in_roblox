# Сравниваем с оригиналом в одном освещении. Демонстрационные пушки не входят в экспорт.
def weapon(key):
    global name,groups
    groups={}
    name=key
    tube((0,0,0),(0,0,.33),1.04,'iron',16)
    tube((0,0,.3),(0,0,1.63),.64,'dark',12)
    tube((0,0,1.49),(0,0,1.79),.91,'iron',12)
    p=Z*1.93
    if key=='Ballista':
        box(p,(.64,3.8,.52),'wood')
        for s in (-1,1):
            tip=p+V((s*2.7,.3,0))
            beam(p-Y,tip,.31,.31,'oak')
            tube(tip,p+Y*1.48,.047,'rope',6)
        tube(p+Z*.33+Y,p+Z*.33-Y*2.7,.097,'iron')
    else:
        mg=key.startswith('Pulemet')
        big=key=='MagmaCannon'
        r=.29 if mg else .61 if big else .49
        box(p,(1.59 if mg else 2.26,1.8,1.31),'plate',bv=.2)
        for start,end,rad,c in [(.69,2.38,r,'dark'),(1,1.25,r*1.24,'bolt' if big else 'iron'),
                                (2.12,2.55,r*1.21,'iron'),(2.54,2.58,r*.79,'dark')]:
            tube(p-Y*start,p-Y*end,rad,c,12)
        if mg:
            box(p+X*.94,(.52,1.1,.69),'wood')
            if key.endswith('2'):
                for x in [-.53,.53]:tube(p+X*x-Y*.78,p+X*x-Y*2.77,.172,'iron')
    models[key]=finish()

groups={}
for x in [-.5,.5]:
    box((x,0,1),(1,1,2),'ink')
    box((x*3,0,3),(1,1,2),'skin')
box((0,0,3),(2,1,2),'plate')
for x in [-.22,.22]:box((x,-.55,4.7),(.1,.07,.19),'dark')
tube((0,0,4),(0,0,5.16),.6,'skin',12,.12)
name='R6'
models[name]=finish()
armed=[('OpenBoat','Pulemet_lvl_1'),('RIB','Pulemet_lvl_2'),('Launch','Cannon'),
       ('Launch','Ballista'),('Cutter','MagmaCannon'),('Patrol','Cannon')]
for _,key in armed:
    if key not in models:weapon(key)
models['Owner']=source
for items in models.values():
    for o in items:o.hide_render=True

# Параллельное освещение под теми же углами, что и три площадных источника оригинала.
sc.render.engine='CYCLES'
sc.cycles.samples=6 if phase=='final' else 2
sc.cycles.max_bounces=3
sc.cycles.use_denoising=True
sc.render.image_settings.file_format='JPEG'
sc.render.image_settings.color_mode='RGB'
sc.render.image_settings.quality=97
sc.render.resolution_percentage=100
sc.view_settings.view_transform='Khronos PBR Neutral'
sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.48,.54,.67,1)
sc.world.node_tree.nodes['Background'].inputs[1].default_value=.85
for pos,power,radius in [((-15,-22,35),2.68,.46),((18,10,23),1.64,.52),((2,20,10),.71,.43)]:
    bpy.ops.object.light_add(type='SUN',location=pos)
    lamp=bpy.context.object
    lamp.data.energy=power
    lamp.data.angle=radius
    lamp.rotation_euler=(Z*3-V(pos)).to_track_quat('-Z','Y').to_euler()
bpy.ops.mesh.primitive_plane_add(size=500,location=(0,0,-.669))
sea=bpy.context.object
sea.visible_diffuse=sea.visible_glossy=sea.visible_shadow=False
water=bpy.data.materials.new('Голубой фон')
water.use_nodes=True
nt=water.node_tree
em=nt.nodes.new('ShaderNodeEmission')
em.inputs[0].default_value=(.054,.177,.443,1)
nt.links.new(em.outputs[0],nt.nodes['Material Output'].inputs['Surface'])
sea.data.materials.append(water)
cam=sc.camera
cam.hide_render=False
cam.data.type='ORTHO'
cam.data.clip_end=500
eye=V((26,-43,25.1))
cam.rotation_euler=(-eye).to_track_quat('-Z','Y').to_euler()
right=cam.rotation_euler.to_matrix()@X
up=cam.rotation_euler.to_matrix()@Y
def layout(items,filename):
    copies=[]
    x=0
    ext=[]
    def add(key,p,angle=0):
        for obj in models[key]:
            o=obj.copy()
            sc.collection.objects.link(o)
            copies.append(o)
            o.hide_render=False
            o.rotation_euler.z+=angle
            o.location+=p
            ext.extend([(o.location+o.rotation_euler.to_matrix()@v.co).dot(up) for v in o.data.vertices if v.co.z+o.location.z>-.7])
    for key,gun in items:
        xs=[(o.matrix_world@v.co).dot(right) for o in models[key] for v in o.data.vertices]
        dx=x-min(xs)
        p=right*dx
        add(key,p)
        if key=='OpenBoat':add('R6',p+V((.94,.88,1.49)),.32)
        if gun:
            for i,point in enumerate(fleet[key]['mounts']):add(gun,p+V(point),i*pi)
        x=dx+max(xs)+1.58
    w=x+2.6
    h=max(ext)-min(ext)+4.8
    cam.location=eye+right*(x/2-.79)+up*((max(ext)+min(ext))/2)
    cam.data.ortho_scale=w
    sc.render.resolution_x=(max(2400,len(items)*710) if phase=='final' else max(1540,len(items)*405))
    sc.render.resolution_y=int(sc.render.resolution_x*h/w)
    sc.render.filepath=str(out/(filename+'.jpg'))
    bpy.ops.render.render(write_still=True)
    for o in copies:bpy.data.objects.remove(o,do_unlink=True)

layout([('RIB',None),('Owner',None),('Launch',None)],'compare')
layout([(k,None) for k in specs],'boats')
if phase=='final' or phase=='third':
    layout(armed,'boats_guns')
if phase=='final':
    # В рабочей сцене оставляем только пять корпусов, без пиратов и макетов оружия.
    keep=[o for k in specs for o in models[k]]
    for o in list(sc.objects):
        if o not in keep and o.type=='MESH':bpy.data.objects.remove(o,do_unlink=True)
    for j,key in enumerate(specs):
        for o in models[key]:
            o.hide_render=False
            o.location.x=j*17
    cam.location=eye+X*34
    cam.data.ortho_scale=96
    # Убираем неиспользуемые данные исходной сцены, в том числе пиратские атласы.
    bpy.ops.outliner.orphans_purge(do_recursive=True)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'AllyBoats.blend'))
