"""Compare masked skin/suit triangle counts with archived 01 and 04 at the same poses."""
import bpy,sys,json
import numpy as np
from pathlib import Path
from mathutils import Matrix
from mathutils.bvhtree import BVHTree
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
import deformation as lab
r=Path(sys.argv[-1])
frames=json.loads((r/'build/motion.json').read_text())['frames']
conv=Matrix.Rotation(-np.pi/2,4,'X')
def tree(m):
 mesh=lab.ev(m)
 return BVHTree.FromPolygons([v.co for v in mesh.vertices],[p.vertices[:] for p in mesh.polygons])
comparison={}
for s in ('01','04'):
 for k in 'ABC':
  bpy.ops.wm.open_mainfile(filepath=str(r.parent/f'MPFB-002.4.1/verify/builds/extended{s}/{k}/corrected.blend'),use_scripts=False)
  o=bpy.data.objects
  rig=lab.rig=o['Human.rig']
  row=json.loads((r/'manifests'/('model_'+k+s+'.json')).read_text())
  results=[]
  for key,stats in row['frames'].items():
   trs={n:conv.inverted()@Matrix(c).transposed()@conv for n,c in frames[key]['transforms'].items()}
   for b in rig.pose.bones:
    m=b.bone.matrix_local
    b.matrix_basis=m.inverted()@(trs[b.parent.name].inverted() if b.parent else Matrix.Identity(4))@trs[b.name]@m
   bpy.context.view_layer.update()
   results.append(len(tree(o['Body']).overlap(tree(o['Suit'])))-stats['hits']['Suit.001'])
  comparison[k+s]=dict(zip(row["frames"],results))
  print(k+s,len(results),sum(x==0 for x in results),min(results),max(results))
(r/'manifests/contact_delta.json').write_text(json.dumps(comparison,indent=2))
