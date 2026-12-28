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
# Длина, ширина, палуба, высота борта, полушироты, полоса, руль, ось места на баке.
specs={
 'OpenBoat':(17,7.4,1.06,2.14,[.055,.43,.70,.87,.96,1,1,.98,.93],'234569',4.35,-4.95),
 'RIB':(20,8.5,1.14,2.02,[.14,.55,.79,.94,.99,1,1,1,.98],'853831',4,-5.7),
 'Launch':(22,9,1.45,2.66,[.05,.41,.65,.82,.95,1,1,.98,.92],'2d5368',4.25,-6.8),
 'Cutter':(26,10.6,1.65,3.18,[.08,.46,.74,.91,.98,1,1,.99,.97],'546952',1.68,-8.25),
 'Patrol':(32,11.8,1.85,3.35,[.04,.37,.60,.79,.93,.99,1,.99,.94],'213e5c',2,-10.65)}
colors=dict(ink='1e2935',metal='7d8b94',steel='b8c2c6',rubber='303a40',cream='f5f2e7',white='e2e7e5',
 wood='aa7245',plank='ca9564',dark='524339',glass='244555',rope='dbc49b',red='d74d29',deck='959fa1',
 skin='e5ad6b',shade='62727a',paint='284154')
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
    if g not in ('Scale','Preview'): d['parts'].append([g,colors[c],n,*p,*size,*[v for row in r for v in row]])
    if proxy: return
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


# Обшивка непрерывная. Вариант без загрузки MeshId повторяет эти же шпангоуты деталями.
def face(points,c):
    verts,faces,uv=groups.setdefault('Hull',([],[],[]))
    faces.append(list(range(len(verts),len(verts)+len(points))))
    verts.extend([V(p) for p in points])
    k=list(colors).index(c)
    for u,v in [(0,0),(1,0),(1,1),(0,1)][:len(points)]: uv.extend(((k%4+.08+.84*u)/4,(k//4+.08+.84*v)/4))

def width(t):
    i=min(7,int(t*8))
    return (w[i]+(w[i+1]-w[i])*(8*t-i))*B*.5

def hull():
    global proxy
    rib=name=='RIB'
    path=[]
    for i in range(9):
        t=i/8
        path.append((width(t)*(.79 if rib else 1),L*(t-.5),H+(1.15 if L>=22 else .68)*max(0,1-t*2.35)**2))
    path+=[(-x,y,z) for x,y,z in reversed(path)]
    def section(x,y,z):
        bow=max(0,-y*2/L)**4
        def at(f,h,inset=0): return V((x*f,y+inset*bow,h))
        return [at(.49,-1.34,2),at(.83,-.4,1.5),at(.91,.18,1.05),at(.965,z*.57,.48),
                at(.984,z*.73,.27),at(1,z-.18,.04),at(1.012,z-.12),at(1.012,z+.04),at(.99,z+.11),
                V((.905*x,y*.981,z+.11)),V((.895*x,y*.98,z)),V((.86*x,y*.98+.44*bow,D-.02))]
    for i,((x,y,z),(xx,yy,zz)) in enumerate(zip(path,path[1:]+path[:1])):
        a,b=section(x,y,z),section(xx,yy,zz)
        paint=['ink','shade','white','paint','white','rubber','ink','rubber','cream','white','white']
        for j,c in enumerate(paint):
            face([a[j],b[j],b[j+1],a[j+1]],c)
        v=V((xx-x,yy-y,0))
        mid=(V((x,y,z))+V((xx,yy,zz)))*.5
        d['collision'].append(['Side'+str(i),mid.x,mid.y,(D+mid.z)/2,v.length+.1,.44,mid.z-D+.21,atan2(v.y,v.x)])
        proxy=True
        for left,right,c in [(0,2,'shade'),(2,3,'white'),(3,4,'paint'),(4,5,'white'),(5,8,'ink'),(8,10,'cream')]:
            beam((a[left]+a[right])*.5,(b[left]+b[right])*.5,.34 if left!=8 else .49,
                 max(.13,a[right].z-a[left].z+.03),c,bv=0)
        proxy=False
        # На переходе между открытой палубой и баком закрываем торцы обшивки.
        if i in (2,14):
            s=1 if i==2 else -1
            u=width(.375)*(.79 if rib else 1)
            box((s*u*.848,-L*.125*.98,(D+fore)*.5),(.22,.15,fore-D),'cream')
        if i==17:
            box((0,y+.04,z-.07),(max(.21,abs(x)*2),.2,.19),'ink')
        if rib and i!=8:
            u=V((x*1.17,y,z-.32));v=V((xx*1.17,yy,zz-.32))
            axis=(v-u).normalized()
            tube(u-axis*.11,v+axis*.11,.91,'shade',n=12,bv=.06)
            if i not in (0,16,17):
                tube(u-axis*.1,u+axis*.1,.945,'rubber',n=12)
            if i<8 or 8<i<17:
                side=X*(1 if x>0 else -1)
                beam(u+side*.9,v+side*.9,.12,.27,'paint',bv=.03)
                if i in (3,5,11,13):
                    tube(u+Z*.83,v+Z*.83,.067,'rope',n=6)
    for i in range(8):
        x,y,_=path[i]
        xx,yy,_=path[i+1]
        for z,f,c in [(D,.88,'plank' if name=='OpenBoat' else 'deck'),(-1.34,.49,'shade')]:
            if z==D and i<3: continue
            ya,yb=(y*.98,yy*.98) if z==D else (y+2*max(0,-y*2/L)**4,yy+2*max(0,-yy*2/L)**4)
            pts=[(-x*f,ya,z),(x*f,ya,z),(xx*f,yb,z),(-xx*f,yb,z)]
            face(pts if z==D else pts[::-1],c)
        if i<3:
            face([(-x*.89,y*.98,fore),(x*.89,y*.98,fore),(xx*.89,yy*.98,fore),(-xx*.89,yy*.98,fore)],'white')
    x,y,_=path[3]
    face([(-x*.88,y*.98,D),(-x*.89,y*.98,fore),(x*.89,y*.98,fore),(x*.88,y*.98,D)],'cream')
    proxy=True
    for j in range(28):
        t=(j+.5)/28
        height=fore if t<.375 else D
        box((0,(t-.5)*L,height-.21),(width(t)*(1.43 if rib else 1.8),L/28+.01,.42),'white' if t<.375 else ('wood' if name=='OpenBoat' else 'deck'))
    proxy=False
    for j in range(1,64):
        t=(j+.5)/64
        d['collision'].append(['Floor'+str(j),0,(t-.5)*L,D-.25,width(t)*(1.47 if rib else 1.81),L/64+.035,.5,0])
    d['collision'].append(['Foredeck',0,-L*.295,(fore+D)/2,B*.56,L*.31,fore-D,0])
    if name=='OpenBoat':
        for i in range(11):
            box((0,-1.5+i*.88,D+.018),(width(.5+(-1.5+i*.88)/L)*1.67,.84,.05),'wood' if i%2 else 'plank',bv=.01)
    if rib:
        for side in [-1,1]:
            x=side*width(1)*.92
            tube((x,L/2-.2,H-.32),(x,L/2+.92,H-.32),.86,'shade')
            tube((x,L/2+.9,H-.32),(x,L/2+1.14,H-.32),.71,'rubber')
            beam((x,L/2+.8,H),(x*.59,L/2,H-.1),.31,.32,'ink')

def mount(y,height,idx):
    # Один и тот же фланец диаметром 3 на всех судах. Верх фланца — плоскость крепления.
    p=V((0,y,height))
    tube(p-Z*.04,p+Z*.12,1.5,'metal',n=24)
    tube(p+Z*.12,p+Z*.18,1.29,'ink',n=24)
    tube(p+Z*.18,p+Z*.21,1.11,'steel',n=24)
    for i in range(10):
        v=p+R(i*pi/5)@X*1.375
        tube(v+Z*.12,v+Z*.19,.085,'steel',n=6,bv=.012)
    d['mounts'].append(list(p+Z*.21))
    d['collision'].append(['Socket'+str(idx),0,y,height+.09,2.8,2.8,.22,0])

def motor(x):
    y=L/2+.77
    box((x,y-.52,H-.46),(1.54,1.16,1.37),'metal',bv=.15)
    box((x,y,H+.19),(1.88,1.8,2.22),'ink',bv=.38)
    box((x,y+.01,H+.02),(1.92,1.83,.19),'steel',bv=.055)
    box((x,y+.58,H+.69),(1.39,.71,.52),'rubber',bv=.14)
    box((x,y,-.55),(.8,1.09,2.51),'rubber',bv=.2)
    tube((x,y-.7,-1.54),(x,y+.79,-1.54),.31,'metal')
    for j in range(3):
        q=R(j*2*pi/3,'Y')
        box(V((x,y+.59,-1.54))+q@Z*.55,(.4,.15,.92),'steel',q@R(.35),bv=.09)

def buoy(x,y,z):
    o=V((x,y,z))
    for j in range(16):
        a,b=j*pi/8,(j+1)*pi/8
        tube(o+V((0,sin(a),cos(a)))*.9,o+V((0,sin(b),cos(b)))*.9,.215,
             'cream' if j%4==0 else 'red',n=7,bv=0)

def railing(s):
    prev=None
    for j,t in enumerate([.14,.21,.29,.39,.5]):
        h=H+max(0,1-t*2.35)**2*1.15
        foot=V((s*width(t)*.96,L*(t-.5),h))
        top=foot+Z*(.65 if name=='Launch' else .79)
        tube(foot,top,.062,'steel',n=7,bv=0)
        if prev: tube(prev,top,.078,'steel',n=7,bv=0)
        prev=top

def fittings():
    if name in ('OpenBoat','RIB','Patrol'):
        for x in ([-1.28,1.28] if name=='Patrol' else [0]): motor(x)
    else:
        box((0,L/2+.29,.48),(B*.64,.91,.24),'wood')
        for s in [-1,1]:
            beam((s*B*.21,L/2,-.4),(s*B*.21,L/2+.61,.48),.17,.13,'steel')
    for s in [-1,1]:
        if L>=22: railing(s)
        for t in [.25,.9]:
            y=L*(t-.5)
            x=width(t)*s*(.92 if name!='RIB' else .7)
            z=H+.19+max(0,1-t*2.35)**2*(1.15 if L>=22 else .68)
            box((x,y,z),(.23,.48,.21),'metal')
            box((x,y,z+.13),(.23,.96,.15),'steel')
        if L>=22:
            for t in ([.43,.79] if L<30 else [.48,.73,.89]):
                y=L*(t-.5)
                p=V(((width(t)+.34)*s,y,H-.94))
                tube(p+Z*1.04-X*s*.41,p+Z*.66,.057,'rope',n=6,bv=0)
                tube(p-Z*.74,p+Z*.71,.305,'cream',bv=.12)
                for k in [-1,1]: tube(p+Z*k*.55,p+Z*k*.69,.315,'ink')
    if name=='Launch':
        box((0,8.83,D+.62),(5.9,1.67,1.27),'white',bv=.12)
        box((0,8.83,D+1.33),(5.98,1.77,.25),'rubber',bv=.1)
    # Бухта на баке, кнехт и канистра на корме.
    for j in range(12):
        v=V((B*.205,mountY+1.57,fore+.083))
        tube(v+R(j*pi/6)@X*.49,v+R((j+1)*pi/6)@X*.49,.087,'rope',n=6,bv=0)
    if name not in ('Patrol','Launch'):
        x,y=-B*.246,L/2-(.98 if L==17 else 1.42)
        box((x,y,D+.68),(1.17,1.53,1.36),'red',bv=.16)
        box((x,y,D+1.42),(.3,.81,.19),'ink')
        tube((x,y+.53,D+1.33),(x,y+.53,D+1.52),.17,'rubber')
    if name!='RIB' and name!='Patrol' and L>=22: buoy(B*.5+.22,L*.285,H-.48)
    if name=='RIB': buoy(-1.17,1.94,D+1.53)
    if name=='Patrol': buoy(3.83,3.6,D+1.54)

def flag(x,y,z,h):
    tube((x,y,z),(x,y,z+h),.081,'metal',n=8)
    for i in range(4):
        def at(j): return (x+.13*sin(j*1.35),y+.63*j,z+h-.87+sin(j)*.09)
        beam(at(i),at(i+1),.067,1.48,'cream',bv=.012)

def console():
    for s,key in [(-1,'GunnerSeat'),(1,'DriverSeat')]:
        x=s*1.22
        d[key]=[x,helm,D+1.23]
        tube((x,helm,D),(x,helm,D+1.08),.19,'metal')
        box((x,helm,D+1.07),(2.14,1.72,.35),'dark' if L==17 else 'rubber',bv=.14)
        if L>17: box((x,helm+.77,D+1.83),(2.11,.34,1.65),'rubber',R(-.12,'X'),bv=.15)
    y=helm-2.25
    d['attrs'].update(MotorPivot=[0,L/2,H],PropPivot=[0,L/2+.8,-1.54],WheelPivot=[1.22,y+.56,D+2.28],WheelAxis=[0,1,0],DriverExit=[0,helm+1.75,D+3])
    if L==17:
        for dy in [-.5,helm,6.34]:
            box((0,dy,D+1.03),(5.93,1.16,.19),'plank')
            for x in [-2.64,2.64]: box((x,dy,D+.52),(.23,1.13,1.04),'wood')
        beam((0,L/2-.23,H),(1.24,helm+1.2,D+1.6),.2,.22,'ink')
        flag(-2.87,6.87,H,4.27)
        return
    box((.39,y,D+1.04),(3.1,1.08,2.14),'white',bv=.19)
    box((.39,y,D+2.15),(3.23,1.24,.23),'ink')
    for j in range(9):
        def rim(q): return (1.22+sin(q)*.63,y+.8,D+2.34+cos(q)*.63)
        a=j*2*pi/9
        tube(rim(a),rim(a+2*pi/9),.073,'rubber',n=6,bv=0)
        if j%3==0: tube((1.22,y+.8,D+2.34),rim(a),.044,'steel',n=6,bv=0)
    tube((1.22,y+.4,D+2.34),(1.22,y+.94,D+2.34),.135,'metal')
    if L==20:
        box((.39,y-.32,D+2.98),(3.06,.12,1.62),'glass',R(-.22,'X'))
        for x in [-1.22,2.0]:
            beam((x,y-.53,D+2.19),(x,y-.14,D+3.89),.11,.13,'steel')
        box((.39,y-.14,D+3.89),(3.33,.16,.12),'steel')
        for s in [-1,1]:
            tube((s*2.35,7.63,D),(s*2.35,7.63,5.55),.102,'metal')
            tube((s*2.35,8.94,D),(s*2.35,7.63,5.12),.093,'metal')
        tube((-2.35,7.63,5.55),(2.35,7.63,5.55),.12,'metal')
        flag(-1.84,7.63,5.55,2.38)
        return
    # Скос ветрового стекла. Канал между сиденьями и проход за ними остаются свободны.
    wide=3.62 if L==32 else 3.09
    front=y-1.42
    back=helm+2.01
    low=D+2.4
    roof=D+(4.36 if L==22 else 5.79)
    slope=.21
    rise=roof-low-.22
    shift=rise*.21
    box((0,front+.18,D+1.21),(wide*2,.47,2.42),'white',bv=.15)
    d['collision'].append(['Console',0,front+.27,(D+roof)/2,wide*2,.49,roof-D,0])
    for s in [-1,1]:
        box((s*wide*.5,front+shift*.5,low+rise*.5),(wide-.15,.19,rise*1.023),'glass',R(-slope,'X'))
        tube((s*wide*.49,front-.13,low+.1),(s*wide*.28,front+shift*.55-.16,low+rise*.59),.047,'rubber',n=6,bv=0)
        tube((s*wide*.28,front+shift*.3-.16,low+rise*.36),(s*wide*.28,front+shift*.88-.16,low+rise*.88),.058,'rubber',n=6,bv=0)
    for x in [-wide,0,wide]:
        box((x,front+shift*.5,low+rise*.5),(.19,.28,rise*1.05),'cream',R(-slope,'X'))
    box((0,front+shift,roof-.18),(2*wide+.21,.32,.21),'white')
    for s in [-1,1]:
        x=s*wide
        span=back-front
        length=span if L>22 else 2.92
        box((x,front+length*.5,D+1.18),(.26,length,2.39),'white')
        box((x,front+(length+shift)*.5,low+rise*.5),(.163,length-shift,rise),'glass')
        for t in ([shift,length*.57,length] if L>22 else [shift,length]):
            box((x,front+t,low+rise*.5),(.29,.215,rise+.14),'white')
        box((x,front+(length+shift)*.5,roof-.18),(.28,length-shift+.25,.22),'white')
        d['collision'].append(['CabinSide'+str(s),x,front+length/2,(D+roof)/2,.23,length,roof-D,0])
        if L==22:
            box((x*.97,front-1.25,D+.88),(.19,2.61,1.84),'white')
            tube((x,front-1.37,D+1),(x+s*.21,front-1.37,D+1),.46,'ink',n=12)
            tube((x+s*.21,front-1.37,D+1),(x+s*.24,front-1.37,D+1),.32,'glass')
        else:
            box((x*.69,back,(D+roof)*.5),(wide*.62,.24,roof-D),'white')
            box((x*.69,back+.13,roof-1.48),(wide*.47,.11,1.92),'glass')
    if L==22:
        box((0,front-1.31,D+1.85),(wide*2,2.79,.24),'cream',bv=.11)
        box((0,front-2.59,D+.9),(wide*1.97,.2,1.82),'white')
        box((0,front-1.4,D+2.04),(2.25,1.53,.22),'metal')
        d['collision'].append(['Cuddy',0,front-1.35,D+.94,wide*2,2.75,1.88,0])
        flag(-3.52,L/2-1.18,H,4.69)
    else:
        mid=(front+back)*.5
        box((0,mid,roof-.13),(2*wide+.66,span+.56,.29),'ink')
        box((0,mid,roof+.1),(2*wide+.92,span+.86,.35),'cream',bv=.14)
        d['collision'].append(['Roof',0,mid,roof,2*wide+.8,span+.6,.53,0])
        if L==32:
            box((0,back,D+2.67),(2.83,.24,5.43),'metal')
            box((0,back+.16,D+3.83),(2.15,.12,2.22),'glass')
            box((.98,back+.32,D+1.79),(.16,.18,.61),'steel')
            d['collision'].append(['Rear',0,back,D+2.7,wide*2,.23,5.42,0])
            for s in [-1,1]:
                beam((s*1.27,mid+.67,roof+.23),(s*.36,mid+1.37,roof+3.56),.23,.25,'metal')
                tube((s*2.65,mid+1.12,roof+.2),(s*2.92,mid+1.57,roof+4.42),.052,'ink',n=6)
            box((0,mid+1.4,roof+3.58),(2.35,1.39,.24),'metal')
            tube((0,mid+1.4,roof+3.62),(0,mid+1.4,roof+4.32),.58,'cream',n=12)
            box((0,mid+1.4,roof+4.44),(5.09,.61,.47),'white',bv=.12)
            tube((0,mid-.91,roof+.13),(0,mid-.91,roof+1.04),1.08,'white',n=16,bv=.19)
            flag(-2.87,back,roof,5.25)
        else:
            flag(-2.2,back,roof,3.55)
            tube((1.73,mid,roof+.11),(1.73,mid,roof+2.43),.34,'rubber')
            tube((1.73,mid,roof+2.39),(1.73,mid+.77,roof+2.68),.35,'ink')
            for s in [-1,1]:
                tube((s*2.88,6.6,6.53),(s*2.92,10.48,7.63),.117,'metal')
                tube((s*2.88,6.6,4.05),(s*2.92,10.48,7.63),.056,'steel')
                tube((s*2.92,10.48,7.63),(s*2.92,10.48,5.26),.05,'rope')
                tube((s*2.92,10.48,5.26),(s*2.92,10.48,4.88),.17,'metal')
            for x in [-2.93,2.93]:
                tube((x,6.6,D),(x,6.6,6.59),.119,'metal')
                tube((x,7.78,D),(x,6.6,6.19),.084,'steel')

            tube((-2.93,6.6,6.59),(2.93,6.6,6.59),.12,'steel')
            for x in [-1.4,1.4]:
                box((x,10.01,D+.72),(2.71,2.31,1.44),'wood')
                for t in [-.81,.81]: box((x+t,10.01,D+.72),(.15,2.37,1.5),'dark')
    for x in [-wide,wide]:
        tube((x,front+shift,roof-.05),(x,front+shift,roof+.33),.17,'cream','Lantern')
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
        if group not in ('Scale','Preview'): d['mesh'][key]=[group,*((xyz.min(0)+xyz.max(0))/2),*(xyz.max(0)-xyz.min(0))]
    print(name,total,'triangles',flush=True)
    assert total<=14000
    return objects


proxy=False
for name,(L,B,D,H,w,paint,helm,mountY) in specs.items():
    fore=H-.18
    colors['paint']=paint
    groups={}
    d=fleet[name]=dict(parts=[],attrs={},collision=[],length=L,beam=B,mesh={},mounts=[])
    mat=atlas(name)
    hull()
    mount(mountY,fore,1)
    if name=='Patrol': mount(10.21,D,2)
    console()
    fittings()
    if L<22:
        tube((0,-L/2,fore-.05),(0,-L/2,H+.71),.12,'metal')
        tube((0,-L/2,H+.66),(0,-L/2,H+.98),.16,'cream','Lantern')
    objects=models[name]=finish()
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects: o.select_set(True)
    markers=[]
    for i,p in enumerate(d['mounts']):
        o=bpy.data.objects.new('GunMount'+('2' if i else ''),None)
        sc.collection.objects.link(o)
        o.location=p
        o.rotation_euler.z=0 if i else pi
        o.select_set(True)
        markers.append(o)
    bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),use_selection=True,export_extras=True)
    for o in markers: bpy.data.objects.remove(o,do_unlink=True)
(out/'assembly.json').write_text(json.dumps(fleet),encoding='utf8')
groups={}
for x in [-.5,.5]:
    box((x,0,1),(1,1,2),'ink',g='Scale')
    box((x*3,0,3),(1,1,2),'skin',g='Scale')
box((0,0,3),(2,1,2),'paint',g='Scale')
for x in [-.22,.22]: box((x,-.55,4.7),(.1,.07,.19),'ink',g='Scale')
tube((0,0,4),(0,0,5.16),.6,'skin','Scale',12)
name='R6'
models[name]=finish()
exec((Path(__file__).parent/'render.py').read_text(encoding='utf8'))
