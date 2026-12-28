"""Приёмка дополнительных площадок по поверхности после триангуляции."""
import itertools
import numpy as np

def inspect(s,ground,walk,coords,solids,reef):
    pads=s['pads']
    distance=[]
    samples=0
    worst=0
    gaps=[]
    blocks=[]
    for p in pads:
        x,y,z=p['center']
        w,b=np.array(p['size'])/2
        yard=np.mgrid[-w:w+.1:.5,-b:b+.1:.5].reshape((2,-1)).T+[x,z]
        heights,angles=ground(yard)
        worst=max(worst,float(np.max(abs(heights-y))))
        samples+=len(yard)
        assert worst<.001 and max(angles)<.05,(p['role'],worst,max(angles))
        for pts in (coords,np.array(s['loot'])):
            assert np.all((abs(pts[:,0]-x)>w)|(abs(pts[:,2]-z)>b)),p['role']
        for k,frame,size in solids:
            half=abs(np.array(frame[3:]).reshape(3,3))@(np.array(size)*.5)
            assert abs(frame[0]-x)>w+half[0] or abs(frame[2]-z)>b+half[2],(k,p['role'])
        if p['role']!='Camp':
            delta=np.maximum(0,abs(walk-[x,z+p['offset']])-np.array(p['building'])/2)
            assert min(np.linalg.norm(delta,axis=1))>1.5,('footprint',p['role'])
        paths=[q for q in s['approaches'] if q['role']==p['role']]
        assert len(paths)==2 and np.linalg.norm(np.subtract(*[q['path'][0] for q in paths]))>15
        for q in paths:
            points=np.array(q['path'])
            assert np.all(abs(points[-1]-[x,z])<=[w,b])
            assert ground(points)[0][0]<2.5,(p['role'],'beach',ground(points)[0][0])
            if not q['direct']: continue
            path=np.vstack([np.linspace(a,c,100) for a,c in zip(points,points[1:])])
            length=np.r_[0,np.cumsum(np.linalg.norm(np.diff(path,axis=0),axis=1))]
            distance.append(round(float(length[-1]),1))
            cover=[0,length[-1]]
            for a,c,*_ in s['cover']:
                d=np.linalg.norm(path-[a,c],axis=1)
                i=np.argmin(d)
                if d[i]>11: continue
                high,low=ground(np.array([[a,c],path[i]]))[0]
                assert high-low>3,(p['role'],'cover',a,c,high-low)
                cover.append(length[i])
            gaps.append(round(float(max(np.diff(sorted(cover)))),2))
    assert distance[0]<=45 and max(gaps)<=20,(distance,gaps)
    for a,b in itertools.combinations(pads,2):
        line=np.linspace(a['center'],b['center'],251)
        block=max(ground(line[:,[0,2]])[0]-line[:,1]-5)
        assert block>0,('sight',a['role'],b['role'],block)
        blocks.append(round(float(block),2))
    for group in [s['loot'],*s['postPoints'].values()]:
        pts=np.array(group)
        heights,angles=ground(pts[:,[0,2]])
        assert np.allclose(heights,pts[:,1]) and max(angles)<30 and min(heights)>2
        assert min(np.linalg.norm(a-b) for a,b in itertools.combinations(pts,2))>5
    assert 3<=len(s['loot'])<=6
    groups=s['postPoints']
    if s['kind']=='Г':
        assert 2<=len(groups['Camp'])<=3 and not s['posts']
    else:
        assert 4<=len(groups['Den'])<=6 and len(s['posts'])==2*len(groups)
        if s['kind']=='Е': assert len(groups)==2 and 8<=sum(map(len,groups.values()))<=10
    # Резерв рифа для серверного ReefDeposits. В игре точки выберет сам сервер.
    # Контрольный набор хранится в отчёте. Вторые залежи в модель не добавляем.
    seeds=np.asarray([cf[:3] for cf,size in reef])
    offsets=np.mgrid[-7:8,-7:8].reshape(2,-1).T
    probes=(seeds[:,None,[0,2]]+offsets).reshape(-1,2)
    heights,angles=ground(probes)
    sites=np.c_[probes[:,0],heights,probes[:,1]]
    valid=(heights<-4)&(heights>-26)&(angles<54)
    for cf,size in reef:
        close=np.flatnonzero(valid & (np.sum((sites-cf[:3])**2,axis=1)<11**2))
        local=(sites[close]+[0,.36,0]-cf[:3])@cf[3:].reshape(3,3)
        valid[close[np.max(abs(local)-size*.5,axis=1)<1.05]]=False
    # Как в ReefDeposits, крайний проход допускает интервал 3 студа.
    used=[]
    resources={}
    for kind,limit,mask,rank in [('Metal',5,heights<-12,heights-angles*.15),
                                ('Stone',15 if s['size']=='Small' else 20,angles<35,angles-heights)]:
        points=[]
        for i in np.argsort(rank):
            if not valid[i] or not mask[i]: continue
            if any(np.linalg.norm(sites[i]-q)<3 for q in used): continue
            used.append(sites[i])
            points.append(sites[i].round(3).tolist())
            if len(points)==limit: break
        assert len(points)==limit,(kind,len(points))
        resources[kind]=points
    return dict(pad_samples=samples,max_error=worst,direct=distance,max_cover_gaps=gaps,
                sight_block=blocks,reef_capacity=resources)
