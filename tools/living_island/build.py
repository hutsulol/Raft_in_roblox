"""Локальная сборка Двух клыков из исходных экспортов."""
import json, math, shutil, struct, sys
from pathlib import Path
from xml.etree import ElementTree as ET
import numpy as np

R=Path('E:/Roblox-output')
F=R/'Astra-night-20261227/wt/72-island-plans/out/Fangs'
E=R/'IslandHouses_v2/exports'
O=Path('assets_out/island')
T=Path('assets_out/tmp')
for path in [O/'upload',T,O/'stills']:path.mkdir(exist_ok=True,parents=True)
ids=json.loads(Path(sys.argv[1]).read_text('utf8')) if len(sys.argv)>1 else {}
manifest,actors,static,walls={},{},[],[]
scene=ET.parse(F/'FangsIsle_SCENE.rbxmx').getroot()[0]
prop=lambda i:i.find('Properties')
name=lambda i:prop(i).findtext('string[@name="Name"]')
def field(i,kind,k,v=None):
    e=ET.SubElement(prop(i),kind,name=k)
    if v is not None:e.text=str(v)
    return e

def item(parent,kind,key):
    i=ET.SubElement(parent,'Item',{'class':kind})
    ET.SubElement(i,'Properties')
    field(i,'string','Name',key)
    return i

def vec(e,v):
    for k,n in zip('X Y Z R00 R01 R02 R10 R11 R12 R20 R21 R22'.split(),v):
        ET.SubElement(e,k).text=str(round(float(n),6))

def asset(key):
    p=O/'upload'/key
    if key in ids:
        assert str(ids[key]).isdigit() and int(ids[key])>0,key
    else:manifest[key]=dict(key=key,file='upload/'+key,size=p.stat().st_size)
    return 'rbxassetid://'+str(ids.get(key,0))

def part(parent,key,p,size,yaw=0,mesh=None,tex=None,solid=False,color=None,pitch=0,kind='Part'):
    i=item(parent,'MeshPart' if mesh else kind,key)
    c,s=math.cos(yaw),math.sin(yaw)
    a,b=math.cos(pitch),math.sin(pitch)
    vec(field(i,'CoordinateFrame','CFrame'),[*p,c,s*b,s*a,0,a,-b,-s,c*b,c*a])
    vec(field(i,'Vector3','size'),size)
    for k,v in dict(Anchored=True,CanQuery=solid,CanCollide=solid,CanTouch=kind=='TrussPart',CastShadow=bool(mesh or color)).items():
        field(i,'bool',k,str(v).lower())
    field(i,'Color3uint8','Color3uint8',int(color or 'ffffff',16))
    if mesh:
        vec(field(i,'Vector3','InitialSize'),size)
        for k,v in [('MeshContent',mesh),('TextureContent',tex)]:
            if v:ET.SubElement(field(i,'Content',k),'uri').text=v
        field(i,'token','CollisionFidelity',3 if solid else 2)
        field(i,'bool','DoubleSided','true')
    elif not color:field(i,'float','Transparency',1)
    if color:static.append([key,p,size,yaw,color,pitch])
    if solid and not mesh and p[1]+size[1]/2>8.5:walls.append([*p,*size,yaw])
    return i

prop(scene).find('string').text='FangsAlive'
for group in list(scene.findall('Item')):
    if name(group) in ('Ground','Shore','Rocks'):scene.remove(group)
veg=next(g for g in scene.findall('Item') if name(g)=='Vegetation')
for j,o in enumerate(list(veg.findall('Item'))):
    if name(o) in ('Grass','Tuft','Rosette','Flower','Shrub','Broad'):
        if j%4:veg.remove(o)
        for a in list(o.findall('Item')):
            if a.get('class')=='Attachment':o.remove(a)
for sub in veg.findall('Item'):
    if name(sub)=='Reef':veg.remove(sub)
ground=item(scene,'Folder','LivingGround')
sites=item(scene,'Folder','Sites')
people=item(scene,'Folder','Cast')
props=item(scene,'Folder','Harbour')
g=np.load(F/'ground.npz')
pts,faces,uv=g['points'],g['faces'],g['uv']
shutil.copyfile(F/'Lightkeep.png',O/'upload/Fangs.png')

# Отдельные секции для вогнутого рельефа. Один меш на файл, центр в начале координат.
def glb(key,v,t,f,texture_key='Fangs.png'):
    buffers=[np.asarray(z,dtype=d).tobytes() for z,d in [(v,'<f4'),(t,'<f4'),(f,'<u2')]]
    buf=b''.join(buffers)
    doc={'asset':{'version':'2.0'},'scene':0,'scenes':[{'nodes':[0]}],'nodes':[{'mesh':0,'name':key}],
         'meshes':[{'name':key,'primitives':[{'attributes':{'POSITION':0,'TEXCOORD_0':1},'indices':2}]}],
         'accessors':[dict(bufferView=0,componentType=5126,count=len(v),type='VEC3',min=v.min(0).tolist(),max=v.max(0).tolist()),
                      dict(bufferView=1,componentType=5126,count=len(v),type='VEC2'),
                      dict(bufferView=2,componentType=5123,count=f.size,type='SCALAR')],
         'bufferViews':[dict(buffer=0,byteOffset=sum(map(len,buffers[:i])),byteLength=len(b)) for i,b in enumerate(buffers)],
         'buffers':[{'byteLength':len(buf)}]}
    h=json.dumps(doc).encode()
    h+=b' '*(-len(h)%4)
    buf+=b'\0'*(-len(buf)%4)
    (O/'upload'/(key+'.glb')).write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(h)+len(buf),len(h),b'JSON')+h+struct.pack('<I4s',len(buf),b'BIN\0')+buf)
    uri=asset(key+'.glb')
    if key+'.glb' in manifest:
        manifest[key+'.glb'].update(part=key,texture=texture_key)
    return uri

centers=pts[faces].mean(1)
tiles=np.floor(centers[:,0]/55)+100*np.floor(centers[:,2]/55)
for j,tile in enumerate(np.unique(tiles)):
    idx,remap=np.unique(faces[tiles==tile],return_inverse=True)
    v=pts[idx]
    mid=(v.max(0)+v.min(0))*.5
    k='Coast%03d'%j
    part(ground,k,mid,np.maximum(.05,np.ptp(v,axis=0)),0,glb(k,v-mid,uv[idx],remap),asset('Fangs.png'),True)

for prefix,title,ox,oy,oz in [('Den','Den_Shanty',5,17,-120),('Pit','Biz_quarry_L0',0,8,-14)]:
    folder=item(sites,'Folder',title)
    d=json.loads((E/(title+'.json')).read_text('utf8'))
    raw=(E/(title+'.glb')).read_bytes()
    end=20+struct.unpack_from('<I',raw,12)[0]
    doc=json.loads(raw[20:end])
    def data(i,n,dtype):
        acc=doc['accessors'][i]
        buf=doc['bufferViews'][acc['bufferView']]
        return np.frombuffer(raw,dtype=dtype,count=n*acc['count'],offset=end+8+buf.get('byteOffset',0)+acc.get('byteOffset',0)).reshape(-1,n)
    for node in doc['nodes']:
        k=node['name']
        prim=doc['meshes'][node['mesh']]['primitives'][0]
        v=data(prim['attributes']['POSITION'],3,'<f4')+np.array(node.get('translation',[0,0,0]))
        t=data(prim['attributes']['TEXCOORD_0'],2,'<f4')
        f=data(prim['indices'],1,'<u2' if doc['accessors'][prim['indices']]['componentType']==5123 else '<u4')
        mid=(v.max(0)+v.min(0))*.5
        texture=E/d['meshTexture'][k]
        shutil.copyfile(texture,O/'upload'/texture.name)
        key=prefix+'_'+k
        part(folder,key,[ox-mid[0],oy+mid[1],oz-mid[2]],np.maximum(.05,np.ptp(v,axis=0)),math.pi,
             glb(key,v-mid,t,f,texture.name),asset(texture.name))
    for j,c in enumerate(d['colliders']):
        x,y,z=c['p']
        if min(c['size'])>0:part(folder,'Hull'+str(j),[ox-x,oy+y,oz-z],c['size'],-math.radians(c['yawDegrees']),solid=True)
    for j,(x,y,z) in enumerate(d['lights']):
        anchor=part(folder,'Embers' if j==7 else 'Lamp',[ox-x,oy+y,oz-z],[.1]*3)
        light=item(anchor,'PointLight','Lantern')
        field(light,'float','Range',16)
        field(light,'float','Brightness',1.6)
        for k,val in zip('RGB',[1,.64,.27]):
            if k=='R':rgb=field(light,'Color3','Color')
            ET.SubElement(rgb,k).text=str(val)
        if j==7:
            smoke=item(anchor,'Smoke','Smoke')
            for k,v in [('Size',3),('Opacity',.25),('RiseVelocity',4)]:field(smoke,'float',k,v)
    for j,m in enumerate(d.get('loot',[])):
        x,y,z=m['p']
        part(folder,m['kind']+str(j),[ox-x,oy+y,oz-z],[.1]*3)
for x,z,w,h in [(29.3,6.5,1.5,15),(-29.3,4.5,1.5,19),(-7,13.6,46,.8),(26,13.6,8,.8)]:
    part(sites,'Palisade',[5-x,20.3,-120-z],[w,6.6,h],solid=True)
part(sites,'Stairs',[9.5,19.94,-106.3],[4.8,.3,9.06],pitch=math.atan2(6.2,6.6),solid=True)
part(sites,'Ladder',[-18.6,23,-106.3],[2,14,2],kind='TrussPart',solid=True)
walls.extend([[9.5,19.9,-106.3,5,6.2,7,0],[14.6,18,-99.4,4,2,4,0]])
def box(k,p,size,color,solid=True,pitch=0):
    part(props,k,p,size,color=color,solid=solid,pitch=pitch)
box('Face',[20.5,9.7,-15.25],[3.6,3.4,2.8],'a5a4a1')
box('Seam',[20.3,10.84,-14.02],[2.5,.32,.49],'d6b784',False)
for j in range(16):
    z=47+j*1.52
    box('Pier',[-4,1.95,z],[8,.38,1.48],['b77543','cb8d50','cc965b'][j%3])
    if j%5==0:
        for x in [-7.6,-.4]:
            box('Bollard',[x,-1,z],[.62,8.8,.62],'724632')
            box('Rope',[x,2.78,z],[.72,.45,.72],'ebbc70',False)
for x in [-8,-3]:box('Arsenal',[x,18.65,-100],[.35,3.3,.4],'674331')
for y in [17.4,19.4]:box('Rail',[-5.5,y,-100],[5.3,.4,.42],'a06a3e')
for x in [-7,-6,-5,-4]:
    box('Stock',[x,18.1,-99.6],[.26,1.8,.44],'7e4420',False,-.13)
    box('Barrel',[x,19.7,-99.8],[.16,1.8,.16],'344257',False,-.13)
for x in [26,35]:box('Post',[x,10.8,4],[.3,5.6,.3],'864826')
box('Line',[30.5,13,4],[9,.09,.09],'e7c288',False)
for j,col in enumerate(['dc5534','eee3b1','16959c','ffd162']):
    box('Laundry',[27.4+j*2,11.86,4],[1.68,2.4,.09],col,False,.04*j)
# Смещения визуальных частей от суставов тех же экспортов, что MarineModels.
marines,civilians,stars=[R/k/'upload' for k in ('PirateMarines_v5_shoulders','PirateCivilians_v1','StarCrew_v1')]
roster=['Marine_Rifleman_1','Marine_Corporal_2','Marine_Private_1','Marine_Private_3','Marine_Sergeant_2','Marine_Officer_1','Crew_mechanic','Crew_loader','Crew_mechanic','Crew_loader','Crew_S1_1']
starts=[(-18.6,30,-101.4),(2,17,-88),(-8,17,-85),(17,17,-85),(13,8,2),(5,17,-99),(20,8,-11),(20,8,-8),(18,8,-6),(0,8,-4),(-7,17,-97)]
for slot,model in enumerate(roster,1):
    base=marines if slot<=6 else stars if slot==11 else civilians
    tag=model.lower().replace('marine_','')
    if base==civilians:tag=tag[5:]
    images=json.loads((base/'images.json').read_text())
    loaded=json.loads((base/'ids.json').read_text())
    def texture(s):return loaded[images[tag+s]+'.img'].split('&')[0]
    folder=item(people,'Folder',str(slot))
    faceset={s:texture('.'+s) for s in ['Idle_0','Angry_0','Happy_0','Tired_0','Scared_0','Sleeping_3','Focused_0','Idle_3'] if tag+'.'+s in images}
    record=actors[str(slot)]=dict(model=model,faces=faceset,parts={})
    for key,q in json.loads((base/'d'/(model+'.json')).read_text()).items():
        if key not in ['FacePlate','Head','Torso','Left Arm','Left Leg','Right Arm','Right Leg']:continue
        joint='Head' if key=='FacePlate' else key
        offset=np.array(q['mid'])-([0,4.5,0] if key=='FacePlate' else q['piv'])
        record['parts'][key]=[joint,*offset]
        part(folder,key,np.array(starts[slot-1])+q['mid'],q['size'],mesh=loaded[q['key']+'.mesh'].split('&')[0],
             tex=texture('.Idle_0' if key=='FacePlate' else '_head' if key=='Head' else '_body'))
    if slot<=6 or slot==11:
        gun=json.loads((stars/'ids.json').read_text())
        for key,q in json.loads((stars/'d/arm_AK.json').read_text()).items():
            if key.startswith('@'):continue
            record['parts'][key]=['Rifle',*q['mid']]
            part(folder,key,np.array(starts[slot-1])+[1,3,-1],q['size'],mesh=gun[q['key']+'.mesh'].split('&')[0],tex=gun['arm_AK.img'].split('&')[0])
    part(people,'Post'+str(slot),starts[slot-1],[.12]*3)
field(item(scene,'StringValue','Costumes'),'string','Value',json.dumps(actors))
for _,cf,size in json.loads((F/'solids.json').read_text()):
    walls.append([*cf[:3],*size,0])

# Высоты с настоящих треугольников, проходимость с запасом на плечи.
Z,X=np.mgrid[-145:69,-100:101]
H=np.full(X.shape,-10.)
for face in pts[faces]:
    a,b,c=face
    v,w=b-a,c-a
    det=v[0]*w[2]-v[2]*w[0]
    if abs(det)<.001:continue
    ix,iz=np.maximum([0,0],np.floor(face.min(0)[[0,2]]+[100,145]).astype(int))
    jx,jz=np.ceil(face.max(0)[[0,2]]+[101,146]).astype(int)
    if min(jx,jz)<0:continue
    sel=np.s_[iz:jz,ix:jx]
    dx,dz=X[sel]-a[0],Z[sel]-a[2]
    u,l=(dx*w[2]-dz*w[0])/det,(dz*v[0]-dx*v[2])/det
    mask=(u>=-1e-5)&(l>=-1e-5)&(u+l<=1.00001)
    H[sel][mask]=(a[1]+u*v[1]+l*w[1])[mask]
H[(abs(X+4)<=4)&(Z>=47)&(Z<=68)]=2.14
block=(H<.55)|(np.hypot(*np.gradient(H))>.79)
for x,y,z,w,h,d,r in walls:
    dx,dz=X-x,Z-z
    ox=np.maximum(0,abs(dx*math.cos(r)-dz*math.sin(r))-w/2)
    oz=np.maximum(0,abs(dx*math.sin(r)+dz*math.cos(r))-d/2)
    block|=(ox**2+oz**2<1.65**2)&(y+h/2>H+.48)&(y-h/2<H+5.6)
nav=dict(rows=[''.join('#' if b else '.' for b in row) for row in block],
         heights=np.round(H*100).astype(int).tolist(),starts=starts)
for k,obj in [('nav',nav),('walls',walls),('actors',actors),('static',static)]:
    (T/(k+'.json')).write_text(json.dumps(obj,separators=(',',':')),'utf8')
navfolder=item(scene,'Folder','Navigation')
data=(T/'nav.json').read_text()
for j,start in enumerate(range(0,len(data),96000),1):
    field(item(navfolder,'StringValue',str(j)),'string','Value',data[start:start+96000])
root=ET.Element('roblox',version='4')
root.append(scene)
for j,i in enumerate(root.iter('Item')):
    if not i.get('referent'):i.set('referent','A'+str(j))
ET.indent(root)
ET.ElementTree(root).write(O/'FangsAlive.rbxmx',encoding='utf-8')
(O/'upload.json').write_text(json.dumps(list(manifest.values()),indent=2),'utf8')
print('instances',len(list(root.iter('Item'))),'uploads',len(manifest))
for x,y,z in starts:print(x,z,H[round(z)+145,round(x)+100],block[round(z)+145,round(x)+100])
