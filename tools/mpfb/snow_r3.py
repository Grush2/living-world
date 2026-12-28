"""Snow Rig (CC) Blender Foundation | studio.blender.org — CC BY 4.0.
Extract only the right bind surface, anchors and weights for the isolated comparison."""
import bpy,sys,numpy as np
from pathlib import Path
o=bpy.data.objects['GEO-snow-body']
rig=bpy.data.objects['RIG-Snow']
names=['DEF-Wrist.R']+['DEF-Finger_'+k+str(i)+'.R' for k in ('Index','Middle','Pinky','Ring','Thumb') for i in [1,2,3]]
groups={g.index:names.index(g.name) if g.name in names else 0 for g in o.vertex_groups if g.name in names or ('Carpal' in g.name and g.name.startswith('DEF-') and g.name.endswith('.R'))}
w=np.zeros((len(o.data.vertices),16))
for v in o.data.vertices:
 for a in v.groups:
  if a.group in groups:w[v.index,groups[a.group]]+=a.weight
mask=w.max(1)>.01
o.data.calc_loop_triangles()
f=np.array([list(x.vertices) for x in o.data.loop_triangles])
f=mask.cumsum()[f[mask[f].all(1)]]-1
T=o.matrix_world.inverted()@rig.matrix_world
j=np.array([list(T@rig.data.bones[n].head_local) for n in names])
end=np.array([list(T@rig.data.bones[n].tail_local) for n in names])
p=np.array([list(v.co) for v in o.data.vertices])[mask]
print('RAW',len(p),len(f),j.round(4),end[-1])
np.savez(Path(sys.argv[-1])/'bind.npz',p=p,w=w[mask],f=f,j=j,end=end)
