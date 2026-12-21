"""Calibrate common handle profiles on one undeformed hand, no per-frame fitting."""
import sys,json
from pathlib import Path
import numpy as np
from mathutils import Vector as V,Matrix as M
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
import hands041 as h
from contacts041 import load,skin,read
from gripcheck041 import distance
source=Path(sys.argv[-2])
dest=Path(sys.argv[-1])
bones=read(source/'contract.json')['bones']
rest={k:M(v['rest']).translation for k,v in bones.items()}
tails={k:V(v['end']) for k,v in bones.items()}
mesh=load(source/'godot/Bfitted.glb','Fixed')
dom=np.array(mesh['bones'])[np.take_along_axis(mesh['JOINTS_0'],mesh['WEIGHTS_0'].argmax(1)[:,None],axis=1)[:,0]]
parts=['hand','thumb',*h.DIGITS]
use=np.array([n.endswith('_l') and any(n.startswith(d) for d in parts) for n in dom])
for n in ('POSITION','JOINTS_0','WEIGHTS_0'):
    mesh[n]=mesh[n][use]
mesh['POSITION']=mesh['POSITION'][:,[0,2,1]]*[1,-1,1]
groups={d:np.flatnonzero(np.char.startswith(dom[use],d)) for d in parts}
stable='--stable' in sys.argv
if stable:
    from contacts041 import tree
    tri=mesh['tri']
    faces=(np.cumsum(use)-1)[tri[use[tri].all(1)]]
    edges=np.vstack([faces[:,[j,(j+1)%3]] for j in range(3)])
    length=np.linalg.norm(mesh['POSITION'][edges[:,0]]-mesh['POSITION'][edges[:,1]],axis=1)
    edges=edges[length>.001]
    length=length[length>.001]
    thumb=np.char.startswith(dom[use],'thumb')
    finger=np.array([n.startswith(h.DIGITS) for n in dom[use]])
h.CAL={}
for tag,(style,radius) in h.PROPS.items():
    cfg=h.CAL[tag]={d:[0]*3 for d in parts[1:]}
    cfg['center']=[-.018,radius+.026,0.,0.]
    def score():
        tr={k:M.Identity(4) for k in rest}
        h.fingers(tr,rest,tails,'l',style,1,radius,item=tag)
        pts=skin(mesh,{k:list(map(list,m.transposed())) for k,m in tr.items()},{})
        m=np.array(h.mount(rest,'l',tag))
        dist=1000*distance((pts-m[:3,3])@m[:3,:3],tag)
        penalty=0.
        for d,idx in groups.items():
            near=dist[idx].min()
            penalty+=max(0,near-.4)**2+30*max(0,.35-near)**2
            penalty+=.008*sum(x*x for x in cfg.get(d,[]))
        if stable:
            ratio=np.linalg.norm(pts[edges[:,0]]-pts[edges[:,1]],axis=1)/length
            penalty+=250*max(0,ratio.max()-2.93)**2
            q=(pts-m[:3,3])@m[:3,:3]
            extra=np.vstack([q[faces].mean(1),q[edges].mean(1)])
            penalty+=80*max(0,.15-1000*distance(extra,tag).min())**2
            penalty+=4*len(tree(pts,faces[thumb[faces].all(1)]).overlap(tree(pts,faces[finger[faces].all(1)])))
            if tag=='bar':penalty+=60*cfg['center'][2]**2
        return penalty
    import copy
    best=(float('inf'),None)
    for seed in range(7 if tag in ('thin','thick','bar') else 1):
      if seed:
        cfg=h.CAL[tag]={d:[-8*(seed%4),-9*(seed%4),-7*(seed%4)] if d!='thumb' else [12,16,-6] for d in parts[1:]}
        cfg['center']=[-.018-.006*(seed%4),radius+.025,.35 if seed<4 else .65,-.1 if seed<4 else .22]
      for step in (10,6,3,2,1,.5):
        for d in cfg:
            for i,val in enumerate(cfg[d]):
                def test(t):
                    cfg[d][i]=t
                    return score()
                delta=step*((.0006 if i<2 else .025) if d=='center' else 1)
                values=[val+j*delta for j in (0,-1,1,-2,2)]
                if d!='center':values=[x for x in values if abs(x)<=(48 if d=='thumb' else 40)]
                elif i>=2:values=[x for x in values if abs(x)<=.8 and (tag not in ('orb','box') or x==0)]
                else:values=[x for x in values if (-.04<=x<=.001 if i==0 else .015+radius<=x<=radius+.04)]
                cfg[d][i]=min(values,key=test)
      loss=score()
      if loss<best[0]:best=loss,copy.deepcopy(cfg)
    cfg=h.CAL[tag]=best[1]
    print(tag,cfg,score(),flush=True)
dest.write_text(json.dumps(h.CAL,indent=2))
