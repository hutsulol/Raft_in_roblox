"""Blender background preview, not a Studio render. Use transforms from the island export."""
import bpy, json, os, sys, math
import numpy as np
from pathlib import Path
from mathutils import Vector, Matrix
from xml.etree import ElementTree as ET
args=sys.argv[sys.argv.index('--')+1:]
out=Path(args[0]).resolve()
spec=json.loads((out/'spec.json').read_text(encoding='utf8'))
smuggler=spec['id']=='SmugglerIsle_SCENE'
art=Path(os.environ.get("OCEAN_ROOT","E:/Projects/RobloxOcean"))/"assets"
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=2 if os.getenv('DRAFT') else 4
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.cycles.transparent_max_bounces=10
sc.render.resolution_x,sc.render.resolution_y=1184,666
sc.render.resolution_percentage=45 if os.getenv('DRAFT') else 100
sc.render.image_settings.file_format='PNG'
sc.view_settings.view_transform='Khronos PBR Neutral'
sc.world=bpy.data.worlds.new("Sky")
sc.world.use_nodes=True
sky=sc.world.node_tree.nodes.get('Background')
sky.inputs[0].default_value=(.42,.73,.96,1)
sky.inputs[1].default_value=1.04
bpy.ops.object.light_add(type='SUN',rotation=(.62,-.52,-.35))
sun=bpy.context.object.data
sun.angle=.14
sun.energy=3
sun.color=(1,.87,.67)
def linear(c):return tuple(float(x)**2.2 for x in c)+(1,)
mats={}
def material(tag,rgb,metal=False,power=0,alpha=1):
    if tag in mats:return mats[tag]
    m=bpy.data.materials.new(tag)
    m.use_nodes=True
    p=m.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value=linear(rgb)
    p.inputs['Roughness'].default_value=.39 if metal else .76
    p.inputs['Metallic'].default_value=.47 if metal else 0
    p.inputs['Alpha'].default_value=alpha
    p.inputs['Emission Color'].default_value=linear(rgb)
    p.inputs['Emission Strength'].default_value=power
    mats[tag]=m
    return m

def obj(name,mesh):
    o=bpy.data.objects.new(name,mesh)
    sc.collection.objects.link(o)
    return o
def mesh(name,verts,faces,m):
    geo=bpy.data.meshes.new(name)
    geo.from_pydata(verts,[],faces)
    geo.materials.append(m)
    geo.update()
    return obj(name,geo)
def xyz(v):return Vector((v[0],-v[2],v[1]))
M=Matrix(((1,0,0),(0,0,-1),(0,1,0)))
def transform(cf):
    m=M@Matrix((cf[3:6],cf[6:9],cf[9:12]))@M.transposed()
    m=m.to_4x4()
    m.translation=xyz(cf[:3])
    return m

g=np.load(out/'ground.npz')
pts,faces=g['points'],g['faces']
m=material("Tideglass",(1,1,1))
if 'uv' in g:
    uv=g['uv']
    node=m.node_tree.nodes.new('ShaderNodeTexImage')
    node.image=bpy.data.images.load(str(out/'Lightkeep.png'))
    m.node_tree.links.new(node.outputs[0],m.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
terrain=mesh("Cape",[xyz(v) for v in pts],faces.tolist(),m)
if 'uv' in g:
    layer=terrain.data.uv_layers.new()
    for l in terrain.data.loops:
        u,v=uv[l.vertex_index]
        layer.data[l.index].uv=(u,1-v)
else:
    for k,c in [('Sand',(.95,.8,.58)),('Grassland',(.38,.67,.29)),('Rock',(.63,.61,.57))]:
        terrain.data.materials.append(material(k,c))
    for p in terrain.data.polygons:
        p.material_index=1 if p.center.z<4 else 3 if p.normal.z<.78 else 2
for p in terrain.data.polygons:p.use_smooth=True
# Preview medium. Colour the water using the same mesh depth as the shore system.
sea=material("OpenWater",(.04,.31,.48),alpha=.81)
p=sea.node_tree.nodes['Principled BSDF']
p.inputs['Roughness'].default_value=.32
depth=g['depth']
rows,cols=depth.shape
axes=[np.linspace(-144,144,cols),np.linspace(-132,156,rows)]
if 'span' in spec: axes=[np.linspace(-spec['span'],spec['span'],n) for n in (cols,rows)]
for axis in axes:axis[0],axis[-1]=-2050,2050
wv=[xyz((x,0,z)) for z in axes[1] for x in axes[0]]
wf=[(i,i+cols,i+cols+1,i+1) for i in range(cols*(rows-1)) if (i+1)%cols]
water=mesh('Sea',wv,wf,sea)
attr=water.data.color_attributes.new(name="Depth",domain='POINT',type='FLOAT_COLOR')
for i in range(len(wv)):
    t=min(1,max(0,1+depth.flat[i]/26))
    attr.data[i].color=(.003+.042*t*t,.05+.53*t*t,.129+.51*t,1)
node=sea.node_tree.nodes.new('ShaderNodeVertexColor')
node.layer_name='Depth'
sea.node_tree.links.new(node.outputs[0],p.inputs['Base Color'])
sea.node_tree.links.new(node.outputs['Alpha'],p.inputs['Alpha'])
noise=sea.node_tree.nodes.new('ShaderNodeTexNoise')
noise.inputs['Scale'].default_value=1200
bump=sea.node_tree.nodes.new('ShaderNodeBump')
bump.inputs['Strength'].default_value=.14
bump.inputs['Distance'].default_value=.18
sea.node_tree.links.new(noise.outputs[0],bump.inputs['Height'])
sea.node_tree.links.new(bump.outputs[0],p.inputs['Normal'])
far=mesh('Horizon',[(-2200,-2200,-.17),(2200,-2200,-.17),(2200,2200,-.17),(-2200,2200,-.17)],[(0,1,2,3)],material('Blue',(.09,.39,.57),alpha=.35))
# Import once and instance original low-poly mesh data from each corresponding art pack.
protos={}
for file in ['ReefKit.glb','tide3/TideKit.glb','bloom4/BloomKit.glb','lagoon5/Lagoon.glb','foam6/Breakwater.glb','canopy9/Canopy09.glb']:
    bpy.ops.import_scene.gltf(filepath=str(art/file))
    for o in list(bpy.context.selected_objects):
        if o.type=='MESH':
            key=o.name.split('.')[0]
            box=np.array(o.bound_box)
            protos[key]=(o.data,Vector((box.max(0)+box.min(0))*.5),Vector(box.max(0)-box.min(0)))
        bpy.data.objects.remove(o,do_unlink=True)
for item in ET.parse(out/'landscape.rbxmx').findall('.//Item[@class="MeshPart"]'):
    a=item.find('Properties')
    name=a.findtext('string[@name="Name"]')
    geo,ctr,extent=protos[name]
    cf=[float(t.text) for t in a.find('CoordinateFrame')]
    w,h,d=[float(t.text) for t in a.find('Vector3[@name="size"]')]
    o=obj(name,geo)
    scale=Matrix.Diagonal(Vector((w/extent.x,d/extent.y,h/extent.z,1)))
    o.matrix_world=transform(cf)@Matrix.Rotation(math.pi,4,'Z')@scale@Matrix.Translation(-ctr)
for shape in ['Block','Cylinder','Ball']:
    if shape=='Block':bpy.ops.mesh.primitive_cube_add(size=1)
    if shape=='Cylinder':bpy.ops.mesh.primitive_cylinder_add(vertices=36,radius=.5,depth=1)
    if shape=='Ball':bpy.ops.mesh.primitive_uv_sphere_add(radius=.5)
    o=bpy.context.object
    protos[shape]=o.data
    bpy.data.objects.remove(o,do_unlink=True)
lamp=None
for name,shape,cf,dims,rgb,mat,trans in json.loads((out/'props.json').read_text()):
    w,h,d=dims
    o=obj(name,protos[shape].copy())
    rot=Matrix.Rotation(math.pi*.5,4,'Y') if shape=='Cylinder' else Matrix.Identity(4)
    o.matrix_world=transform(cf)@Matrix.Diagonal(Vector((w,d,h,1)))@rot
    o.data.materials.append(material(str(rgb)+mat+str(trans),rgb,mat=='Metal',2 if mat=='Neon' else 0,1-trans))
    if name=='Lamp':lamp=o
    if name=='Lamproom':o.visible_shadow=False
# 5.5 stud block rig next to the lighthouse steps for scale.
fig=material("Figure",(.16,.21,.27))
for v,d in [((-.48,1.07,0),(.9,2.14,.92)),((.48,1.07,0),(.9,2.14,.92)),
            ((0,3.14,0),(1.94,2,1.06)),((0,4.82,0),(1.44,1.36,1.33)),
            ((-1.36,3.11,0),(.73,2.06,1)),((1.36,3.11,0),(.73,2.06,1))]:
    o=obj('Scale',protos['Block'].copy())
    o.location=xyz(v)+xyz(spec.get('mannequin',(13,9.08,-1) if smuggler else (-30,20,-3.3)))
    o.scale=(d[0],d[2],d[1])
    o.data.materials.append(fig)
bpy.ops.object.camera_add()
sc.camera=bpy.context.object
views={'sea':((12,13,143),(0,20,0),27),'beach':((10,8,37),(-22,24,-7),20),
       'above':((6,166,100),(0,8,2),29),'wreck':((8,8,34),(31,9,28),24),
       'door':((0,21,5),(-27,25,-10),30),'scale':((-16,25,11),(-26,23.5,-6),35),
       'reef':((-50,-8,55),(-45,-11,32),24),'night':((35,19,126),(-5,21,-2),34)}
if smuggler:
    views={'sea':((0,13,105),(-3,14,0),28),'above':((14,116,82),(0,4,0),32),
           'beach':((1,7.3,25),(-3,12,-2),19),'crane':((-2,10,26),(-23,19,9),19),
           'scale':((1,14,16),(13,14,-9),30),'reef':((59,-7,42),(40,-13,28),22)}
views=spec.get('views',views)
for name in args[1:] or views:
    eye,aim,lens=views[name]
    sc.camera.location=xyz(eye)
    sc.camera.rotation_euler=(xyz(aim)-xyz(eye)).to_track_quat('-Z','Y').to_euler()
    overview=name=='above' and 'pads' in spec
    sc.camera.data.type='ORTHO' if overview else 'PERSP'
    if overview:
        sc.camera.data.ortho_scale=lens
        sc.render.resolution_x,sc.render.resolution_y=1184,888
    else:
        sc.render.resolution_x,sc.render.resolution_y=1184,666
        sc.camera.data.lens=lens
    sc.camera.data.clip_end=3300
    water.hide_render=name=='reef'
    far.hide_render=True
    for o in sc.objects:
        if o.name.startswith('Scale'):o.hide_render=name!='scale'
    sky.inputs[1].default_value=.16 if name=='night' else 1.04
    sun.energy=.12 if name=='night' else 3
    if name=='night':
        lamp.data.materials[0]=material("Beacon",(1,.76,.35),power=6)
        bpy.ops.object.light_add(type='POINT',location=lamp.location)
        bpy.context.object.data.energy=3100
        bpy.context.object.data.color=(1,.6,.22)
    sc.render.filepath=str(out/(name+'.png'))
    bpy.ops.render.render(write_still=True)
