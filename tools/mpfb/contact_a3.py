"""Blender -b --factory-startup --disable-autoexec -P contact_a3.py -- technical"""
import sys,json,numpy as np
from pathlib import Path
from mathutils.bvhtree import BVHTree
t=Path(sys.argv[-1])
q=np.load(t/'rod.npz')
def tree(x,f):return BVHTree.FromPolygons(x.tolist(),f.tolist(),all_triangles=True)
obj=tree(q['v'],q['f'])
def probe(x,f,l):
 a=tree(x,f)
 pairs=a.overlap(obj)
 depth=0
 for v in x:
  p,n,_,d=obj.find_nearest(v)
  if (v-p)@n<0:depth=max(depth,d)
 return [len(pairs),depth]
for key in ['T','U','X']:
 z=np.load(t/(key+'grip.npz'));l=z['labels'];f=z['faces']
 values=[probe(x-offset,f,l) for x,offset in zip(z['positions'],q['offset'])]
 (t/(key+'rod.json')).write_text(json.dumps(values))
z=np.load(t/'Xfist.npz');x=z['positions'][0];l=z['labels'];f=z['faces']
def part(n):
 h=(l>=n)&(l<=(n+2 if n else 0))
 return f[h[f].all(1)]
def collide(b):
 y=x.copy();ix=l==3
 y[ix]+=x[l==b].mean(0)-x[ix].mean(0)+[3,1,1]
 return len(tree(y,part(1)).overlap(tree(y,part(4 if b else 0))))
y=x.copy();y[l==3]+=q['v'].mean(0)-y[l==3].mean(0)
(t/'controls.json').write_text(json.dumps(dict(adjacent=collide(6),palm=collide(0),rod=probe(y,f,l))))
