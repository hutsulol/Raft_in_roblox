"""Blender 4.5, прототип PirateCombatBoats_v1. Масштаб в студах, нос -Y, ватерлиния 0."""
import bpy, bmesh, json, math, sys
import numpy as np
from pathlib import Path
from math import sin, cos, pi, atan2
from mathutils import Vector as V, Matrix as M

base=Path(__file__).resolve().parents[2]
ref=base/'ref_boat'
out=base/'out'
bpy.ops.wm.open_mainfile(filepath=str(ref/'CombatBoats_Textured.blend'),load_ui=False)
sc=bpy.context.scene
source=[o for o in bpy.data.collections['BOAT'].objects if o.get('level')==3]
ink=next(n.image for n in bpy.data.materials['CombatBoat_Painted_L3'].node_tree.nodes if n.type=='TEX_IMAGE')
assert tuple(ink.size)==(1254,1254)
for o in list(sc.objects): o.hide_render=True
X,Y,Z=V((1,0,0)),V((0,1,0)),V((0,0,1))
I=M.Identity(3)
def R(a,axis='Z'):return M.Rotation(a,3,axis)
# Размеры и исходные локальные координаты GunMount сохраняются, под них подогнаны тумбы.
specs={
    'OpenBoat':(17,7.4,'bb7b26',-4.95,2.17),
    'RIB':(20,8.5,'247778',-5.7,2.05),
    'Launch':(22,9,'637844',-6.8,2.69),
    'Cutter':(26,10.6,'29476a',-8.25,3.21),
    'Patrol':(32,11.8,'bd562b',-10.65,3.38)}
fleet,models={},{}
# Образцы существующих UV-островов для новых деталей. Отсчёт в пикселях от верхнего левого угла.
swatches={'rub':(688,256,713,315),'wood':(383,542,704,574),'oak':(384,646,703,677),'cream':(842,261,894,316),
    'iron':(649,255,680,316),'dark':(1016,552,1043,582),'paint':(410,197,448,315),
    'rope':(580,232,607,316),'bolt':(842,261,860,281),'plate':(1013,348,1046,380),'pad':(1016,397,1041,424),'skin':(1092,101,1101,104),'ink':(922,73,927,84),'glow':(1093,101,1102,110)}
palette={'wood':'af662b','oak':'cf8c42','cream':'ead6ae','iron':'363843','dark':'242329','bolt':'aa8a6c',
         'rope':'bd8849','glow':'ffc14d','glass':'63828a','rub':'484549','plate':'474749','pad':'262633','rust':'926640'}
def paint_atlas():
    # Перекрашиваем пигмент на атласе L3, сохраняя светотень, сколы, дерево, ржавчину и затирку швов.
    pix=np.empty(1254*1254*4,np.float32)
    ink.pixels.foreach_get(pix)
    rgb=pix.reshape((1254,1254,4))[:,:,:3]
    r,g,b=rgb.transpose(2,0,1)
    chroma=r-b
    a=np.clip((.37*chroma-(g-b))/.033,0,1)*np.clip((chroma-.063)/.085,0,1)
    target=np.array(list(bytes.fromhex(tint)),np.float32)/255
    fresh=(r-b)[:,:,None]*target/.49+b[:,:,None]*.44
    rgb[:]=np.clip(rgb*(1-a[:,:,None])+fresh*a[:,:,None],0,1)
    # На красной краске просветы светлые, на наших бортах часть сколов теряется.
    # Возвращаем протёртые кромки по градиенту яркости исходной краски на досках.
    timber=rgb[::-1][684:878,382:710]
    patina=np.random.default_rng(433)
    for line in (0,44,96,150,192):
        for _ in range(34):
            a=int(patina.integers(0,320))
            w=int(patina.integers(2,13))
            y=max(0,min(193,line+int(patina.integers(-4,5))))
            t=timber[y,a:a+w]
            t[:]=t*.48+np.array((.81,.49,.23))*.52
    im=bpy.data.images.new(name,1254,1254,alpha=False)
    im.pixels.foreach_set(pix)
    im.filepath_raw=str(out/(name+'.png'))
    im.file_format='PNG'
    im.save()
    im.pack()
    m=bpy.data.materials['CombatBoat_Painted_L3'].copy()
    m.name=name+'_Timber'
    next(n for n in m.node_tree.nodes if n.type=='TEX_IMAGE').image=im
    return m

def add(v,faces,uv,smooth=(),group='Hull'):
    verts,polys,coords,soft=groups.setdefault(group,([],[],[],[]))
    i=len(verts)
    soft.extend(len(polys)+j for j in smooth)
    verts.extend(v)
    polys.extend([[i+j for j in f] for f in faces])
    coords.extend(uv)

def use(o,fn=lambda p:p,group='Hull'):
    mesh=o.data
    xyz=[fn(o.matrix_world@v.co) for v in mesh.vertices]
    uv=[q for u in mesh.uv_layers.active.data for q in u.uv] if mesh.uv_layers.active else [0.]*(2*len(mesh.loops))
    add(xyz,[p.vertices[:] for p in mesh.polygons],uv,[p.index for p in mesh.polygons if p.use_smooth],group)
    return xyz

def proxy(p,size,c,r=I,n=0,g='Hull'):
    if not preview:
        material='Wood' if c in ('wood','oak','layer','paint','rope','cream') else ('Glass' if c=='glass' else 'Metal')
        d['parts'].append([g,palette[c],n,*p,*size,*[v for row in r for v in row],material])

def box(p,size,c,r=I,bv=.045,n=0,g='Hull',visual=True):
    p=V(p)
    if visual:proxy(p,size,c,r,n,g)
    bm=bmesh.new()
    if n:bmesh.ops.create_cone(bm,cap_ends=True,segments=n,radius1=.5,radius2=.5,depth=1)
    else:bmesh.ops.create_cube(bm,size=1)
    bm.transform(M.Diagonal(V(size)).to_4x4())
    if bv:
        edges=[e for e in bm.edges if not n or abs(e.verts[0].co.z-e.verts[1].co.z)<.001]
        bmesh.ops.bevel(bm,geom=edges,offset=min(bv,min(size)*.24),segments=1,affect='EDGES')
    bm.normal_update()
    bm.verts.index_update()
    verts=[p+r@v.co for v in bm.verts]
    faces,uv=[],[]
    x,y,a,b=swatches[c]
    for f in bm.faces:
        faces.append([v.index for v in f.verts])
        j,k=sorted(range(3),key=lambda j: abs(f.normal[j]))[:2]
        if size[j]<size[k]:j,k=k,j
        if n and abs(f.normal.z)>.9:j,k=0,1
        for v in f.verts:
            uv.extend(((x+(a-x)*(.5+v.co[j]/size[j]))/1254,1-(y+(b-y)*(.5-v.co[k]/size[k]))/1254))
    add(verts,faces,uv,group=g)
    bm.free()

def tube(a,b,r,c='iron',n=8,bv=0,g='Hull',render=True):
    a,b=V(a),V(b)
    rot=(b-a).to_track_quat('Z','Y').to_matrix()
    dims=(2*r,2*r,(b-a).length)
    if render: box((a+b)*.5,dims,c,rot,bv,n,g)
    else: proxy((a+b)*.5,dims,c,rot,n,g)
def beam(a,b,w,h,c='iron',bv=.03,render=True):
    a,b=V(a),V(b)
    rot=(b-a).to_track_quat('X','Z').to_matrix()
    dims=((b-a).length+.02,w,h)
    if render: box((a+b)*.5,dims,c,rot,bv)
    else: proxy((a+b)*.5,dims,c,rot)
def coll(key,p,size,angle=0):
    d['collision'].append([key,*p,*size,angle])
def bounds(v):
    pts=np.array(v)
    lo,hi=pts.min(0),pts.max(0)
    return (lo+hi)*.5,hi-lo


# Шпангоуты и полушироты из PirateCombatBoats_v1/build/01_build.py.
yn=[0,.035,.10,.20,.34,.50,.70,.86,1]
ws=[.025,.33,.62,.85,.98,1,1,.97,.91]
tops=[3.05,3,2.85,2.65,2.52,2.50,2.54,2.60,2.72]
def width(y):
    return float(np.interp(y,ys,ws))*B*.5
def wrap(p):
    return V((p.x*B/11,p.y*L/28,p.z))
def hull():
    for o in source:
        if o['group'] in ('Hull','Deck','Hardware','Armor','Fenders'):
            if 'SideRope' in o.name:
                use(o,lambda p:wrap(p)+V((.25 if p.x>0 else -.25,0,-.44*abs(sin(pi*p.y/(4 if p.y<0 else 10.9))))))
            elif 'PlankJoint' in o.name:
                def seam(p):
                    h=min((.34,1.13,1.92),key=lambda a:abs(a-p.z))
                    return wrap(p)+V((.012 if p.x>0 else -.012,0,(p.z-h)*1.12))
                use(o,seam)
            else: use(o,wrap)
        if 'Gunwale' in o.name and 'Inner' not in o.name and 'Join' not in o.name:
            use(o,lambda p:wrap(p)+V((.081 if p.x>0 else -.081,0,-.72)))
    # Дополняем бронепояс на самом форштевне. В наборе L3 пластины начинаются на втором шпангоуте.
    for s in (-1,1):
        for j,(a,b) in enumerate(zip(ys,ys[1:])):
            wa,wb=width(a),width(b)
            za,zb=tops[j],tops[j+1]
            u=V((s*wa,a,za))
            v=V((s*wb,b,zb))
            gap=v-u
            coll('Side'+str(s)+'_'+str(j),(s*(wa+wb)*.5,(a+b)*.5,2.14),(.39,gap.length+.08,(za+zb)*.5-1.11),-atan2(gap.x,gap.y))
            for k in range(4):
                z=-.08+k*.77
                f=.884+k*.032
                beam((s*wa*f,a,z+.36),(s*wb*f,b,z+.36),.29,.738,'paint' if k%2 else 'layer',0,False)
            beam((s*wa*.88,a,-.40),(s*wb*.88,b,-.40),.26,.55,'cream',0,False)
            for dz in (.07,-.56):
                beam(u+Z*dz,v+Z*dz,.39,.33,'iron',0,False)
            beam(u+X*s*.11-Z*.31,v+X*s*.11-Z*.31,.23,.81,'rub',.03,j==0)
            for t in (.11,.89):
                q=u.lerp(v,t)+X*s*.226-Z*.31
                tube(q,q+X*s*.105,.093,'bolt',6,0,render=j==0)
        # Точки подвеса следуют за сечениями корпуса.
        for start,end in ((-4,0),(0,10.9)):
            prev=None
            for k in range(8):
                t=k/7
                y=(start+(end-start)*t)*L/28
                p=V((s*(width(y)+.42),y,float(np.interp(y,ys,tops))-.08-1.11*sin(pi*t)))
                if prev is not None:tube(prev,p,.09,'rope',render=False)
                prev=p
        for yy in (-4*L/28,0,10.9*L/28):
            q=V((s*(width(yy)+.18),yy,float(np.interp(yy,ys,tops))))
            tube(q-X*s*.12-Z*.083,q+X*s*.36-Z*.083,.096,'bolt',6)
        for y in (0,10.9*L/28):
            q=V((s*(width(y)+.42),y,float(np.interp(y,ys,tops))-1.16))
            tube(q+Z*.48,q+Z*1.35-X*s*.20,.065,'rope',render=False)
            tube(q-Z*.72,q+Z*.69,.345,'cream',render=False)
            tube(q-Z*.17,q+Z*.17,.37,'paint',render=False)
    if L>=22:
        for o in source:
            if 'Fender' not in o.name and 'RopeBracket' not in o.name: continue
            if abs(o.matrix_world.translation.y+o.data.vertices[0].co.y)>1:continue
            def extra(p):
                s=1 if p.x>0 else -1
                return V((s*(width(L*.21)+abs(p.x)-5.49),p.y+L*.21,p.z+.05))
            use(o,extra)
        for s in (-1,1):
            q=V((s*(width(L*.21)+.48),L*.21,1.43))
            tube(q+Z*.48,q+Z*1.35-X*s*.20,.065,'rope',render=False)
            tube(q-Z*.72,q+Z*.69,.345,'cream',render=False)
            tube(q-Z*.17,q+Z*.17,.37,'paint',render=False)
    beam((-.25,-L/2,2.71),(.25,-L/2,2.71),.37,.81,'iron')
    proxy((0,L/2-.08,1.04),(B*.91,.32,3.35),'paint')
    proxy((0,L/2,2.79),(B*.93,.37,.38),'iron')
    coll('Transom',(0,L/2-.08,1.55),(B*.91,.38,2.43))
    for j in range(64):
        y=L*(j/64-.5)
        w=min(width(y),width(y+L/64))-.12
        if w>.18:coll('Floor'+str(j),(0,y+L/128,1.22),(2*w,L/64+.035,.5))
    for j in range(28):
        y=L*((j+.5)/28-.5)
        proxy((0,y,1.35),(max(.2,2*width(y)-.46),L/28-.018,.24),'wood' if j%2 else 'oak')

def motor(x):
    coll('Engine'+str(x),(x,L/2+1.25,3.8),(2.6,2.24,2.5))
    def offset(p):return V((p.x+x,p.y-14+L/2,p.z))
    for o in source:
        if o['group'] in ('MotorMount','Motor','Propeller'):use(o,offset)
    y=L/2+1.25
    proxy((x,y,3.81),(2.65,2.36,2.31),'iron')
    proxy((x,y,5.02),(2.08,1.82,.21),'rub')
    proxy((x,y,3.47),(2.69,2.39,.31),'cream')
    proxy((x,y,3.83),(2.69,2.39,.19),'paint')
    proxy((x,y,.85),(.91,1.14,4.36),'iron')
    proxy((x,y-.97,2.2),(1.72,.84,1.6),'iron')
    tube((x,y,-1.34),(x,y+.92,-1.34),.28,render=False)
    d['attrs'].update(MotorPivot=[x,y,2.2],PropPivot=[x,y+.7,-1.4])

def flag(p,h):
    p=V(p)
    tube(p,p+Z*h,.092,'paint',8)
    tube(p+Z*(h-.04),p+Z*(h+.17),.148,'bolt',8)
    for i in range(6):
        def at(j):return p+V((.30*j,.105*sin(j*1.04)+.114*j,h-.66+.038*cos(j*1.13)))
        beam(at(i),at(i+1),.072,1.06,'cream',0)
    tube(p+Z*(h-1.49),p+Z*(h-1.2),.16,'glow',8,.025,'Lantern')

def bench(x,y,w):
    box((x,y,2.36),(w,1.63,.32),'wood',bv=.10)
    for s in [-1,1]:
        box((x+s*(w*.5-.34),y,1.93),(.27,1.33,.94),'iron')
        tube((x+s*(w*.5-.34),y,2.5),(x+s*(w*.5-.34),y,2.55),.102,'bolt',6)

def can(x,y,z=1.48):
    coll('Fuel'+str(x),(x,y,z+.78),(1.07,1.39,1.56))
    box((x,y,z+.78),(1.07,1.39,1.56),'paint',bv=.16)
    box((x,y,z+.36),(1.125,1.43,.14),'iron')
    for s in (-1,1):
        beam((x+.54,y+s*.42,z+.59),(x+.54,y-s*.42,z+1.37),.066,.09,'paint',0)
    tube((x,y+.42,z+1.5),(x,y+.42,z+1.72),.185,'bolt')
    for off in (-.46,.01):box((x,y+off,z+1.64),(.18,.14,.29),'iron',bv=0)
    box((x,y-.22,z+1.81),(.18,.63,.14),'iron',bv=.03)

def cargo(x,y,z=1.48,w=2.2):
    if name!='Cutter':coll('Crate'+str(x),(x,y,z+.77),(w,1.91,1.54))
    box((x,y,z+.77),(w,1.91,1.54),'wood',bv=.09)
    for k in [-1,1]:
        box((x+k*w*.35,y,z+.77),(.18,1.97,1.61),'dark',bv=.03)
        for side in (-1,1):
            box((x,y+side*.96,z+.77+k*.58),(w,.116,.17),'oak',bv=0)
    box((x,y-.987,z+.83),(.36,.1,.38),'bolt')

def pedestal(y,h,i):
    # Основание вписано в носовую палубу, без ствола и сиденья пушки.
    z=h-.21
    if z>1.49:
        tube((0,y,1.45),(0,y,z-.07),1.68,'paint',16,.055)
        tube((0,y,z-.14),(0,y,z),1.74,'wood',16,.035)
        if z>2.2:
            tube((0,y,1.48),(0,y,1.68),1.73,'iron',16,.024)
            for angle in range(8):
                p=V((1.66*cos(angle*pi/4),y+1.66*sin(angle*pi/4),0))
                box(p+Z*((z+1.47)/2),(.13,.25,z-1.54),'iron',R(angle*pi/4),bv=0)
    tube((0,y,z-.015),(0,y,z+.13),1.50,'iron',24,.029)
    tube((0,y,z+.13),(0,y,z+.18),1.24,'pad',24)
    tube((0,y,z+.18),(0,y,h),1.12,'plate',24)
    for j in range(10):
        p=V((0,y,z+.13))+R(j*pi/5)@X*1.362
        tube(p,p+Z*.097,.112,'bolt',6)
    d['mounts'].append([0,y,h])
    coll('Socket'+str(i),(0,y,(h+1.47)*.5),(2.94,2.94,h-1.47))


def helm():
    if name=='OpenBoat':
        bench(0,4.52,6.11)
        d.update(DriverSeat=[1.29,4.52,2.56],GunnerSeat=[-1.29,4.52,2.56])
        d['attrs'].update(WheelPivot=[1.3,5.51,3.11],WheelAxis=[0,1,0],DriverExit=[0,2.18,4])
        tube((0,L/2+.24,3.04),(1.72,6.42,3.19),.17)
        tube((1.72,6.43,3.19),(1.96,5.17,3.12),.154,'dark')
        flag((-2.63,7.88,1.48),4.47)
        can(-1.61,6.89)
        cargo(-2,.07,w=1.79)
        return
    hy={'RIB':1.33,'Launch':1.04,'Cutter':5.34,'Patrol':-2.20}[name]
    hx=1.02 if name!='Cutter' else .34
    roof=name!='RIB'
    wide=1.22 if name=='Patrol' else 1
    def move(p):
        return V((hx+(p.x-.8)*wide,hy+p.y-2,4+(p.z-4)*.53 if p.z>4 and not roof else p.z))
    for o in source:
        key=o.name.split('.')[0][3:]
        if key.startswith('Flag'):continue
        if key.startswith('Canopy') and not roof:continue
        if o['group'] in ('Console','Wheel','Roof','Glass') or key in ('SeatLeg','DriverBack','DriverCushion'):
            use(o,move,'Glass' if o['group']=='Glass' else 'Hull')
    d['attrs'].update(WheelPivot=[hx,hy+.25,4.12],WheelAxis=[0,.84,.54],DriverExit=[hx,hy+4.4,4])
    d['DriverSeat']=[hx,hy+2.10,2.77]
    coll('Console',(hx,hy-.46,3.54 if roof else 3.17),(3.64*wide,1.94,4.12 if roof else 3.38))
    proxy((hx,hy-.54,2.72),(3.46*wide,1.77,2.5),'paint')
    proxy((hx,hy+2.1,2.55),(2.25,2,.38),'paint')
    proxy((hx,hy+3.03,3.55),(2.25,.36,2.35),'paint')
    proxy((hx,hy+2.1,2),(.85,.96,.98),'iron')
    h=2.68 if roof else 1.43
    proxy((hx,hy-.81,4+h/2),(3.71*wide,.11,h+.09),'glass',R(-atan2(.82,h),'X'),0,'Glass')
    for s in (-1,0,1):
        x=hx+s*1.9*wide
        beam((x,hy-1.22,4),(x,hy-.4,4+h),.17,.16,'iron',0,False)
    for y,z in ((hy-1.22,4),(hy-.4,4+h)):proxy((hx,y,z),(3.9*wide,.17,.16),'iron')
    for j in range(10):
        def spoke(a):return V((hx+.77*cos(a),hy+.33+.37*sin(a),4.12-.63*sin(a)))
        tube(spoke(j*pi/5),spoke((j+1)*pi/5),.09,render=False)
    if roof:
        proxy((hx,hy+1.4,7.1),(4.65*wide,5.1,.29),'cream')
        for s in (-1,1):
            x=hx+s*2*wide
            proxy((x,hy+3.3,4.26),(.27,.27,5.52),'paint')
            beam((x,hy-1.2,3.9),(x,hy-.4,6.85),.25,.25,'paint',0,False)
            coll('CabinPost'+str(s),(x,hy+3.30,4.26),(.28,.28,5.52))
        coll('Roof',(hx,hy+1.4,7.1),(4.65*wide,5.1,.28))
        flag((hx+.81,hy+2.1,7.19),2.13)
    else:
        flag((-3.05,8.81,1.48),5.24)
    if name in ('Launch','Cutter'):
        y=hy+5.88
        bench(0,y,B*.78)
        d['GunnerSeat']=[1.51,y,2.56]
        for o in source:
            if 'Toolbox' in o.name:
                p,size=bounds(use(o,lambda q:q+V((.15,y-10.30,.16))))
                proxy(p,size,'paint' if 'Strap' not in o.name else 'iron')
        can(-B*.329,y-1.92)
    else:
        sx,sy=(-2.15,hy+2.07) if name=='RIB' else (-2.67,4.76)
        bench(sx,sy,2.32)
        d['GunnerSeat']=[sx,sy,2.56]
        if name=='RIB':
            cargo(1.43,7.61)
            can(-1.58,7.39)
        else:
            can(-4.17,7.44)
            cargo(3.21,6.16)
            cargo(-3.21,12.76)
    if name=='Patrol':
        for s in [-1,1]:
            x=hx+s*2.52
            for y in (hy-.64,hy+1.4,hy+3.44):tube((x,y,7.23),(x,y,7.88),.068)
            tube((x,hy-.67,7.88),(x,hy+3.47,7.88),.085)
            box((x,hy+1.45,3.19),(.17,4.05,3.46),'paint')
            coll('CabinSide'+str(s),(x,hy+1.45,3.19),(.17,4.05,3.46))
            tube((x,hy-.53,4.98),(x,hy+3.31,4.98),.10)
        tube((hx,hy,7.18),(hx,hy,7.76),.34)
        axis=V((.28,-1,.12)).normalized()
        p=V((hx,hy,8.13))
        tube(p-axis*.65,p+axis*.41,.68,'iron',12,.12)
        tube(p+axis*.39,p+axis*.55,.72,'bolt',12,.035)
        tube(p+axis*.53,p+axis*.60,.59,'cream',12,.015,'Lantern')
        for x in (-3.82,3.82):
            tube((x,11.38,1.48),(x,11.38,3.63),.093)
            tube((x,11.38,3.61),(x,15.78,3.61),.093)
            tube((x,15.78,2.71),(x,15.78,3.63),.093)

def cutter():
    # Грузовая палуба, стрела, блок с крюком и подвешенная ромбическая сеть.
    cargo(-2.82,-3.3)
    cargo(-.39,-3.17)
    cargo(-2.2,-.99)
    can(.43,-1.1)
    coll('Cargo',(-1.76,-2.36,2.28),(4.48,3.82,1.59))
    x=-3.36
    tube((x,1.53,1.48),(x,1.53,2),.72,'iron',10)
    tube((x,1.53,1.94),(x,1.53,6.91),.286,'paint',8)
    for z in (2.18,4.97,6.71):tube((x,1.53,z),(x,1.53,z+.17),.371)
    a=V((x,1.53,4.83))
    b=V((x-.51,-4.18,8.24))
    beam(a,b,.52,.56,'oak')
    tube((x,1.53,6.78),b,.061,'dark',6)
    for p in (a,b):
        tube(p-X*.312,p+X*.312,.326,'iron',10)
        tube(p+X*.31,p+X*.39,.138,'bolt',6)
    tube(b,b-Z*2.1,.056,'rope',6)
    tube(b-Z*2.1,b-Z*2.5,.161,'iron',8)
    tube(b-Z*2.44,b-Z*2.67+Y*.23,.076,'dark',6)
    tube(b-Z*2.67+Y*.23,b-Z*2.40+Y*.38,.076,'dark',6)
    coll('Crane',(x,1.53,4.17),(.63,.63,5.36))
    x=3.81
    for i in range(6):
        def knot(k,j):
            return V((x-.13*sin(j*.7),-3.78+k*.71,4.32+sin(k*.63)*.19-j*.71))
        for j in range(3):
            tube(knot(i,j),knot(i+1,j+1),.056,'rope',5)
            tube(knot(i+1,j),knot(i,j+1),.056,'rope',5)
        tube(knot(i,0),knot(i+1,0),.081,'rope',6)
    for k in (0,6):
        p=knot(k,0)
        tube(p,p-Z*(p.z-1.48),.121,'wood',6)


def finish():
    objs=[]
    total=0
    for group,(verts,faces,uv,smooth) in groups.items():
        key=name+'_'+group
        mesh=bpy.data.meshes.new(key)
        mesh.from_pydata(verts,[],faces)
        mesh.uv_layers.new().data.foreach_set('uv',uv)
        for i in smooth:mesh.polygons[i].use_smooth=True
        mesh.update()
        mesh.materials.append(glass if group=='Glass' else mat)
        o=bpy.data.objects.new(key,mesh)
        sc.collection.objects.link(o)
        o['Group']=group
        objs.append(o)
        total+=len(mesh.loop_triangles)
        if not preview:
            center,size=bounds(verts)
            d['mesh'][key]=[group,*center,*size]
    if not preview:
        d['triangles']=total
        print(name,total,'tris',flush=True)
    return objs

def export():
    bpy.ops.object.select_all(action='DESELECT')
    for o in models[name]:o.select_set(True)
    markers=[]
    for i,p in enumerate(d['mounts']):
        o=bpy.data.objects.new('GunMount'+('2' if i else ''),None)
        sc.collection.objects.link(o)
        o.location=p
        o.rotation_euler.z=0 if i else pi
        o.select_set(True)
        markers.append(o)
    bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),use_selection=True,export_extras=True,
                              export_format='GLB',export_yup=True,export_animations=False)
    for o in markers:bpy.data.objects.remove(o,do_unlink=True)

phase=globals().get('phase','final')
preview=False
glass=next(o for o in source if o['group']=='Glass').data.materials[0]
for name,(L,B,tint,front,h) in specs.items():
    ys=[(t-.5)*L for t in yn]
    palette.update(paint=tint,layer=''.join('%02x'%int(i*.82) for i in bytes.fromhex(tint)))
    d=fleet[name]=dict(parts=[],attrs={},collision=[],length=L,beam=B,mesh={},mounts=[])
    mat=paint_atlas()
    groups={}
    hull()
    for x in ([-1.85,1.85] if name=='Patrol' else [0]):motor(x)
    pedestal(front,h,1)
    if name=='Patrol':pedestal(10.21,2.06,2)
    helm()
    # Носовая бухта лежит вплотную к палубе, вне площадки и прохода.
    if name in ('RIB','Launch','Patrol'):
        cx,cy=B*.227,front+2.71
        for k in range(18):
            def turn(j):
                a=j*pi/4
                return V((cx+(.41+j*.023)*cos(a),cy+(.33+j*.017)*sin(a),1.558))
            tube(turn(k),turn(k+1),.072,'rope',5)
        for s in (-1,1):
            box((s*width(cy),cy,2.86),(.23,.94,.13),'iron',bv=0)
            box((s*width(cy),cy,2.746),(.17,.28,.23),'bolt',bv=0)
    if name=='Cutter':cutter()
    models[name]=finish()
    if phase=='final':
        assert d['triangles']<=19240
        export()
if phase=='final':
    (out/'assembly.json').write_text(json.dumps(fleet),encoding='utf8')
preview=True
exec((Path(__file__).parent/'render.py').read_text(encoding='utf8'))
