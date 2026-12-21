"""Additional audit of distinct digits and local rotation changes. No fitting."""
import sys,json
from pathlib import Path
import numpy as np
from math import degrees
from mathutils import Matrix
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
from contacts041 import read,load,tree,skin
root=Path(sys.argv[-1])
bones=read(root/'contract.json')['bones']
reg=read(root/'registry.json')['clips']
motion=read(root/'motion.json')['frames']
mesh=load(root/'godot/Bfitted.glb','Fixed')
dom=np.array(mesh['bones'])[np.take_along_axis(mesh['JOINTS_0'],mesh['WEIGHTS_0'].argmax(1)[:,None],axis=1)[:,0]]
digits=('index','middle','ring','pinky','thumb')
parts={}
for n in digits:
    tri=mesh['tri']
    parts[n]=tri[(np.char.startswith(dom,n)&np.char.endswith(dom,'_r'))[tri].all(1)]
stats={}
for name,v in reg.items():
    results={}
    for key in v['keys']:
        f=motion[key]['transforms']
        points=skin(mesh,f,{})
        bv={n:tree(points,t) for n,t in parts.items()}
        hits={}
        for i,n in enumerate(digits):
            for m in digits[:i]:
                pairs=bv[m].overlap(bv[n])
                if pairs:hits[m+'-'+n]=len(pairs)
        angles={}
        for n in bones:
            if n.endswith('_r') and n.startswith(digits+('hand',)):
                a=Matrix(f[n]).to_3x3()
                b=Matrix(f[bones[n]['parent']]).to_3x3()
                angles[n]=round(degrees((a@b.transposed()).to_quaternion().angle),2)
        results[key]=dict(pairs=hits,angles=angles)
    stats[name]=results
    print(name,sum(bool(row['pairs']) for row in results.values()),max(max(row['angles'].values()) for row in results.values()))
(root/'digits.json').write_text(json.dumps(stats,indent=2))
