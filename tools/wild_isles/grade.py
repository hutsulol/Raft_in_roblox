"""Ограничение уклона на треугольниках прохода с неподвижными площадками."""
import numpy as np

def smooth(grid,points,walk,pads):
    locked=np.zeros(len(points),bool)
    for pad in pads:
        x,y,z=pad['center']
        w,b=pad['size']
        mask=(abs(points[:,0]-x)<=w/2+2.3)&(abs(points[:,2]-z)<=b/2+2.3)
        yard=np.mgrid[-w/2:w/2+.1:.5,-b/2:b/2+.1:.5].reshape((2,-1)).T+[x,z]
        mask[grid.simplices[grid.find_simplex(yard)]]=True
        points[mask,1]=y
        locked|=mask
    # Коридор шире линии проверки, чтобы сохранить проход при боковом смещении.
    samples=np.vstack([walk+d for d in [(0,0),(1.4,0),(-1.4,0),(0,1.4),(0,-1.4)]])
    faces=grid.simplices[np.unique(grid.find_simplex(samples))]
    uv=grid.points[faces]
    mat=np.linalg.inv(uv[:,1:]-uv[:,:1])@np.array([[-1,1,0],[-1,0,1]])
    for _ in range(90):
        gradients=(mat@points[faces,1,None]).squeeze(2)
        norms=np.linalg.norm(gradients,axis=1)
        if max(norms)<.69: break
        for i in np.flatnonzero(norms>.65):
            face=faces[i]
            vector=mat[i]@points[face,1]
            length=np.linalg.norm(vector)
            if length<=.65: continue
            direction=(vector/length@mat[i])*(~locked[face])
            points[face,1]-=direction*((length-.65)/(direction@direction))
