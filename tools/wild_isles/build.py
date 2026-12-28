"""Wild islands. The visible Tideglass surface, collision skin and plant anchors share one triangulation."""
import base64, json, math, os, random, sys
from pathlib import Path
import xml.etree.ElementTree as ET
from collections import Counter

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
DEST = Path(sys.argv[1]).resolve()
book = 'pirates.json' if '--pirates' in sys.argv else 'design.json'
designs = json.loads((HERE/book).read_text(encoding="utf-8"))
if '--plans' in sys.argv:
    from plans import plans as designs
KIT = Path(os.environ.get("OCEAN_ROOT", "E:/Projects/RobloxOcean"))
sys.path[:0] = [str(KIT/"tools"), str(KIT/"tools/python_vendor"), str(ROOT/"tools/poison_cove")]
os.chdir(KIT)
import numpy as np
from PIL import Image
from scipy.interpolate import splprep, splev, LinearNDInterpolator
from scipy.spatial import Delaunay
from scipy.ndimage import gaussian_filter as blur, distance_transform_edt
from tide_material import ease
from terrain import albedo, reduce_grid
from unwrap import unfold, sample_grid
import zstandard
import isle_parts as parts

parts.kit.update(json.load(open("assets/canopy9/import.json")))
parts.trunks = json.load(open("assets/canopy9/trunks.json"))
step = 1.5
Z, X = np.mgrid[-132:156.1:step, -144:144.1:step]
if '--plans' in sys.argv:
    Z,X=np.mgrid[-216:216.1:step,-216:216.1:step]
originX,originZ=X.min(),Z.min()
def idx(x,z):
    return round((z-originZ)/step), round((x-originX)/step)


warp = np.sin(.15*X+.09*Z)+.42*np.cos(.21*Z-.06*X)+.21*np.cos(.33*X-.18*Z)

def bank(x,z,w,b,a=0):
    c,s = math.cos(a),math.sin(a)
    r = np.hypot(((X-x)*c+(Z-z)*s)/w, ((Z-z)*c-(X-x)*s)/b)
    return ease(1.13,.70,r+.046*warp)

def relief(spec):
    key = spec['key']
    shore = spec['shore']
    coast = np.array(splev(np.linspace(0,1,680),splprep(np.array(shore).T,s=2,per=True)[0])).T
    inside = np.zeros_like(X,dtype=bool)
    for (x,z),(u,v) in zip(coast,coast[1:]):
        if z!=v:
            inside ^= ((Z>z)!=(Z>v)) & (X < (u-x)*(Z-z)/(v-z)+x)
    d = blur((distance_transform_edt(~inside)-distance_transform_edt(inside))*step,1.08)+.48*warp
    gardens = np.maximum.reduce([bank(*a) for a in spec['reefs']])
    bed = -.83*d + ease(4,12,d)*warp*.56
    ledge = -12.9-3*ease(20,35,d)+1.4*warp + 1.2*np.sin(.18*X-.23*Z)
    bed += ease(6,17,d)*(ledge-bed)
    bed = np.maximum(-58,bed-44*ease(16,39,d-14*gardens))
    h = np.where(d>0,bed,6.6*ease(0,14,-d)+.35*warp*ease(0,10,-d))
    def cap(x,z,w,b,a,peak):
        f = bank(x,z,w,b,a)*ease(-.25,-8,d)
        h[:]+=f*np.maximum(0,peak+.46*warp-h)
    if 'caps' in spec:
        if spec.get('saddle'):
            h -= ease(0,7,-d)*ease(19,3,abs(X-21))*3.6
        if spec.get('tail'):
            # Lower only the dry crest. Deep water must stay deep behind the sand spit.
            h -= np.maximum(h,0)*.71*ease(30,90,Z)
        for group in spec['caps']: cap(*group)
        # Preserve the local tier of the treeline, including the raised lookout.
        pads=[(x,z,6.1,max(5.95,h[idx(x,z)])) for _,x,z,*_ in spec['trees']]
    elif key=='Sisters':
        # The old grassy core shelters a much younger finger of sand.
        h = np.where(d>0,bed, (2.65+3.46*ease(14,-7,X))*ease(0,10+4*ease(17,-6,X),-d))
        h += ease(3,8,-d)*.19*warp
        cap(-25,-10,12,10,.21,10.6)
        cap(-32,-7,7,9,.2,8.35)
        cap(-16,-11,11,7,-.12,8.2)
        h += ease(12,2,abs(X+3))*ease(7,14,Z)*ease(23,19,Z)*(.41*(16-Z)-h)
        pads=[(-27,1,6.2,6.15),(-16,-6,6.85,7.4)]
    elif key=='Breach':
        # A flooded basin inside two arms of unequal height. Keep a swim channel between them.
        pool = bank(0,4,28,29,-.06)*ease(-1,6,d)
        h += pool*(-13.8-2.1*np.cos(.21*X)+1.3*warp-h)
        for a in [(-50,-13,13,16,.22,29),(-50,-26,9,13,.44,18),(-48,3,11,10,.2,19),
                  (-34,-35,16,11,-.53,15),(-15,-39,8,7,.1,12),(21,-36,16,9,.22,14.4),
                  (48,-18,11,17,-.55,20),(51,3,10,9,.22,11),(-39,34,11,10,.12,9.3)]: cap(*a)
        pads=[(-38,33,6.3,9.1),(-47,12,7,9.4),(-45,-23,6,19.5),(-26,-34,6.3,12.4),
              (2,-38,6.6,6.72),(26,-33,7,12.9),(45,-13,7.3,19.5),(47,7,6.7,8),(35,28,6,6.15)]
        h += ease(14,6,abs(X-1))*ease(-27,-20,Z)*ease(-3,-10,Z)*(.51*(-15-Z)-h)
    else:
        # Relict shorelines. Offset their edge masks so the slopes do not run in parallel.
        lower = ease(20,5,Z-.11*X+1.8*warp)*ease(27,8,X)*ease(-93,-74,X)
        upper = ease(-2,-22,Z+.15*X+1.7*warp)*ease(2,-24,X)*ease(-92,-66,X)
        h += (12.7*lower+14.2*upper)*ease(0,12,-d)
        for a in [(-71,-46,17,14,.32,37),(-47,-45,17,18,.38,45.5),(-35,-53,11,10,-.3,39),
                  (-80,0,15,19,-.17,26),(-65,8,11,13,-.31,22),(-49,31,11,9,.24,10.4),
                  (0,-52,19,10,-.5,26.8),(21,-41,18,14,.21,16.9),(51,-26,25,18,.36,20),
                  (70,-16,13,13,.4,13.4),(84,-1,12,14,.18,12.4),(81,38,12,12,.5,10)]: cap(*a)
        pads=[(-79,21,7,9.6),(-64,34,7,6.8),(-74,13,6.6,12.4),(-75,-25,7,26),
              (-50,-7,6.1,19.7),(-32,-6,6.2,19.6),(-37,5,6.4,19),(-55,2,6.4,18.3),
              (-22,-45,7.2,32.6),(-10,26,6.4,6.7),(31,-15,6.9,8),(41,-34,7.5,18.7),
              (59,-28,6.8,20),(52,-19,7.1,19.8),(85,0,6.6,12.3),(86,15,6.7,7.7),
              (87,39,7,9.3),(74,36,6.2,8.97)]
        h += ease(20,6,abs(X-5))*ease(24,33,Z)*ease(46,41,Z)*(.50*(38-Z)-h)
        # Diagonal saddle, then a soft second rise towards the western lookout.
        ramp=ease(19,5,abs(X-(20+.09*Z)))*ease(23,11,Z)*ease(-42,-30,Z)
        h += ramp*(6.55+12.7*ease(11,-24,Z)-h)
        ramp=ease(16,6,abs(Z+34))*ease(25,15,X)*ease(-65,-50,X)
        h += ramp*(19.25+14.15*ease(5,-35,X)-h)
    for x,z,w,level in pads:
        h+=ease(w,2.1,np.hypot(X-x,Z-z))*(level-h)
    def shelf(route,heights,w,b):
        # Use the nearest point of each continuous ledge. No trail in the material.
        dist,grade=np.full_like(X,1.e5),np.zeros_like(X)
        for (x,z),(u,v),start,end in zip(route,route[1:],heights,heights[1:]):
            dx,dz=u-x,v-z
            t=np.clip(((X-x)*dx+(Z-z)*dz)/(dx**2+dz**2),0,1)
            r=np.hypot(X-x-dx*t,Z-z-dz*t)
            grade=np.where(r<dist,start+t*(end-start),grade)
            dist=np.minimum(dist,r)
        h[:]+=ease(b,w,dist+.22*warp)*(grade+warp*.18-h)
    if key=='Breach':
        shelf(spec['route'][1:],[5.3,6.1,6.8,7.7,6.6,6.2,6.1,6.4,6.3,5.8,5.25,4.35,4.4,4.9],2.65,7)
    if key=='Sisters':
        shelf(spec['extras'][0][2:],[5.9,5.6,6.8,7.35],2.1,4.6)
    if key=='Highwater':
        shelf(spec['extras'][0],[7.35,6.6,6.6,7.7,8.0,7.55],3,7.9)
        shelf(spec['extras'][1][-3:],[6.8,7.4,6.2],2.4,5.6)
    if 'pads' in spec:
        for pad in spec['pads']:
            x,y,z=pad['center']
            w,b=pad['size']
            edge=np.hypot(np.maximum(abs(X-x)-w/2,0),np.maximum(abs(Z-z)-b/2,0))
            h+=ease(13+1.6*warp,2.4,edge)*(y-h)
        for _,a,b,*_ in spec['trees']:
            h+=ease(6,2.6,np.hypot(X-a,Z-b))*(max(6,h[idx(a,b)])-h)
        for a,b,w,r,angle,peak in spec['cover']:
            h+=bank(a,b,w,r,angle)*np.maximum(0,peak+warp*.45-h)
        for p in spec['links']+spec['approaches']:
            shelf(p['path'],p['levels'],5.2,9.3)
        h+=ease(12,0,216-np.maximum(abs(X),abs(Z)))*(-58-h)
    elif 'posts' in spec:
        for path,level in zip(spec['posts'].values(),spec.get('guardY',[6.5,6.75])):
            shelf(path+path[:1],[level]*(len(path)+1),3.7,8.1)
        for path,levels in zip(spec['extras'],spec.get('extraLevels',[])):
            shelf(path,levels,3.8,9.3)
        shelf(spec['route'],spec['levels'],4.1,10.3)
    if 'site' in spec and 'pads' not in spec:
        cx,floor,cz=spec['site']
        edge=np.maximum(abs(X-cx)-40,abs(Z-cz)-33)
        # Keep the work floor level. Blend into existing rock without a square berm.
        h += ease(16+1.6*warp,5,edge)*(floor-h)
        # The outer edge of the ocean field must stay below the caustics pass.
        border=np.minimum(144-abs(X),144-abs(Z-12))
        h += ease(12,0,border)*(-58-h)
    return blur(h,.84), gardens

def make(spec):
    key=spec['key']
    out=DEST/key
    out.mkdir(parents=True,exist_ok=True)
    spec['id']=key+'Isle_SCENE'
    h,gardens=relief(spec)
    dz,dx=np.gradient(h,step)
    n=np.stack([-dx,np.ones_like(h),-dz],axis=2)
    n/=np.linalg.norm(n,axis=2,keepdims=True)
    # Patrol loops include the return leg. Reserve their clearance in the plant pass.
    for path in spec.get('posts',{}).values():
        spec['extras'].append(path+path[:1])
    routes=[spec['route'],*spec['extras']]
    walk=np.vstack([np.linspace(a,b,72) for route in routes for a,b in zip(route,route[1:])])
    pins=[(x,z) for _,x,z,*_ in spec['trees']]+[tuple(a) for route in routes for a in route]
    if key=='Breach':
        # Continue the beach under the water so the first step out of the lagoon is shallow.
        pins += [(x,z) for x in (-3,1,5) for z in (-12,-15,-18)]
    site=spec.get('site')
    if site:
        cx,floor,cz=site
        # Boundary pins keep the triangulation on the level pad, even at its corners.
        for x in range(-42,43,7):
            for z in range(-35,36,7):
                if abs(x)==42 or abs(z)==35: pins.append((cx+x,cz+z))
    for pad in spec.get('pads',[]):
        x,y,z=pad['center']
        w,b=pad['size']
        for u in (-1,1):
            pins.extend((x+u*(w/2+1.5),v) for v in np.linspace(z-b/2-1.5,z+b/2+1.5,15))
            pins.extend((v,z+u*(b/2+1.5)) for v in np.linspace(x-w/2-1.5,x+w/2+1.5,15))
    for p in spec.get('approaches',[])+spec.get('links',[]):
        for a,b in zip(p['path'],p['path'][1:]):
            for x,z in np.linspace(a,b,1+math.ceil(math.dist(a,b)/3)):
                pins.append((x,z))
    pins.extend((p[0],p[1]) for p in spec.get('cover',[]))
    ids=np.unique(reduce_grid(spec['samples'],X,Z,h,n,idx,pins,h>-1)[0])
    points=np.stack([X,h,Z],axis=2).reshape(-1,3)[ids]
    grid=Delaunay(points[:,[0,2]])
    if 'pads' in spec:
        from grade import smooth
        smooth(grid,points,walk,spec['pads'])
        # Цвет, маска глубины и оценка площади следуют финальным высотам.
        h=LinearNDInterpolator(grid,points[:,1])(X,Z)
        dz,dx=np.gradient(h,step)
        n=np.stack([-dx,np.ones_like(h),-dz],axis=2)
        n/=np.linalg.norm(n,axis=2,keepdims=True)
    if site and 'pads' not in spec:
        on_pad=(abs(points[:,0]-cx)<44)&(abs(points[:,2]-cz)<37)
        points[on_pad,1]=floor
    faces=grid.simplices[:,[0,2,1]]
    def unit(v): return v/np.linalg.norm(v)
    def surface(x,z):
        i=int(grid.find_simplex([x,z]))
        assert i>=0
        uv=grid.transform[i,:2] @ (np.array([x,z])-grid.transform[i,2])
        tri=points[grid.simplices[i]]
        a,b,c=tri
        return float(np.r_[uv,1-uv.sum()]@tri[:,1]),unit(np.cross(c-a,b-a))
    def clear(x,z,r):
        for pad in spec.get('pads',[]):
            a,_,b=pad['center']
            if abs(x-a)<pad['size'][0]/2+r and abs(z-b)<pad['size'][1]/2+r: return False
        if site and abs(x-cx)<40+r and abs(z-cz)<33+r: return False
        return np.min((walk[:,0]-x)**2+(walk[:,1]-z)**2)>r*r
    slopes = np.degrees(np.arccos([surface(*w)[1][1] for w in walk]))
    surfaceH = np.array([surface(*w)[0] for w in walk])
    area=int(np.sum(h>0)*step**2)
    print(key,'area',area,'slope',round(max(slopes),1),'near',walk[np.argmax(slopes)].round(1),'low',round(min(surfaceH),1),'heights',[round(surface(*p)[0],1) for p in routes[0]])
    for route in routes:
        steep=[(a,b,round(v,1)) for a,b in zip(route,route[1:]) if (v:=max(np.degrees(np.arccos(surface(*p)[1][1])) for p in np.linspace(a,b,34)))>38]
        if steep: print('steep segments',steep)
    if site and 'pads' not in spec:
        clearance=np.array([[cx+dx,cz+dz] for dx in range(-40,41) for dz in range(-33,34)])
        tri=points[grid.simplices[grid.find_simplex(clearance)]]
        assert abs(tri[:,:,1]-floor).max()<.01, 'yard slopes at boundary'
    if '--layout' in sys.argv: return
    assert spec['area'][0]<area<spec['area'][1] and max(slopes)<39 and min(surfaceH)>-.45
    xml=ET.Element('roblox',version='4')
    folders = {k:parts.new(xml,'Folder',k)[0] for k in ('Ground','Shore','Rocks','Vegetation','Interior','Surfaces')}
    parts.part(folders['Surfaces'],'Datum',np.zeros(3),[.1]*3)
    reef=parts.new(folders['Vegetation'],'Folder','Reef')[0]
    rng=random.Random(spec['seed'])
    rnd=rng.uniform
    placements=[]
    plant=parts.planter(surface,np.zeros(3),folders['Vegetation'],reef,folders['Interior'],placements,[],rnd)
    def near(x,z,rows,r):
        return any((x-a)**2+(z-b)**2<r*r for a,b in rows)
    def support(x,z,r):
        y,_=surface(x,z)
        return max(abs(y-surface(x+r*math.cos(a),z+r*math.sin(a))[0]) for a in np.arange(8)*math.pi/4)
    roots=[]
    for kind,a,b,s,yaw in spec['trees']:
        ok=[]
        for i in range(-7,8):
            for j in range(-7,8):
                x,z=a+i+.13,b+j-.072
                if site and abs(x-cx)<49 and abs(z-cz)<42: continue
                if not clear(x,z,3.8) or near(x,z,roots,8): continue
                y,v=surface(x,z)
                if y<5.4 or v[1]<.94: continue
                dev=support(x,z,1.04*s)
                if dev<.279: ok.append((i*i+j*j+dev*5,x,z,dev))
        if not ok and 'pads' in spec:
            print('no root',kind,a,b)
            continue
        assert ok,(key,kind,a,b)
        _,x,z,dev=min(ok)
        roots.append((x,z))
        plant(kind,x,z,s,yaw,.24)
    for a,b,s in spec['stones']:
        candidates=[]
        for x in range(a-4,a+5):
            for z in range(b-4,b+5):
                if not clear(x,z,4*s+1.6) or near(x,z,roots,6):continue
                y,v=surface(x,z)
                if y>4.6 and v[1]>.935 and support(x,z,1.64)<.67:
                    candidates.append((math.hypot(x-a,z-b),x,z))
        if candidates:
            _,x,z=min(candidates)
            plant('Stone',x,z,s,sink=.53)
            roots.append((x,z))
    tree_roots=list(roots)
    # Keep a bright rim of low foliage at the foot of the major outcrops.
    roots += spec.get('thickets') or {'Sisters':[(-22,-12)],'Breach':[(-40,-18),(-12,-34),(43,-4),(-47,22)],
              'Highwater':[(-58,-42),(-34,-37),(-68,-11),(-54,20),(11,-45),(37,-2),(72,9),(-21,6),(-9,-12),(5,-1),(27,12),(-40,30),(-34,-21),(23,-39)]}[key]
    stems=roots.copy()
    for i,(a,b) in enumerate(roots):
        for j in range(47 if key!='Highwater' else 56):
            theta=rnd(0,math.tau)
            r=rnd(1.7,6.6) if j<9 else rnd(2.15,10.6)
            x,z=a+math.cos(theta)*r,b+math.sin(theta)*r
            if near(x,z,stems,2.38) or not clear(x,z,4.35 if j<9 else 2.85):continue
            y,v=surface(x,z)
            if y<5.12 or v[1]<(.87 if j<9 else .81): continue
            if len(spec['trees'])<=i<len(tree_roots) and r<3.6: continue
            kind=rng.choice(['Shrub','Broad']) if j<9 else rng.choice(['Grass','Tuft','Grass','Tuft','Flower'])
            if kind=='Broad' and (v[1]<.94 or support(x,z,.65)>.36):kind='Shrub'
            s=rnd(.62,1.05) if j<9 else rnd(.55,1.03)
            yaw=theta+rnd(-.36,.36)
            plant(kind,x,z,s,yaw,.18)
            if kind=='Flower':plant('Rosette',x,z,s,yaw,.18)
            stems.append((x,z))
    marine=[]
    def navigable(x,z):
        if 'channel' in spec:
            a,r,start=spec['channel']
            return abs(x-a)<r and z>start
        if key=='Breach':return abs(x)<9 and z>-6
        if key=='Highwater':return abs(x-4)<16 and z>27
        return abs(x+3)<12 and z>12
    pools=np.argwhere((h<-8)&(h>-24)&(n[...,1]>.82)&(gardens>.37))
    for i in range(175):
        j,k=rng.choice(pools)
        a,b=X[j,k],Z[j,k]
        ang=rnd(0,math.tau)
        colour=rng.choice(['Turquoise','Citron','Orchid','Acropora'])
        high=rng.choice(['SeaFan','Sponge','Blue'])
        for j in range(13):
            u=(j-6)*1.69
            v=2.2*math.sin(.31*u)+rnd(-4.3,4.3)
            x,z=a+u*math.cos(ang)-v*math.sin(ang),b+u*math.sin(ang)+v*math.cos(ang)
            if navigable(x,z) or near(x,z,marine,3.21):continue
            y,normal=surface(x,z)
            if not (-28<y<-6 and normal[1]>.83):continue
            if i%4==0 and y<-13 and normal[1]>.91 and sum(p[0]=='CanopyKelp' for p in placements)<spec['kelp']:
                kind='CanopyKelp'
            elif j%5<2:kind=colour
            else:kind=rng.choice([high,high,'Ribbon','SurfGrass','KelpBed','Meadow'])
            if kind not in parts.banks and normal[1]<.88: continue
            height=12.25 if kind=='CanopyKelp' else parts.kit[kind]['size'][1]
            s=min(rnd(.77,1.29),(-y-2.25)/height)
            if s<.7:continue
            yaw=rnd(0,math.tau)
            plant(kind,x,z,s,yaw,.13)
            if kind=='CanopyKelp':plant('KelpStem',x,z,s,yaw,.13)
            marine.append((x,z))
            if len(marine)>=spec['marine']:break
        if len(marine)>=spec['marine']:break
    for obj in xml.findall('.//Item[@class="MeshPart"]'):
        for el in obj.findall('Item[@class="IntValue"]'):obj.remove(el)
    counts=Counter(p[0] for p in placements)
    print('plants',len(placements),'groups',len(roots),'reef',len(marine),'kelp',counts['CanopyKelp'],'rocks',counts['Stone'])
    assert counts['CanopyKelp']>=2
    if '--plants' in sys.argv:return
    (out/'anchors.json').write_text(json.dumps(placements))
    x,z=spec['spot']
    spec['mannequin']=[x,surface(x,z)[0],z]
    markers={}
    for post,path in spec.get('posts',{}).items():
        for i,(px,pz) in enumerate(path):
            py=surface(px,pz)[0]
            assert py>3.5,(key,post,i,py)
            markers['Pt_'+post+('_Way'+str(i) if i else '')]=[px,py,pz]
    if markers: spec['markers']=markers
    if site:
        # All dimensions relative to the centre of an 80 x 66 work yard. Local +Z faces the entrance.
        loops={'Intake':[(-34,-17),(-29,-6),(-29,17),(-35,25)],
               'Dispatch':[(28,16),(34,22),(17,28),(10,17)],
               'Work':[(-19,-26),(0,-26),(19,-26),(20,-30),(0,-30),(-20,-30)]}
        spec['stations']={role:[[cx+dx,floor,cz+dz] for dx,dz in loop] for role,loop in loops.items()}
    if 'pads' in spec:
        import survey
        survey.finish(spec,surface,roots[:len(tree_roots)],placements,X,Z,h,clear)
    spec['dry']=area
    spec['maxSlope']=round(float(max(slopes)),2)
    spec['walkPoints']=len(walk)
    spec['bounds']=[int(np.max(np.abs(X[h>0]))*2+3),int(np.max(np.abs(Z[h>0]))*2+3)]
    (out/'spec.json').write_text(json.dumps(spec,ensure_ascii=False),encoding='utf8')
    (out/'props.json').write_text('[]')

    def collision(i,tri):
        # Two right wedges below the visible plane, exactly sharing the longest edge.
        x,y,z = tri.mean(0)
        cliff = n[idx(x,z)][1]<.76 and y>-.7
        parent = folders['Shore' if y<0 else 'Rocks' if cliff else 'Ground']
        mat = 800 if cliff else 1296 if y<4.2 else 1280
        rgb = {800:0xB8AF9E,1296:0xEED5A7,1280:0x69A848}[mat]
        a,b,c = np.roll(tri,-np.argmax(np.linalg.norm(tri-np.roll(tri,-1,0),axis=1)),axis=0)
        axis = unit(b-a)
        foot = a+axis*((c-a)@axis)
        up = unit(c-foot)
        for j,end in enumerate((a,b)):
            length = np.linalg.norm(foot-end)
            if length<.001: continue
            back = unit(foot-end)
            right = np.cross(up,back)
            center = (end+c)*.5-right*np.sign(right[1])*.35
            shape = [.7,np.linalg.norm(c-foot),length]
            el = parts.part(parent,f'CoveFace{i:04d}{j}',center,shape,np.stack([right,up,back],1),True)
            el.set('class','WedgePart')
            p = el.find('Properties')
            p.remove(p.find('token[@name="shape"]'))
            p.find('float[@name="Transparency"]').text='0'
            parts.prop(p,'token','Material',mat)
            parts.prop(p,'Color3uint8','Color3uint8',0xFF000000+rgb)
    for i,f in enumerate(faces): collision(i,points[f])
    ET.ElementTree(xml).write(out/'landscape.rbxmx',encoding='utf-8')
    if '--draft' in sys.argv:
        np.savez(out/'ground.npz',points=points,faces=faces,depth=blur(h,2.9))
        return
    uv = unfold(points,grid.simplices)
    world = sample_grid(points,grid.simplices,uv,1024)
    rgb = albedo(world,placements,X,Z,h,n,step,np.zeros_like(h))
    # Intertidal rock darkens above the splash line, old terraces retain mineral bands.
    wx,wy,wz=world.transpose(2,0,1)
    band=wy+.24*np.sin(.39*wx+.25*wz)+.17*np.sin(.72*wz-.17*wx)
    dark=.14*ease(2.35,3.8,band)*ease(5.5,4.2,band)
    if key=='Highwater':
        stone=(rgb[...,0].astype(float)+8>rgb[...,1])
        dark+=.10*stone*(np.exp(-((band-13)/1.1)**2)+np.exp(-((band-27)/1.5)**2))
    shallow=ease(-48,-34,wy)[...,None]
    rgb=np.clip(rgb*(1-dark[...,None])*shallow+np.array([49,72,81])*(1-shallow),0,255).astype('uint8')
    Image.fromarray(rgb).save(out/'Lightkeep.png')
    np.savez(out/'ground.npz',points=points,faces=faces,uv=uv,depth=blur(h,2.9))
    atlas = ROOT/'src/ReplicatedStorage'/(key+'Atlas')
    atlas.mkdir(exist_ok=True)
    pixels = np.dstack(((rgb//4)*4+2,np.full(rgb.shape[:2],255,dtype='uint8')))
    encoded = base64.b64encode(zstandard.ZstdCompressor(14).compress(pixels.tobytes())).decode()
    count = math.ceil(len(encoded)/145000)
    # The number of bands changes when the terrain is resampled.
    for f in atlas.glob('Band[0-9][0-9].lua'):
        if int(f.stem[4:]) > count and f.read_bytes().startswith(b'return "'):
            f.unlink()
    for i in range(count):
        (atlas/f'Band{i+1:02}.lua').write_text('return "'+encoded[i*145000:(i+1)*145000]+'"\n')
    def row(nums): return '{'+','.join(f'{v:.7g}' for v in nums)+'}'
    center = (points.min(0)+points.max(0))/2
    cols = rgb[tuple(np.clip(uv[:,::-1]*1024,0,1023).astype(int).T)]
    rows = [row([*p,*norm,*col,*coord]) for p,norm,col,coord in zip(points,n.reshape(-1,3)[ids],cols,uv)]
    (atlas/'Geometry.lua').write_text('-- Generated with tools/wild_isles/build.py\nreturn {bands='+str(count)+',center='+row(center)+',vertices={\n'+',\n'.join(rows)+'},faces={\n'+',\n'.join(row(t+1) for t in faces)+'}}\n')
    print('Baked bytes',len(encoded),'bands',count)

if '--plans' in sys.argv:
    DEST.mkdir(parents=True,exist_ok=True)
    (DEST/'plans.json').write_text(json.dumps([s['key'] for s in designs]))
for design in designs:
    if not any(p['key'] in sys.argv for p in designs) or design['key'] in sys.argv:
        make(design)
