"""Контроль на стандартном R15. Глубокие пересечения прокси и скачки осей конечностей."""
import json
from pathlib import Path
import numpy as np

out = Path(__file__).resolve().parents[2]/"out"
clips = json.loads((out/"arms_r15-poses.json").read_text(encoding="utf8"))["clips"]
for clip in clips:
    frames = clip["frames"]
    def part(key):
        a = np.array([f["parts"][key] for f in frames])
        return a[:,:3],a[:,3:].reshape(-1,3,3)
    chest,axes=part("UpperTorso")
    report=[]
    for side in ["Right","Left"]:
        elbow,fore=part(side+"LowerArm")
        hand,w=part(side+"Hand")
        upper,u=part(side+"UpperArm")
        p = np.stack((elbow+.34*fore[:,:,1],elbow,elbow-.34*fore[:,:,1],hand,upper),axis=1)
        local=np.einsum("fki,fij->fkj",p-chest[:,None,:],axes)
        dist=(np.abs(local)-[.83,.72,.42]).max(axis=2)
        i,j=np.unravel_index(dist.argmin(),dist.shape)
        angle = np.degrees(np.arccos(np.clip(((fore[1:]*fore[:-1]).sum((1,2))-1)/2,-1,1)))
        report.append("%s %.2f@%d/%d deg%.0f@%d"%(side[0],dist[i,j],i,j,angle.max(),angle.argmax()))
    print(clip["id"],*report)
