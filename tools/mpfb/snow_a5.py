"""Snow Rig (CC) Blender Foundation | studio.blender.org. Evaluate only, never save."""
import bpy,numpy as np,json,sys
from pathlib import Path
t=Path(sys.argv[-1]);rig=bpy.data.objects['RIG-Snow'];o=bpy.data.objects['GEO-snow-body']
for m in o.modifiers:
 if m.type in ('MASK','SUBSURF'):m.show_viewport=False
rig.hide_set(False);o.hide_set(False)
names=['DEF-Finger_'+finger+str(i)+'.L' for finger in ('Index','Middle','Pinky','Ring','Thumb') for i in [1,2,3]]
ks=[k for k in o.data.shape_keys.key_blocks if 'Finger' in k.name and k.name.endswith('.L')]
groups={g.index:g.name for g in o.vertex_groups if g.name in names or g.name=='DEF-Wrist.L' or g.name.startswith('DEF-') and 'Carpal.L' in g.name}
idx=[v.index for v in o.data.vertices if any(g.group in groups and g.weight>.01 for g in v.groups)]
p=np.array([o.data.vertices[i].co[:] for i in idx])
weights=np.array([[next((g.weight for g in o.data.vertices[i].groups if g.group==h),0.) for h in groups] for i in idx])
def sample(mute,smooth):
 for k in ks:k.mute=mute
 o.data.shape_keys.update_tag()
 o.modifiers['CorrectiveSmooth'].show_viewport=smooth
 bpy.context.view_layer.update()
 mesh=o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
 assert len(mesh.vertices)==len(o.data.vertices)
 return np.array([mesh.vertices[i].co[:] for i in idx])
def diff(x,y):return np.percentile(1000*np.linalg.norm(x-y,axis=1),[50,95,100]).tolist()
report=dict(credit='Snow Rig (CC) Blender Foundation | studio.blender.org, CC BY 4.0, left hand sampled, masks and subdivision off',source='https://studio.blender.org/characters/snow/v5/',bones=names,bind=[np.array(rig.data.bones[n].matrix_local).tolist() for n in names],weights_max=weights.max(1).mean(),poses={})
o.data.calc_loop_triangles()
lookup={v:i for i,v in enumerate(idx)}
faces=np.array([[lookup[i] for i in tri.vertices] for tri in o.data.loop_triangles if all(i in lookup for i in tri.vertices)])
def volume(v,ff):
 edges=np.sort(np.vstack([ff[:,[0,1]],ff[:,[0,2]],ff[:,[1,2]]]),axis=1)
 e,n=np.unique(edges,axis=0,return_counts=True)
 rim=np.unique(e[n==1])
 a,b,c=(v[ff]-v[rim if len(rim) else np.unique(ff)].mean(0)).transpose(1,0,2)
 return abs(np.sum(np.cross(a,b)*c)/6)
def volumes(v):
 result=[]
 for h in range(0,15,3):
  zone=weights[:,[list(groups.values()).index(k) for k in names[h:h+3]]].sum(1)>.45
  ff=faces[zone[faces].all(1)]
  result.append(100*(volume(v,ff)/volume(p,ff)-1))
 return result
report['volume_note']='Fan to mean boundary per selected digit, signed volume proxy, delta % versus bind. Index, middle, pinky, ring, thumb. Disconnected boundaries and overlap bias values.'
report['drivers']=[dict(path=x.data_path,expression=x.driver.expression,targets=[v.targets[0].bone_target for v in x.driver.variables]) for x in o.data.shape_keys.animation_data.drivers if 'FingerBend' in x.data_path and '.L' in x.data_path]
for label in ['Flat','Relaxed','Folded','Fist']:
 a=bpy.data.actions['Hand '+label];rig.animation_data_create().action=a;rig.animation_data.action_slot=a.slots[0]
 bpy.context.scene.frame_set(int(a.frame_range[0]))
 bare=sample(True,False);keys=sample(False,False);full=sample(False,True)
 bones=[rig.pose.bones[n] for n in names]
 b=np.array([[*x.head,*x.tail] for x in bones])
 mats=np.array([np.array(rig.pose.bones[n].matrix@rig.data.bones[n].matrix_local.inverted()) for n in groups.values()])
 hard=np.einsum('vij,vj->vi',mats[weights.argmax(1)],np.c_[p,np.ones(len(p))])[:,:3]
 values={k.name:k.value for k in ks}
 ks[0].mute=True;o.data.shape_keys.update_tag();bpy.context.view_layer.update()
 mesh=o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
 one=np.array([mesh.vertices[i].co[:] for i in idx])
 mask=weights[:,list(groups.values()).index(names[12])]>.25
 report['poses'][label]=dict(volume_delta_pct={k:volumes(v) for k,v in [('weighted',bare),('finger',keys),('smooth',full)]},segments=b.tolist(),coefficients=values,local_rotation=[list(x.matrix_basis.to_quaternion()) for x in bones],head_to_surface_vertex_mm=(np.linalg.norm(full[None]-b[:,None,:3],axis=2).min(1)*1000).tolist(),bone_motion=diff(p,hard),weights_vs_rigid=diff(hard,bare),finger_keys=diff(keys,bare),smooth=diff(full,keys),thumb_base=diff(full[mask],bare[mask]),first_key_with_others=diff(one,full))
 print(label,values)
(t/'snow.json').write_text(json.dumps(report))
