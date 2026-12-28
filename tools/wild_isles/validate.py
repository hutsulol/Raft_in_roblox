"""Check the packed layout against the Tideglass surface without launching Studio."""
from pathlib import Path
import base64, json, os, sys, xml.etree.ElementTree as ET
from collections import Counter
sys.path.insert(0,str(Path(os.getenv('OCEAN_ROOT','E:/Projects/RobloxOcean'))/'tools/python_vendor'))
import numpy as np
import zstandard
from scipy.spatial import Delaunay

root = Path(__file__).resolve().parents[2]
out = Path(sys.argv[1])
spec = json.loads((out/'spec.json').read_text(encoding='utf8'))
key=spec['key']
data = np.load(out/'ground.npz')
pts, faces = data['points'], data['faces']
grid = Delaunay(pts[:,[0,2]])
# A shallow boundary would leave an abrupt bright rectangle in the surrounding ocean.
border=pts[np.unique(grid.convex_hull),1]
assert np.max(border)<-40,(key,'shallow outer edge',np.max(border))
assert set(map(tuple,np.sort(grid.simplices))) == set(map(tuple,np.sort(faces)))
def ground(xz):
    i = grid.find_simplex(xz)
    assert i.min()>=0
    coeff = grid.transform[i]
    uv = np.einsum('ijk,ik->ij',coeff[:,:2],xz-coeff[:,2])
    tri = pts[grid.simplices[i]]
    normals = np.cross(tri[:,2]-tri[:,0],tri[:,1]-tri[:,0])
    normals /= np.linalg.norm(normals,axis=1)[:,None]
    return np.sum(np.c_[uv,1-uv.sum(1)]*tri[:,:,1],axis=1),np.degrees(np.arccos(normals[:,1]))

xml = ET.parse(out/'landscape.rbxmx')
coords, names, submerged = [],[],[]
def vector(o): return np.array([float(i.text) for i in o])
for i in xml.findall('.//Item[@class="MeshPart"]'):
    a = i.find('Properties')
    names.append(a.findtext('string[@name="Name"]'))
    cf = vector(a.find('CoordinateFrame'))
    child = i.find('Item[@class="Attachment"]/Properties')
    assert child.findtext('string[@name="Name"]')=='GroundAnchor'
    coords.append(cf[:3]+cf[3:].reshape((3,3))@vector(child.find('CoordinateFrame'))[:3])
    uris = [u.text for u in i.findall('.//uri')]
    assert len(uris)>=2 and all(u.startswith('rbxassetid://') and u[13:].isdigit() for u in uris)
    submerged.append(names[-1] in {'CanopyKelp','KelpStem','SparseKelp','KelpBed','Ribbon','SurfGrass','Meadow','Blue','Sponge','SeaFan','Turquoise','Citron','Orchid','Acropora'})
coords = np.array(coords)
y, _ = ground(coords[:,[0,2]])
err = float(np.max(np.abs(y-coords[:,1])))
assert err<.005 and np.all(np.where(submerged,y<-6,y>4.5)),err
assert names.count('Stone')<=5
wedges = xml.findall('.//Item[@class="WedgePart"]')
assert len(wedges)==len(faces)*2 and all(i.findtext('Properties/bool[@name="CanCollide"]')=='true' for i in wedges)
path = np.array(spec['route'])
xz = np.vstack([np.linspace(a,b,100) for a,b in zip(path,path[1:])])
for extra in spec['extras']:
    xz=np.vstack([xz]+[np.linspace(a,b,100) for a,b in zip(extra,extra[1:])])
if 'site' in spec:
    sx,sy,sz=spec['site']
    def outside_building(pts):
        delta=np.maximum(0,np.abs(pts-[sx,sz-6])-[23,16])
        assert np.min(np.linalg.norm(delta,axis=1))>1.5,'path crosses footprint'
    # Sample actual triangulated ground, including all four corners, every half stud.
    yard=np.mgrid[-40:40.1:.5,-33:33.1:.5].reshape((2,-1)).T+[sx,sz]
    floor,grade=ground(yard)
    assert np.max(abs(floor-sy))<.001 and grade.max()<.05
    assert np.all((abs(coords[:,0]-sx)>40)|(abs(coords[:,2]-sz)>33))
    outside_building(xz)
    paths=[]
    for role,stations in spec['stations'].items():
        path=np.array(stations)[:,[0,2]]
        samples=np.vstack([np.linspace(a,b,100) for a,b in zip(path,np.roll(path,-1,axis=0))])
        assert np.all(abs(samples-[sx,sz])<[39,32])
        outside_building(samples)
        for previous in paths:
            assert np.min(np.linalg.norm(previous[:,None]-samples[None,:],axis=2))>3
        paths.append(samples)
    xz=np.vstack([xz]+paths)
y,slope = ground(xz)
assert slope.max()<40 and y.min()>-.3,(slope.max(),y.min())
for tag,route in spec.get('posts',{}).items():
    assert len(route)>=3
    for i,(a,b) in enumerate(zip(route,route[1:]+route[:1])):
        pt = spec['markers']['Pt_'+tag+('_Way'+str(i) if i else '')]
        leg_y,grade = ground(np.linspace(a,b,100))
        assert np.allclose(pt,[a[0],leg_y[0],a[1]]) and leg_y.min()>3.5,(tag,pt,leg_y.min())
        assert np.linalg.norm(np.subtract(a,b))<25 and max(grade)<32,(tag,a,b,max(grade))
solids = json.loads((out/'solids.json').read_text())
# Sample a 2.6 stud wide avatar at the feet, hips, chest and head against each oriented box.
hit = []
for k,frame,size in solids:
    cf = np.array(frame)
    if 'site' in spec:
        half=abs(cf[3:].reshape((3,3)))@(np.array(size)*.5)
        assert abs(cf[0]-sx)>40+half[0] or abs(cf[2]-sz)>33+half[2],(key,k,'in yard')
    for h in (.65,2.4,3.8,5.1):
        p = (np.c_[xz[:,0],y+h,xz[:,1]]-cf[:3])@cf[3:].reshape((3,3))
        q = np.maximum(0,np.abs(p)-np.array(size)*.5)
        if np.any(np.linalg.norm(q,axis=1)<1.3):
            hit.append((k,cf[:3].round(1).tolist()))
            break
assert not hit,hit
additional={}
if 'pads' in spec:
    from check_plans import inspect
    reef=[]
    for item in xml.findall('.//Item[@class="MeshPart"]'):
        p=item.find('Properties')
        cf=vector(p.find('CoordinateFrame'))
        if cf[1]<0:
            reef.append((cf,vector(p.find('Vector3[@name="size"]'))))
    additional=inspect(spec,ground,xz,coords,solids,reef)
atlas = root/'src/ReplicatedStorage'/(key+'Atlas')
encoded = ''.join(f.read_text().split('"')[1] for f in sorted(atlas.glob('Band*.lua')))
raw = zstandard.ZstdDecompressor().decompress(base64.b64decode(encoded))
assert len(raw)==1024*1024*4 and min(raw[3::4])==255
report = dict(offline='PASS',status='needs_studio_review',max_slope=round(float(slope.max()),2),
    walk_samples=len(y),walk_clearance_radius=1.3,solid_boxes=len(solids),obstructions=hit,dry=spec["dry"],
    anchors=len(coords),anchor_max_offset=err,assets=Counter(names),reef_objects=sum(submerged),
    vertices=len(pts),triangles=len(faces),ground_wedges=len(wedges),atlas_bytes=len(raw))
if 'site' in spec:
    report.update(floor_samples=len(yard),level_error=float(max(abs(floor-sy))),stations=sum(len(p) for p in spec['stations'].values()))
report.update(additional)
(out/'validate.json').write_text(json.dumps(report,indent=2))
print(key,report["walk_samples"],report["anchors"],"anchors,",report["max_slope"],report["offline"])
