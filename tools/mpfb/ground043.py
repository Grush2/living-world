"""Check both hands against the floor, including the free hand during pickup."""
import json,sys
from pathlib import Path
import numpy as np
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
from contacts041 import read,skin,load,interpolate

r=Path(sys.argv[-1])
report={}
for method,folder in [('control',r.parent.parent/'ART-PIPE-004.2/verified'),('candidate',r)]:
    frames=read(folder/'motion.json')['frames']
    bones=read(folder/'contract.json')['bones']
    for p in 'ABC':
        mesh=load(folder/'godot'/(p+'fitted.glb'),'Fixed')
        dom=np.array(mesh['bones'])[np.take_along_axis(mesh['JOINTS_0'],mesh['WEIGHTS_0'].argmax(1)[:,None],axis=1)[:,0]]
        masks={s:np.array([n.endswith('_'+s) and n.startswith(('hand','thumb','index','middle','ring','pinky')) for n in dom]) for s in 'lr'}
        table=read(folder/(p+'.json'))['channels']
        results={}
        for i in range(97):
            key='pickup_'+str(i//2)
            m=frames[key]['transforms']
            ch=table[key]
            if i%2:
                target='pickup_'+str(i//2+1)
                m=interpolate(m,frames[target]['transforms'],bones)
                ch={n:.5*(x+table[target][n]) for n,x in ch.items()}
            y=skin(mesh,m,ch)[:,1]+.009
            results[str(i/2)]={s:round(float(y[mask].min())*1000,3) for s,mask in masks.items()}
        report[method+p]=results
        print(method,p,[(s,min(x[s] for x in results.values()),sum(x[s]<0 for x in results.values())) for s in 'lr'])
(r/'ground043.json').write_text(json.dumps(report,indent=2))
