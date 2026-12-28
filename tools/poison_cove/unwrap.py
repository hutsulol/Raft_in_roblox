"""Stretch the bake over rock walls, keeping a single chart for continuous paths and surf."""
import numpy as np
from scipy.optimize import minimize
from tide_material import ease

def unfold(points, faces):
    # For each face use the actual edge lengths in its tangent plane. A positive
    # determinant keeps a one-to-one map, including the thin triangles at the cliff rim.
    a,b,c=points[faces].transpose(1,0,2)
    u,v=b-a,c-a
    width=np.linalg.norm(u,axis=1)
    area=np.linalg.norm(np.cross(u,v),axis=1)
    ref=np.zeros((len(a),2,2))
    ref[:,0,0]=width
    ref[:,0,1]=np.sum(u*v,axis=1)/width
    ref[:,1,1]=area/width
    level=(a[:,1]+b[:,1]+c[:,1])/3
    scale=.53+.36*ease(-51,-12,level)+.46*ease(-10,1,level)
    inverse=np.linalg.inv(ref*scale[:,None,None])
    weights=(area*scale**2)**.72
    uv=points[:,[0,2]].copy()
    lo,hi=uv.min(0),uv.max(0)
    free=((uv>lo)&(uv<hi)).all(axis=1)
    def energy(x):
        uv[free]=x.reshape(-1,2)
        q=uv[faces]
        jac=(q[:,1:]-q[:,:1]).transpose(0,2,1)@inverse
        cof=jac[:,::-1,::-1]*np.array([[1,-1],[-1,1]])
        det=(cof[:,0]*jac[:,0]).sum(1)
        safe=np.maximum(det,.035)
        delta=(det-safe)/safe
        loss=(jac*jac).sum((1,2))-2*(np.log(safe)+delta-.5*delta**2)+.32*(det-1)**2
        g=(2*jac+cof*((-2+2*delta)/safe+.64*(det-1))[:,None,None])*weights[:,None,None]
        da,db=(inverse@g.transpose(0,2,1)).transpose(1,0,2)
        grad=np.zeros_like(uv)
        for k,r in enumerate((-da-db,da,db)):
            np.add.at(grad,faces[:,k],r)
        return weights@loss,grad[free].ravel()
    result=minimize(energy,uv[free].ravel(),method='L-BFGS-B',jac=True,options={'maxiter':250,'ftol':1.e-10})
    uv[free]=result.x.reshape(-1,2)
    q=uv[faces]
    stretch=np.linalg.det(q[:,1:]-q[:,:1])/area
    assert stretch.min()>0
    print('UV area quantiles on land:',np.percentile(stretch[level>0],[0,10,50,90]))
    return (uv-lo)/(hi-lo)

def sample_grid(points,faces,uv,size):
    world=np.full((size,size,3),np.nan,dtype='f')
    for f in faces:
        p=uv[f]*size-.5
        a,b,c=p
        x0,y0=np.maximum(0,np.floor(p.min(0)).astype(int))
        x1,y1=np.minimum(size,np.ceil(p.max(0)).astype(int)+1)
        v,u=np.mgrid[y0:y1,x0:x1]
        xy=np.stack((u-a[0],v-a[1]),axis=-1)@np.linalg.inv(p[1:]-a)
        weights=np.dstack((1-xy.sum(-1),xy))
        inside=weights.min(-1)>=-1.e-7
        world[y0:y1,x0:x1][inside]=weights[inside]@points[f]
    assert np.isfinite(world).all()
    return world
