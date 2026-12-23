# Blender's BVH uses actual triangles, excluding shared corners including UV seams.
import json,sys,numpy as np
from pathlib import Path
from mathutils.bvhtree import BVHTree
t=Path(sys.argv[-2]);name=sys.argv[-1]
z=np.load(t/(name+'.npz'))
faces=z['faces'].tolist()
seam=np.unique(z['rest'].round(4),axis=0,return_inverse=True)[1].reshape(-1)
weld=[set(seam[f]) for f in faces]
labels=z['labels']
def label(f):
 vals=labels[faces[f]]
 return ['palm','index','middle','pinky','ring','thumb'][(int(np.median(vals))+2)//3]
stats=[]
for P in z['positions']:
 tree=BVHTree.FromPolygons(P.tolist(),faces,all_triangles=True)
 pairs=[(i,j) for i,j in tree.overlap(tree) if i<j and weld[i].isdisjoint(weld[j])]
 groups={}
 for i,j in pairs:
  k='/'.join(sorted((label(i),label(j))))
  groups[k]=groups.get(k,0)+1
 stats.append(dict(total=len(pairs),regions=groups,pairs=pairs))
(t/(name+'_bvh.json')).write_text(json.dumps(stats))
print(name,len(stats),sum(x['total']>0 for x in stats),[(i,x['regions']) for i,x in enumerate(stats) if i in (0,10,20,30,40)])
