"""Blender 4.5 -b out/AllyBoats.blend -P tools/ally/defense.py"""
import bpy,bmesh,math,json,sys,re
from pathlib import Path
from mathutils import Vector as V, Matrix
from mathutils.bvhtree import BVHTree
root=Path(__file__).resolve().parents[2]
out=root/'out'/'defense'
out.mkdir(exist_ok=True)
fleet=json.loads((root/'out/assembly.json').read_text())
scene=bpy.context.scene
models={}
deck=1.48

def pedestal(x,y,z,m):
    return 1.44<=z<=m[2]+.025 and math.hypot(x,y-m[1])<1.78

def height(x,y,z,d):
    # Сжимаем гнутые планки с их родной развёрткой. Палубу и моторы не трогаем.
    if z<=deck:return z
    k=min(1,max(0,(d['mounts'][0][1]+3-y)/2))
    if len(d['mounts'])==2 and (abs(x)>4.4 or x>1.8 and y<15.8):
        k=max(k,min(1,max(0,(y-8)/2)))
    return z-k*max(.41*(z-deck),z-2.57)

for name,d in fleet.items():
    hull=bpy.data.objects[name+'_Hull']
    items=models[name]=[bpy.data.objects[key] for key in d['mesh']]
    total=sum(len(o.data.loop_triangles) for o in items)
    for o in items:o.location.x=0
    for i,m in enumerate(d['mounts']):
        key='Pedestal'+str(i+1)
        p=hull.copy()
        p.data=hull.data.copy()
        p.name=name+'_'+key
        p.data.name=p.name
        p['Group']=key
        scene.collection.objects.link(p)
        items.append(p)
        for obj in (p,hull):
            bm=bmesh.new()
            bm.from_mesh(obj.data)
            faces=[f for f in bm.faces if all(pedestal(*v.co,m) for v in f.verts)==(obj==hull)]
            bmesh.ops.delete(bm,geom=faces,context='FACES')
            bm.to_mesh(obj.data)
            bm.free()
        print(p.name,len(p.data.polygons))
        assert len(p.data.polygons)>100
        for a in d['parts']:
            if pedestal(*a[3:6],m) and a[6]<=3.49 and a[7]<=3.49:a[0]=key
    for v in hull.data.vertices:v.co.z=height(*v.co,d)
    for a in d['parts']:
        if a[0]!='Hull':continue
        x,y,z=a[3:6]
        lo,hi=[height(x,y,z+s*a[8]/2,d) for s in (-1,1)]
        a[5],a[8]=(hi+lo)/2,max(.02,hi-lo)
    for a in d['collision']:
        if a[0].startswith('Side'):
            x,y,z=a[1:4]
            top=height(x,y,z+a[6]/2,d)
            a[3],a[6]=(top+1.44)/2,top-1.44
    assert total==sum(len(o.data.loop_triangles) for o in items)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='DESELECT')
    for o in items:
        o.select_set(True)
        pts=[v.co for v in o.data.vertices]
        low=V([min(t) for t in zip(*pts)])
        high=V([max(t) for t in zip(*pts)])
        d['mesh'][o.name]=[o['Group'],*(low+high)*.5,*high-low]
    for i,m in enumerate(d['mounts']):
        mark=bpy.data.objects.new('GunMount'+('2' if i else ''),None)
        scene.collection.objects.link(mark)
        mark.location=m
        mark.rotation_euler.z=0 if i else math.pi
        mark.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),use_selection=True,export_extras=True,
                              export_format='GLB',export_yup=True,export_animations=False)
    for o in list(scene.objects):
        if o.name.startswith('GunMount'):bpy.data.objects.remove(o,do_unlink=True)
    tree=BVHTree.FromPolygons([v.co.copy() for v in hull.data.vertices],[tuple(f.vertices) for f in hull.data.polygons])
    for i,m in enumerate(d['mounts']):
        # Пересечение всех граней с двумя вертикальными полуплоскостями сектора.
        start,end=(-65,-42) if i else (-80,80)
        def boundary(a):
            ang=math.radians(a)
            return V((math.cos(ang),math.sin(ang),0))*(1 if i else -1)
        def clip(vs,n):
            result=[]
            for j,b in enumerate(vs):
                a=vs[j-1]
                u,v=n.dot(a),n.dot(b)
                if (u>0)!=(v>0):result.append(a.lerp(b,u/(u-v)))
                if v>=0:result.append(b)
            return result
        top=0
        for f in hull.data.polygons:
            pts=[hull.data.vertices[j].co-V((0,m[1],0)) for j in f.vertices]
            for n in (-boundary(start),boundary(end)):
                pts=clip(pts,n)
            for v in pts:top=max(top,v.z)
        print('CLEARANCE',name,i,start,end,round(top,4),flush=True)
        assert top<2.66
        for z in (2.65,3.03):
            bad=[]
            for a in range(-80,81):
                dr=Matrix.Rotation(math.radians(a),3,'Z')@V((0,1 if i else -1,0))
                if tree.ray_cast(V((0,m[1],z)),dr,20)[0] is not None:bad.append(a)
            print('SECTOR',name,i,z,bad,flush=True)
(out/'assembly.json').write_text(json.dumps(fleet),encoding='utf8')
if '--figures' in sys.argv:
    exec((root/'tools/ally/gunners.py').read_text(encoding='utf8'))
