"""Контроль геометрии, таймингов, кадров и контейнеров двух немых роликов."""
from pathlib import Path
import bpy
import sys
import json
import struct
import numpy as np

out = Path(__file__).resolve().parents[2]/"out"
suffix = "_r15" if "r15" in sys.argv else ""
data = json.loads((out/("arms"+suffix+"-poses.json")).read_text(encoding="utf-8"))


def image(name, pixels):
    h,w,_ = pixels.shape
    im = bpy.data.images.new(name,width=w,height=h)
    im.pixels.foreach_set(np.ascontiguousarray(pixels,dtype=np.float32).ravel())
    im.file_format="JPEG"
    im.filepath_raw=str(out/name)
    im.save()


def check_edit(tag):
    short = tag=="reload"
    tag+=suffix
    report=json.loads((out/(tag+"-sync.json")).read_text(encoding="utf-8"))
    stream=(out/(tag+".mp4")).read_bytes()
    assert b"vide" in stream and b"soun" not in stream and b"mp4a" not in stream
    codec=stream.index(b"avc1",48)
    assert struct.unpack_from(">HH",stream,codec+28)==(1280,720)
    expected=[]
    start=0
    samples=[]
    for clip in data["clips"]:
        lo=52 if short and clip["id"] not in ("RPG","Ostroga") else 0
        hi=108 if short and clip["id"]=="RPG" else len(clip["frames"])
        for t,key in clip["events"]:
            if lo<=t<hi:
                expected.append([start+t-lo,clip["id"],key,0])
        if short:
            samples.extend(start+clip["keys"][i]-lo for i in [0,2,4])
        else:
            samples.extend([start+clip["events"][0][0]+2,start+(121 if clip["id"]=="RPG" else 41),
                            start+clip["keys"][2]])
        start+=hi-lo
    assert report["events"]==sorted(expected,key=lambda e:e[0])
    assert report["fps"]==24 and report["frames"]==start and report["seconds"]==start/24
    return start,samples


def receiver(key, whole=False):
    # Зона коробки по вершинам исходного Body, без приклада, рукоятки и цевья.
    raw=(out.parent/"ref_arms/exports"/(key+".glb")).read_bytes()
    length=struct.unpack_from("<I",raw,12)[0]
    doc=json.loads(raw[20:20+length])
    body=next(node for node in doc["nodes"] if node.get("name")=="Body")
    points=[]
    for part in doc["meshes"][body["mesh"]]["primitives"]:
        accessor=doc["accessors"][part["attributes"]["POSITION"]]
        buf=doc["bufferViews"][accessor["bufferView"]]
        v=np.ndarray((accessor["count"],3),"<f4",buffer=raw,
            offset=28+length+buf.get("byteOffset",0)+accessor.get("byteOffset",0),
            strides=(buf.get("byteStride",12),4))
        points.append(v+body.get("translation",[0,0,0]))
    v=np.concatenate(points)*(1 if key=="Ostroga" else .74 if key in ("Uzi","PM","Orel","Piton") else .68)
    if whole:
        return v
    return v[(v[:,1]>.005)&(v[:,2]<.24)&(v[:,2]>-.86)]


def check_grip(clip):
    key=clip["id"]
    model=models[key]
    if suffix:
        return grip15(clip,model)
    if "magGrip" in model["points"]:
        # От первого появления нового магазина до посадки. При переходе
        # к рычагу задержки контакт скользит вдоль кромки руки.
        seat=next(t for t,k in clip["events"] if k=="in")
        pickup=1+max(i for i,f in enumerate(clip["frames"]) if f["hide"].get("Magazine"))
        assert seat>pickup
        for frame in clip["frames"][pickup:seat+1]:
            p,r=axes(frame["groups"]["Magazine"])
            a,b=axes(frame["parts"]["Left Arm"])
            x,y,z=b.T@(p+r@model["points"]["magGrip"]-a)
            if key in ("PM","Orel"):
                assert np.allclose([x,y,z],[.28,-.96,-.24],atol=.0001)
            else:
                assert .4199<=x<=.5001 and abs(y+.94)<.002 and abs(z+.49)<.002,key
        transfers[key]=seat-pickup+1
        for sample in clip["keys"][2:4]:
            frame=clip["frames"][sample-1]
            p,r=axes(frame["groups"]["Magazine"])
            a,b=axes(frame["parts"]["Left Arm"])
            edge=[.28,-.96,-.24] if key in ("PM","Orel") else [.42,-.94,-.49]
            assert not frame["hide"].get("Magazine")
            assert np.linalg.norm(p+r@model["points"]["magGrip"]-a-b@edge)<.0001,key
    if key not in ("PPSh","AK","M4","SVD","PKM","Rem","Uzi"):
        return
    v=receiver(key)
    worst=0
    for frame in clip["frames"]:
        p,r=axes(frame["gun"])
        for side in ["Left Arm","Right Arm"]:
            a,b=axes(frame["parts"][side])
            local=(v@r.T+p-a)@b
            worst=max(worst,float(np.min([.5,1,.5]-abs(local),axis=1).max()))
    penetration[key]=round(worst,4)
    assert worst<.02,(key,worst)


penetration={}
transfers={}
offset=0
sync=[]
flashes=0
models = json.loads((out/("arms"+suffix+"-input.json")).read_text(encoding="utf-8"))
def axes(cf):
    return np.array(cf[:3]),np.array(cf[3:]).reshape(3,3)

def grip15(clip,model):
    key=clip["id"]
    if "magGrip" not in model["points"]:
        return
    seat=next(t for t,k in clip["events"] if k=="in")
    start=1+max(i for i,f in enumerate(clip["frames"]) if f["hide"].get("Magazine"))
    assert seat>start
    for i,f in enumerate(clip["frames"][start:seat+1],start):
        p,r=axes(f["groups"]["Magazine"])
        a,b=axes(f["parts"]["LeftHand"])
        # Округление до кадра может захватить начало переноса кисти ПКМ на ленту.
        delta=np.linalg.norm(p+r@model["points"]["magGrip"]-a-b@[0,-.08,0])
        assert delta < (.002 if key=="PKM" and i==seat else .001),(key,i,delta)
    transfers[key]=seat-start+1


def clearance(clip):
    if suffix:
        # Все вершины неподвижного Body, включая приклад. Контрольные объёмы
        # внутри головы и верхней части торса, без волос и одежды.
        key=clip["id"]
        body=receiver(key,whole=True)
        for i,f in enumerate(clip["frames"]):
            gun,basis=axes(f["gun"])
            vertices=body@basis.T+gun
            for name,size in (("Head",[.57,.41,.42]),("UpperTorso",[.76,.7,.38])):
                a,b=axes(f["parts"][name])
                depth=np.min(size-abs((vertices-a)@b),axis=1).max()
                assert depth<=0,(key,i,name,depth)
            center,rot=axes(f["parts"]["UpperTorso"])
            for side in ("Left","Right"):
                fore,axis=axes(f["parts"][side+"LowerArm"])
                for p in (fore,fore+.34*axis[:,1],fore-.34*axis[:,1],np.array(f["parts"][side+"Hand"][:3])):
                    assert max(abs(rot.T@(p-center))-[.83,.72,.42])>0,(clip["id"],side,i)
        return
    model = models[clip["id"]]
    for i,frame in enumerate(clip["frames"]):
        p,r = axes(frame["gun"])
        for name,size in [("Head",[1,.5,.5]),("Torso",[1,1,.5])]:
            center,basis = axes(frame["parts"][name])
            if name=="Head":
                assert (p+r@model["points"]["Muzzle"]-center)[2]<-.5
            for box in model["boxes"]:
                c,b = axes(box["cf"])
                gap = abs(p+r@c-center)-abs(basis)@size-abs(r@b)@box["half"]
                assert max(gap)>=0,(clip["id"],name,i)

for clip in data["clips"]:
    clearance(clip)
    frames = clip["frames"]
    check_grip(clip)
    shots=[t for t,event in clip["events"] if event.startswith("fire")]
    assert all(frames[i]["flash"] for t in shots for i in (t,t+1))
    assert sum(frame["flash"] for frame in frames)==2*len(shots)
    flashes+=len(shots)
    for t,event in clip["events"]:
        group = "Slide" if "Slide" in frames[0]["groups"] else "Bolt"
        if event=="pump":
            group="Pump"
        elif not (event=="bolt" or event.startswith("fire")) or clip["id"]=="Rem":
            continue
        if group not in frames[t]["groups"]: continue
        def dist(f):
            return np.linalg.norm(np.array(f["gun"][:3])-np.array(f["groups"][group][:3]))
        before=dist(frames[t-2])
        first=next(j for j in range(t-1,t+4) if abs(dist(frames[j])-before)>.002)
        sync.append([clip["id"],event,offset+t,first-t])
        assert abs(first-t)<=1,sync[-1]
    offset+=len(frames)
print("QA",flashes,"shots",offset,"frames",penetration)
report=dict(motion=sync,bodyClearanceFrames=offset,shots=flashes,flashFramesPerShot=2,magazineFrames=transfers)
if suffix:
    report["bodyVertexCheck"]={"Head":[.57,.41,.42],"UpperTorso":[.76,.7,.38],"inside":0}
else:
    report["receiverContactDepthStuds"]=penetration
(out/("qa"+suffix+".json")).write_text(json.dumps(report,indent=1),encoding="utf-8")


def verify_video(tag):
    offset,samples=check_edit(tag)
    tag+=suffix
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = 24
    sc.render.resolution_x,sc.render.resolution_y,sc.render.resolution_percentage = 1280,720,100
    sc.view_settings.view_transform="Standard"
    sc.render.image_settings.file_format="JPEG"
    sc.render.filepath=str(out/"decoded.jpg")
    se = sc.sequence_editor_create()
    strip = se.strips.new_movie("Контроль",str(out/(tag+".mp4")),channel=1,frame_start=1)
    assert abs(strip.frame_duration-offset)<=1
    pixels=np.empty(720*1280*4,dtype=np.float32)
    edit=json.loads((out/(tag+"-sync.json")).read_text(encoding="utf-8"))
    counts=[]
    for t,key,cue,_ in edit["events"]:
        if not cue.startswith("fire"): continue
        for n in (t+1,t+2):
            sc.frame_set(n)
            bpy.ops.render.render(write_still=True)
            im=bpy.data.images.load(sc.render.filepath,check_existing=False)
            im.pixels.foreach_get(pixels)
            crop=pixels.reshape((720,1280,4))[248:,:,:3]
            hot=(crop[:,:,0]>.84)&(crop[:,:,1]>.43)&(crop[:,:,2]<.42)
            counts.append(int(hot.sum()))
            bpy.data.images.remove(im)
            assert counts[-1]>2,(key,n,counts[-1])
    print(tag,"decoded flash frames",len(counts),"minimum bright pixels",min(counts))
    sc.render.resolution_x,sc.render.resolution_y = 320,180
    strip.transform.scale_x=strip.transform.scale_y=.25
    rows=len(data["clips"])
    sheet=np.zeros((rows*180,960,4),dtype=np.float32)
    for i,n in enumerate(samples):
        sc.frame_set(n)
        bpy.ops.render.render(write_still=True)
        im=bpy.data.images.load(sc.render.filepath,check_existing=False)
        y,x=(rows-1-i//3)*180,i%3*320
        sheet[y:y+180,x:x+320]=np.array(im.pixels[:]).reshape((180,320,4))
        bpy.data.images.remove(im)
    image(("video-check" if tag.startswith("arms") else "short-check")+suffix+".jpg",sheet)

verify_video("arms")
verify_video("reload")
