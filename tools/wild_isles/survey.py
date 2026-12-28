"""Проверка мест на готовой сетке и камеры для обзора."""
import math
import numpy as np

def finish(s,surface,roots,placements,X,Z,h,clear):
    x,z=X[h>0],Z[h>0]
    width,depth=np.ptp(x),np.ptp(z)
    s['extent']=[float(x.min()),float(x.max()),float(z.min()),float(z.max())]
    cx,cz=(x.min()+x.max())/2,(z.min()+z.max())/2
    span=max(width,depth)
    a,b=s['route'][:2]
    eye=np.array(a)*.74+np.array(b)*.26
    tx,ty,tz=s['pads'][0]['center']
    s['views']={'above':[[cx,420,cz],[cx,0,cz],max(width*1.14,depth*1.65)],
                'sea':[[cx+width*.13,6,cz+span*1.32],[cx,span*.091,cz],31],
                'beach':[[eye[0],surface(*eye)[0]+5,eye[1]],[tx,ty+5,tz],20]}
    if s['key'] in ('Neck','Sail','Ribbon','Crown','Pincer'):
        s['views']['beach'][1][0]+=dict(Neck=20,Sail=-12,Ribbon=-11,Crown=24,Pincer=21)[s['key']]
    s['loot']=[]
    # Ищем доступные карманы у стволов, в стороне от прохода и друг от друга.
    candidates=[]
    for a,b in roots:
        for t in np.arange(16)*math.pi/8:
            x,z=a+5.8*math.cos(t),b+5.8*math.sin(t)
            if not clear(x,z,2.4) or min(math.dist((x,z),p) for p in roots)<4: continue
            y,n=surface(x,z)
            if y>3 and n[1]>.95: candidates.append([x,y,z])
    for i in range({'А':5,'Б':4,'Г':3,'Е':6}[s['kind']]):
        best=max(candidates,key=lambda p:min([math.dist(q,p) for q in s['loot']] or [p[1]]))
        s['loot'].append(best)
        candidates.remove(best)
    s['postPoints']={k:[[a,surface(a,b)[0],b] for a,b in pts] for k,pts in s['guards'].items()}
    print('size',width,depth,'cover',[(round(surface(a,b)[0],1),round(y,1)) for a,b,_,_,_,y in s['cover']])
