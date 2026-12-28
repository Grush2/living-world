"""Blender isolated check of exported bind-relative palettes. No source .blend required."""
import bpy,sys,json,numpy as np
from pathlib import Path
from mathutils import Matrix
t=Path(sys.argv[-1]);report={}
for key in ['C','E','D','G']:
 raw=(t/(key+'.bin')).read_bytes()
 n,m=np.frombuffer(raw,'<i4',2)
 v=np.frombuffer(raw,'<f4',3*n,8).reshape(-1,3)
 f=np.frombuffer(raw,'<i4',m,8+12*n).reshape(-1,3)
 h=8+12*n+4*m
 j=np.frombuffer(raw,'<i4',4*n,h).reshape(-1,4)
 w=np.frombuffer(raw,'<f4',4*n,h+16*n).reshape(-1,4)
 pose=np.frombuffer(raw,'<f4',81*16*12,h+32*n).reshape(81,16,3,4)
 z=np.load(t/(('E3' if key in 'EG' else 'C')+('fist' if key in 'CE' else 'grip')+'.npz'))
 mesh=bpy.data.meshes.new(key);mesh.from_pydata(v.tolist(),[],f.tolist());mesh.update()
 ob=bpy.data.objects.new(key,mesh);bpy.context.collection.objects.link(ob)
 arm=bpy.data.armatures.new(key);rig=bpy.data.objects.new(key+'rig',arm)
 bpy.context.collection.objects.link(rig);bpy.context.view_layer.objects.active=rig
 bpy.ops.object.mode_set(mode='EDIT')
 for i,pos in enumerate(z['centers']):
  bone=arm.edit_bones.new(str(i));bone.head=pos;bone.tail=pos+[0.,10.,0.]
 bpy.ops.object.mode_set(mode='OBJECT')
 groups=[ob.vertex_groups.new(name=str(i)) for i in range(16)]
 for i in range(n):
  for b,weight in zip(j[i],w[i]):
   if weight>0:groups[b].add([i],float(weight),'REPLACE')
 mod=ob.modifiers.new('linear','ARMATURE');mod.object=rig
 frames={}
 for k in range(0,81,2):
  if key in 'EG':
   pts=v+np.einsum('s,sij->ij',z['coeff'][k],z['shapes'])
   mesh.vertices.foreach_set('co',pts.astype('f').ravel());mesh.update()
  for i,mat in enumerate(pose[k]):
   rig.pose.bones[str(i)].matrix=Matrix(np.vstack([mat,[0,0,0,1]]).tolist())@arm.bones[str(i)].matrix_local
  bpy.context.view_layer.update()
  model=ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
  pts=np.array([v.co[:] for v in model.data.vertices])
  frames[k]=float(np.linalg.norm(pts-z['positions'][int(k*(len(z['positions'])-1)/80)],axis=1).max())
 report[key]=dict(max_mm=max(frames.values()),frames=frames,normals_finite=bool(np.isfinite([v.normal[:] for v in model.data.vertices]).all()))
 print(key,report[key]['max_mm'])
(t/'blender.json').write_text(json.dumps(report))
