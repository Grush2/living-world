import sys,json,runpy
from pathlib import Path
import numpy as np
from mathutils.bvhtree import BVHTree
t=Path(sys.argv[sys.argv.index('--')+1]);tags=sys.argv[sys.argv.index('--')+2:]
script=Path(__file__).with_name('intersections04611.py')
q=np.load(t/'rod.npz')
def tree(x,f):return BVHTree.FromPolygons(x.tolist(),f.tolist(),all_triangles=True)
obj=tree(q['v'],q['f'])
def probe(x,f):
 pairs=obj.overlap(tree(x,f));depth=0.
 for y in x:
  a,n,_,d=obj.find_nearest(y)
  if (y-a)@n<0:depth=max(depth,d)
 return len(pairs),depth
for tag in tags:
 for mode in ['fist','grip','open','release','index','middle','ring','little','thumb','oppose']:
  name=tag+mode
  if not (t/(name+'.npz')).exists():continue
  sys.argv=['probe',str(t),name];runpy.run_path(str(script))
  if mode!='grip':continue
  z=np.load(t/(name+'.npz'));x=z['positions'];f=z['faces'];l=z['labels']
  offsets=q['offset'][::80//(len(x)-1)] if tag not in ('old','A','X') else np.load(t.parent.parent/'stage_a3/technical/rod.npz')['offset'][::80//(len(x)-1)] if tag=='X' else np.zeros((len(x),3))
  (t/(tag+'rod.json')).write_text(json.dumps([probe(y-o,f) for y,o in zip(x,offsets)]))
  if tag=='R2':
   y=x[0].copy()
   def collide(b):
    def part(h):return f[((l[f]>=h)&(l[f]<=(h+2 if h else 0))).all(1)]
    a=y.copy();a[l==3]+=(y[l==b].mean(0) if b else y[l==0][0])-y[l==3].mean(0)+[3,1,1]
    return len(tree(a,part(1)).overlap(tree(a,part(4 if b else 0))))
   bad=dict(adjacent=collide(6),palm=collide(0))
   y[l==3]+=q['v'].mean(0)-y[l==3].mean(0)
   bad['rod']=probe(y,f)
   (t/'controls.json').write_text(json.dumps(bad))
