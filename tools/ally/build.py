"""Blender 4.5 -b -t 6 -P tools/ally/build.py. Нос -Y, ватерлиния 0."""
from math import sin, cos, pi, atan2
import json
from pathlib import Path
import bpy, bmesh, numpy as np
from mathutils import Vector as V, Matrix as M
out=Path(__file__).resolve().parents[2]/'out'
out.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
fleet, models={},{}
specs={
 'Chaika':(17,8.6,[.05,.54,.83,.97,1,.99,.94,.87,.79],'ffbe17','ed8121',4.6,-4.8),
 'Harpooner':(26,8,[.04,.38,.72,.92,1,.98,.89,.65,.25],'11d6c1','116486',4,-7.9),
 'Turtle':(20,15,[.32,.74,.92,.99,1,.98,.91,.72,.34],'47c862','13665b',3.8,-6.4),
 'Raskat':(21,14,[.72,.97,1,1,1,1,1,.98,.86],'ff7158','b74765',4.5,-5.8),
 'Flagship':(29,12,[.08,.5,.81,.97,1,1,.99,.94,.76],'9950e4','4d368e',1,-8.7)}
colors=dict(ink='223557',metal='49638a',gold='ffb32b',sun='ffdf60',cream='fff1cc',white='fffdf3',
 wood='d88336',plank='f7b65f',dark='925026',blue='42cfe7',lime='c5ef62',bore='14233c',mint='adfff4',skin='ffca54')
I=M.Identity(3)
X,Y,Z=V((1,0,0)),V((0,1,0)),V((0,0,1))
def R(a,axis='Z'): return M.Rotation(a,3,axis)

def atlas(name):
    im=bpy.data.images.new(name,2048,2048)
    pix=np.ones((2048,2048,4),np.float32)
    y,x=np.mgrid[0:512,0:512]
    for j,(key,h) in enumerate(colors.items()):
        c=np.array(list(bytes.fromhex(h)))/255
        grain=.012*sin(j)*np.sin(x*.027+y*.044)+.018*np.cos(x*.019-y*.017)
        if key in ['wood','plank','dark']:
            grain+=.047*np.sin(y*.19+2*np.sin(x*.025+y*.013))+.018*np.cos(y*.68+x*.02)
        pix[j//4*512:j//4*512+512,j%4*512:j%4*512+512,:3]=np.clip(c*(1+grain[:,:,None]),0,1)
    im.pixels.foreach_set(pix.ravel())
    im.filepath_raw=str(out/(name+'.png'))
    im.file_format='PNG'
    im.save()
    im.pack()
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    t=m.node_tree
    tex=t.nodes.new('ShaderNodeTexImage')
    tex.image=im
    bs=t.nodes.get('Principled BSDF')
    bs.inputs['Roughness'].default_value=.59
    t.links.new(tex.outputs['Color'],bs.inputs['Base Color'])
    return m

def box(p,size,c,r=I,n=0,bv=.065,g='Hull'):
    p=V(p)
    if g!='Scale': d['parts'].append([g,colors[c],n,*p,*size,*[v for row in r for v in row]])
    bm=bmesh.new()
    if n: bmesh.ops.create_cone(bm,cap_ends=True,segments=n,radius1=.5,radius2=.5,depth=1)
    else: bmesh.ops.create_cube(bm,size=1)
    bm.transform(M.Diagonal(V(size)).to_4x4())
    if bv:
        edges=[e for e in bm.edges if not n or abs(e.verts[0].co.z-e.verts[1].co.z)<.001]
        bmesh.ops.bevel(bm,geom=edges,offset=min(bv,min(size)*.24),segments=1,affect='EDGES')
    verts,faces,uv=groups.setdefault(g,([],[],[]))
    i=len(verts)
    bm.verts.index_update()
    for v in bm.verts: verts.append(p+r@v.co)
    k=list(colors).index(c)
    for f in bm.faces:
        faces.append([i+v.index for v in f.verts])
        a,b=sorted(range(3),key=lambda j: abs(f.normal[j]))[:2]
        for v in f.verts: uv.extend(((k%4+.5+.88*v.co[a]/size[a])/4,(k//4+.5+.88*v.co[b]/size[b])/4))
    bm.free()

def tube(a,b,r,c,g='Hull',n=10,bv=.035):
    a,b=V(a),V(b)
    box((a+b)/2,(r*2,r*2,(b-a).length),c,(b-a).to_track_quat('Z','Y').to_matrix(),n,bv,g)

def beam(a,b,w,h,c,g='Hull',bv=.035):
    a,b=V(a),V(b)
    box((a+b)/2,((b-a).length+.035,w,h),c,(b-a).to_track_quat('X','Z').to_matrix(),0,bv,g)

def hull():
    def width(t):
        k=min(int(t*8),7)
        return (w[k]+(w[k+1]-w[k])*(8*t-k))*B/2
    for j in range(1,64):
        t=(j+.5)/64
        d['collision'].append(['Floor'+str(j),0,(t-.5)*L,1.22,2*width(t)-.12,L/64+.035,.5,0])
    for j in range(L):
        box((0,j+.5-L/2,1.31),(max(.12,2*min(width(j/L),width((j+1)/L))-.05),.98,.32),'wood' if j%3==0 else 'plank',bv=.024)
    pts=[(B*v/2,(i-4)*L/8) for i,v in enumerate(w)]
    path=pts+[(-x,y) for x,y in reversed(pts)]+pts[:1]
    for i,((x,y),(xx,yy)) in enumerate(zip(path,path[1:])):
        height=2.58+(.47 if name in ['Chaika','Harpooner','Flagship'] else .12)*max(0,(3-min(i,17-i))/3)
        v=V((xx-x,yy-y,0))
        d['collision'].append(['Side'+str(i),(x+xx)/2,(y+yy)/2,2,v.length+.1,.39,1.3,atan2(v.y,v.x)])
        for z,h,thick,c in [(-.72,1.06,.53,'shade'),(-.01,.4,.52,'cream'),(height/2+.065,height-.14,.48,'white' if name=='Chaika' else 'paint'),(height-.23,.22,.53,'paint' if name=='Chaika' else 'shade'),(height,.24,.63,'gold' if name in ['Flagship','Chaika'] else 'cream')]:
            beam((x,y,z),(xx,yy,z),thick,h,c,bv=.036 if z==height else 0)
    for x,y in pts[:1]+pts[-1:]:
        for s in [-1,1]:
            tube((s*x,y,-1.23),(s*x,y,2.73),.31,'gold',n=8)
    for j in range(8):
        box((0,(j-3.5)*L/8,-.98),(min(w[j],w[j+1])*B,L/8,.49),'shade',bv=.09)
    for s in [-1,1]:
        for y in ([] if name in ['Turtle','Raskat'] else [-1.6,1.6]):
            x=(width(.5+y/L)+.2)*s
            for lo,hi,r,c in [(-.14,.19,.56,'gold'),(.18,.23,.39,'ink'),(.23,.26,.27,'blue')]:
                tube((x+lo*s,y,1.44),(x+hi*s,y,1.44),r,c,n=12)
        for i in range(4):
            q=R(i*pi/2,'X')
            p=V((s*(B/2+.27),0,1.4))+q@Z*.28
            box(p,(.11,.38,.8),'gold' if name=='Chaika' else 'cream',q@R(pi/4,'X'),bv=.024)
        tube((s*(B/2+.27),0,1.4),(s*(B/2+.39),0,1.4),.27,'sun',n=8)
        x=s*w[6]*B*.49
        tube((x,L/4,2.52),(x,L/4,3.54),.24,'ink')
        tube((x,L/4,2.81),(x,L/4,3.38),.32,'sun','Lantern')
        tube((x,L/4,3.37),(x,L/4,3.52),.35,'gold')
    y=L/2+.42
    box((0,y,2.55),(2.12,1.55,1.9),'shade',bv=.32)
    box((0,y,2.84),(2.19,1.62,.27),'cream')
    box((0,y,.27),(.84,.9,3.3),'metal')
    tube((0,y,-.92),(0,y+.87,-.92),.28,'gold')
    for i in range(3):
        q=R(i*2*pi/3,'Y')
        box(V((0,y+.72,-.92))+q@Z*.51,(.36,.16,.9),'ink',q)
    d['attrs'].update(MotorPivot=[0,y,2.55],PropPivot=[0,y+.72,-.92],WheelPivot=[0,helm-1.62,3.65],WheelAxis=[0,1,0],DriverExit=[-2.6,helm,3.6])
    for key,sy in [('DriverSeat',helm),('GunnerSeat',gun+3.45)]:
        d[key]=[0,sy,2.65]
        tube((0,sy,1.44),(0,sy,2.53),.4,'ink')
        box((0,sy,2.5),(2.2,1.85,.35),'shade')
        box((0,sy+.84,3.15),(2.18,.34,1.57),'paint',bv=.15)
    box((0,helm-2.38,2.48),(2.5,1.22,2.05),'paint',bv=.16)
    box((0,helm-2.38,3.5),(2.65,1.3,.24),'ink')
    def rim(q): return (.79*sin(q),helm-1.62,3.65+.79*cos(q))
    for i in range(8):
        a,b=i*pi/4,(i+1)*pi/4
        tube(rim(a),rim(b),.1,'dark',n=6,bv=0)
        if i%2==0: tube((0,helm-1.62,3.65),rim(a),.065,'gold',n=6,bv=0)
    tube((0,helm-2.15,3.65),(0,helm-1.5,3.65),.23,'gold')

def flag(x,y,h,size):
    tube((x,y,1.44),(x,y,h+.18),.13,'dark')
    tube((x,y,h),(x,y,h+.33),.23,'gold')
    def at(j): return V((x+size*.043*sin(j*1.1),y+size*j/4,h-size*.32+.09*sin(j)))
    for j in range(4):
        a,b=at(j),at(j+1)
        beam(a,b,.1,size*.64,'cream')
        for s in [-1,1]: beam(a+s*Z*size*.263,b+s*Z*size*.263,.125,size*.09,'paint',bv=0)
    for s in [-1,1]:
        a=at(2)+X*s*.072
        for j in [-1,1]: beam(a,at(2+j)+X*s*.073+Z*.13*size,.11,.095*size,'shade',bv=.02)


def gunmount(y,suffix=''):
    g='TurretPitch'+suffix
    u='TurretYaw'+suffix
    h=4.75 if name!='Turtle' else 4.07
    a=V((0,y,h))
    tube((0,y,1.46),(0,y,1.85),1.42,'shade')
    tube((0,y,1.85),(0,y,h-.28),.75,'metal',u)
    tube((0,y,h-1.05),(0,y,h-.8),1.02,'gold',u)
    d['collision'].append(['GunBase'+suffix,0,y,2.42,1.8,1.8,2,0])
    if name=='Harpooner':
        box(a,(1.25,5.1,.94),'wood',g=g)
        for s in [-1,1]:
            p=a+V((s*3,-1.12,0))
            tip=a+V((s*5.45,.14,0))
            beam(a-Y*1.5,p,.74,.7,'shade',g)
            beam(p,tip,.61,.57,'paint',g)
            tube(tip-Z*.41,tip+Z*.41,.32,'gold',g)
            tube(tip,a+Y*2.35,.067,'cream',g,6,0)
            box(a+V((s*.31,-3.3,.62)),(.36,1.64,.36),'mint',R(s*.46),g=g)
        tube(a+V((0,2,.61)),a+V((0,-4,.61)),.18,'gold',g)
        muzzle=a+V((0,-4.1,.61))
    elif name=='Raskat':
        axis=V((0,-.63,.777)).normalized()
        for f,t,r,c in [(-1,1.6,1.63,'shade'),(-.6,1.6,1.69,'paint'),(1.46,2.28,1.99,'lime'),(2.27,2.32,1.55,'bore'),(2.31,2.34,1.2,'ink')]:
            tube(a+axis*f,a+axis*t,r,c,g,16,.09)
        for s in [-1,1]:
            p=a+axis*1.95+V((s*1.24,1.33,1.16))
            tube(p-axis*.52,p+axis*.38,.79,'lime',g)
            tube(p+axis*.38,p+axis*.48,.49,'white',g)
            tube(p+axis*.48,p+axis*.53,.29,'ink',g)
        muzzle=a+axis*2.4
    else:
        small=name=='Chaika'
        r=.29 if small else .58
        box(a,(1.62 if small else 2.98,2.47,1.36 if small else 1.99),'paint',bv=.29,g=g)
        box(a+Z*(.69 if small else 1),(1.6 if small else 2.97,2.28,.21),'cream',g=g)
        for f,t,rad,c in [(1.09,3.69,r,'metal'),(1.17,1.64,r*1.38,'gold'),(3.21,4,r*1.26,'ink'),(3.92,4.16,r*1.36,'gold'),(4.15,4.2,r*.91,'bore')]:
            tube(a+Y*f*(1 if suffix else -1),a+Y*t*(1 if suffix else -1),rad,c,g,12)
        for s in [-1,1]:
            for j in [-1,0,1]:
                box(a+V((s*(.82 if small else 1.5),j*.46,.08)),(.065,.25,.71),'sun',R(-.26,'X'),g=g)
        muzzle=a+Y*(4.25 if suffix else -4.25)
    for k,v in [('TurretYawPivot',a-Z*.9),('TurretPitchPivot',a),('Muzzle',muzzle)]:
        d['attrs'][k+suffix]=list(v)

def details():
    if name=='Chaika':
        flag(-2.28,5.9,7.66,3.29)
        for s in [-1,1]:
            beam((0,-10,2.85),(s*2.36,-6.27,2.79),.65,.72,'gold')
            beam((s*2.32,-6.26,2.83),(s*3.71,-4.09,3.52),.54,.48,'white')
    elif name=='Harpooner':
        flag(1.52,8.35,10.6,4)
        for x in [-1.53,1.53]:
            box((x,8,2.32),(.47,1.55,1.81),'shade')
            tube((x-.13,8,3.25),(x+.13,8,3.25),1.37,'gold',n=14)
        for j in range(11):
            tube((-1.4+j*.25,8,3.25),(-1.16+j*.25,8,3.25),1.05,'cream' if j%2 else 'plank',n=12)
        for s in [-1,1]:
            for j in range(3):
                x=s*(2.58+.39*j)
                tube((x,.2,2.6),(x,6.6,3.1),.18,'wood')
                tube((x,-.55,2.54),(x,.28,2.61),.22,'mint')
    elif name=='Turtle':
        flag(0,7.8,10.3,3.3)
        for s in [-1,1]:
            for y in [-1.7,5.2]:
                tube((s*3.38,y,1.42),(s*3.38,y,6.78),.27,'shade')
        for j in range(7):
            a=j*pi/3
            p=V((0,1.75,7.65)) if j==6 else V((4.04*cos(a),1.75+4.04*sin(a),6.94))
            q=R(pi/6) if j==6 else R(a)@R(.31,'Y')@R(pi/6)
            for z,r,h,c in [(0,2.39,.51,'gold'),(.31,2.13,.37,'paint' if j%2 else 'shade'),(.55,.53,.2,'lime')]:
                box(p+q@Z*z,(2*r,2*r,h),c,q,6,.06)
        d['collision'].append(['Roof',0,1.75,7,10,9,.68,0])
        for part,x,y,z,length,_,_,angle in d['collision']:
            if not part.startswith('Side') or abs(y)<2 or abs(y)>9: continue
            q=R(angle-pi/2)@R(pi/2,'Y')
            p=V((x,y,1.43))+q@Z*.34
            box(p,(2.25,2.98,.65),'shade',q,8,.1)
            box(p+q@Z*.37,(1.71,2.35,.29),'lime',q,8)
    elif name=='Raskat':
        flag(-4.4,6.78,8.6,3.96)
        for s in [-1,1]:
            box((s*6.53,0,.49),(2.66,19.5,3.25),'shade',bv=.8)
            for y in [-7,0,7]: box((s*6.56,y,.49),(2.8,1.02,3.35),'gold',bv=.36)
            for j in range(3):
                y=1+j*2
                tube((s*4,y,1.4),(s*4,y,2.67),.87,'ink')
                tube((s*4,y,2.61),(s*4,y,2.94),.87,'lime')
        box((0,8.41,2.32),(6.21,2.48,1.81),'wood',bv=.19)
        for x in [-2,2]: box((x,8.41,2.34),(.44,2.62,1.95),'gold')
    else:
        flag(-3.7,4.3,13.8,6.63)
        gunmount(9,'2')
        for z,t,r,c in [(1.44,4.5,1.62,'shade'),(4.5,9.84,1.27,'paint'),(8,8.61,1.31,'cream'),(9.59,10.15,1.5,'gold'),(10.13,10.19,1.12,'ink')]:
            tube((0,4.6,z),(0,4.6,t),r,c,n=14)
        for s in [-1,1]:
            for y in [-2.7,2.46]: tube((s*3.12,y,1.4),(s*3.12,y,7.16),.16,'gold')
            for j in range(3): beam((s*6.32,2+j*1.54,.69),(s*6.32,3+j*1.54,1.98),.16,.31,'gold')
        box((0,0,7.15),(7.69,6.38,.49),'cream',bv=.15)
        box((0,0,6.86),(7.45,6.23,.29),'gold')
        d['collision'].append(['Roof',0,0,7.1,7.6,6.3,.6,0])

def finish():
    objects=[]
    total=0
    for group,(verts,faces,uv) in groups.items():
        key=name+'_'+group
        mesh=bpy.data.meshes.new(key)
        mesh.from_pydata(verts,[],faces)
        mesh.uv_layers.new().data.foreach_set('uv',uv)
        mesh.update()
        mesh.materials.append(mat)
        o=bpy.data.objects.new(key,mesh)
        sc.collection.objects.link(o)
        o['Group']=group
        objects.append(o)
        total+=len(mesh.loop_triangles)
        xyz=np.array(verts)
        if group!='Scale': d['mesh'][key]=[group,*((xyz.min(0)+xyz.max(0))/2),*(xyz.max(0)-xyz.min(0))]
    print(name,total,'triangles',flush=True)
    assert total<=14000
    return objects

for name,(L,B,w,paint,shade,helm,gun) in specs.items():
    colors.update(paint=paint,shade=shade)
    groups={}
    d=fleet[name]=dict(parts=[],attrs={},collision=[],length=L,beam=B,mesh={})
    mat=atlas(name)
    hull()
    gunmount(gun)
    details()
    objects=models[name]=finish()
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),use_selection=True,export_extras=True)
(out/'assembly.json').write_text(json.dumps(fleet),encoding='utf8')
groups={}
for x in [-.5,.5]:
    box((x,0,1),(1,1,2),'ink',g='Scale')
    box((x*3,0,3),(1,1,2),'skin',g='Scale')
box((0,0,3),(2,1,2),'blue',g='Scale')
for x in [-.22,.22]: box((x,-.55,4.7),(.1,.07,.19),'ink',g='Scale')
tube((0,0,4),(0,0,5.16),.6,'skin','Scale',12)
name='R6'
models[name]=finish()
exec((Path(__file__).parent/'render.py').read_text(encoding='utf8'))
