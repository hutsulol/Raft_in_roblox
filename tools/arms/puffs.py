"""Полупрозрачные клубы дыма из мировых координат дула. Альфа для VSE."""
from math import sin, cos
import struct
import zlib
import numpy as np
from mathutils import Vector

W,H = 640,360


def chunk(key, data):
    return struct.pack(">I",len(data))+key+data+struct.pack(">I",zlib.crc32(key+data))


def png(rgba):
    header = struct.pack(">IIBBBBB",W,H,8,6,0,0,0)
    scan = np.zeros((H,1+W*4),np.uint8)
    scan[:,1:] = rgba.reshape(H,W*4)
    return (b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",header)
            +chunk(b"IDAT",zlib.compress(scan.tobytes(),1))+chunk(b"IEND",b""))


empty = png(np.zeros((H,W,4),np.uint8))


def overlay(cam, clip, f, transform, mark, destination):
    if f["age"]>.83:
        destination.write_bytes(empty)
        return
    frame = np.zeros((H,W,4),np.float32)
    view = cam.matrix_basis.inverted()
    def screen(pt):
        x,y,z = view @ pt
        scale = W/(cam.data.ortho_scale if cam.data.type=="ORTHO" else -z*cam.data.sensor_width/cam.data.lens)
        return W*.5+x*scale,H*.5-y*scale,scale
    def puff(pt,radius,opacity,phase,glow=False):
        u,v,scale = screen(pt)
        r = scale*radius
        x0,x1=max(0,int(u-1.6*r)),min(W,int(u+1.6*r+1))
        y0,y1=max(0,int(v-1.6*r)),min(H,int(v+1.6*r+1))
        if x1<=x0 or y1<=y0: return
        y,x = np.ogrid[y0:y1,x0:x1]
        x,y=(x-u)/r,(y-v)/r
        if glow:
            alpha=opacity*np.exp(-3.4*(x*x+y*y))
            color = np.array([255,177,64])
        else:
            a = x+.15*np.sin(y*4+phase)+.055*np.cos(11*y-2*x-phase)
            b = y+.16*np.cos(x*4-phase)+.06*np.sin(10*x+y+phase)
            alpha=opacity*np.exp(-2.2*(a*a+b*b))*(.87+.13*np.sin(7*a-4*b+phase))
            color=np.array([210,225,230])
        dst=frame[y0:y1,x0:x1]
        dst[:,:,:3] *= (1-alpha[:,:,None])
        dst[:,:,:3] += color*alpha[:,:,None]
        dst[:,:,3] += (1-dst[:,:,3])*alpha
    fx=clip["fx"]
    for shot,(n,key) in enumerate(clip["events"]):
        if not key.startswith("fire"): continue
        age = (f["index"]-n)/24
        if age<0 or age>.83: continue
        g=transform(clip["frames"][n]["gun"])
        m=g @ mark
        axis=g.to_3x3() @ Vector((0,1,0))
        for i in range(fx["smoke"]+fx["trail"]):
            trail=i>=fx["smoke"]
            j=i-fx["smoke"] if trail else i
            dt=age-(j*.036 if trail else j*.009)
            if not 0<=dt<.49: continue
            phase=shot+2.6*i+dt*1.6
            center=m+axis*(.12+(.25*j if trail else .077*j)+dt*(.65+j*.17))
            center+=Vector((sin(phase)*dt*.48,0,.032*cos(i)+dt*(.55+.18*cos(phase))))
            puff(center,(.095+dt*.88)*fx["scale"]**.5,.57*(1-dt/.49)**1.4,phase)
        if age<fx["duration"]:
            muzzle=transform(f["gun"]) @ mark
            puff(muzzle+axis*.22*fx["scale"],.85*fx["scale"],.32,0,True)
    frame[:,:,:3] /= np.maximum(frame[:,:,3:],.0001)
    frame[:,:,3] *= 255
    destination.write_bytes(png(frame.clip(0,255).astype(np.uint8)))
