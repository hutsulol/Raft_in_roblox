"""Simplify the collision surface and bake the shared Tideglass material."""
import numpy as np
from scipy.ndimage import gaussian_filter as blur, map_coordinates
from tide_material import ease
from scipy.spatial import Delaunay
from tide_material import shade
from scipy.ndimage import maximum_filter

def reduce_grid(samples,X,Z,h,n,idx,pins,central):
    # Refine the worst fitting area first. The actors, beach and footing pads have priority.
    pts=np.column_stack([X.ravel(),Z.ravel()])
    ids=np.arange(X.size).reshape(X.shape)
    importance=np.where(central,4,np.where(h>-2,1.65,np.where(h>-22,.66,.13)))
    importance*=np.maximum(.3,n[:,:,1])
    chosen=np.unique(np.r_[ids[::24,::24].ravel(),[ids[idx(x,z)] for x,z in pins]])
    while True:
        t=Delaunay(pts[chosen])
        simplex=t.find_simplex(pts)
        assert simplex.min()>=0
        T=t.transform[simplex]
        uv=np.einsum('ijk,ik->ij',T[:,:2],pts-T[:,2])
        weights=np.column_stack((uv,1-uv.sum(axis=1)))
        tri=chosen[t.simplices]
        def sample(f):return np.sum(f.ravel()[tri[simplex]]*weights,axis=1).reshape(h.shape)
        err=abs(sample(h)-h)
        if len(chosen)>=samples:
            print('samples',len(chosen),'at actors',round(err[central].max(),3),'dry p95',round(np.percentile(err[h>0],95),3))
            return tri, sample(h)
        merit=err*importance
        if samples>2000:merit+=.07*(h>-27)*abs(sample(n[...,1])-n[...,1])
        peaks=(maximum_filter(merit,size=3)==merit)&(merit>1.e-6)
        order=ids[peaks][np.argsort(-merit[peaks])]
        if not len(order):return tri, sample(h)
        chosen=np.concatenate((chosen,order[:min(samples-len(chosen),max(64,len(chosen)//3))]))

def albedo(world,placements,X,Z,h,n,step,trail):
    pixels=[]
    relief=blur(h,3.8)-h
    shade_map=np.zeros_like(h)
    for kind,x,y,z,s,*_ in placements:
        tree=kind in ('Palm','CrownPalm','CrookPalm','Mango','MangoSpreading','Banana')
        w=s*(2.45 if tree else 1.15)
        weight=.43 if tree else .16
        shade_map+=weight*np.exp(-((X-x)**2+(Z-z)**2)/(w*w))
    for j in range(0,len(world),96):
        point=world[j:j+96]
        x,y,z=point.transpose(2,0,1)
        u,v=(x-X.min())/step,(z-Z.min())/step
        def read(f):return map_coordinates(f,(v,u),order=1,mode='nearest').astype('f')
        normal=np.stack([read(n[:,:,k]) for k in range(3)],axis=2)
        normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
        road=read(trail)
        rgb=shade(point,normal,road)
        swale=np.sin(x*.17+z*.15)+.43*np.sin(.47*z-.26*x)
        theta=z*4.73+x*1.27+swale*3.1+np.sin(.71*x+.36*z)
        ripples=9*np.sin(theta)+5*np.sin(2*theta+.6)
        sandy=np.array([203,183,135])+(ripples+swale*5)[...,None]+(rgb-151)*.23
        wet=ease(-5,-12,y)*ease(-54,-30,y)*ease(.76,.96,normal[...,1]+.032*swale)
        rgb+=wet[...,None]*(sandy-rgb)
        rock_mask=ease(.85,.45,normal[...,1])
        wet_base=ease(4,.25,y)*ease(-6,-1.7,y)
        dark=.17*ease(.08,2.4,read(relief))+.08*rock_mask+.24*wet_base
        dark+=.31*np.tanh(read(shade_map)*2.6)
        rgb*=1-dark[...,None]
        pixels.append(np.clip(rgb,0,255).astype('uint8'))
    return np.vstack(pixels)
