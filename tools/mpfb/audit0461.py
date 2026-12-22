"""Blender background audit. No source .blend writes."""
import bpy,sys,json,math
from pathlib import Path
from mathutils import Matrix,Vector
from mathutils.bvhtree import BVHTree
r,d=map(Path,sys.argv[-2:])
t=d/'technical'
data=json.loads((t/'profiles.json').read_text())
bank=json.loads((t/'bank.json').read_text())
motion=json.loads((r/'motion.json').read_text())['frames']
C=Matrix.Rotation(math.pi/2,4,'X')
out=[]
for p in 'ABC':
 bpy.ops.wm.read_factory_settings(use_empty=True)
 bpy.ops.import_scene.gltf(filepath=str(r/'godot'/(p+'fitted.glb')))
 obj=bpy.data.objects['Fixed'];rig=obj.find_armature()
 assert len(rig.pose.bones)==53
 rest={b.name:b.matrix_local.copy() for b in rig.data.bones}
 families=['index','middle','pinky','ring','thumb']
 group={x.index:x.name for x in obj.vertex_groups}
 labels=[group[max(v.groups,key=lambda a:a.weight).group] for v in obj.data.vertices]
 tris=[tuple(f.vertices) for f in obj.data.polygons]
 def digit(i):
  n=labels[i].split('_')[0]
  return n if n in families else '-'
 faces={n:[x for x in tris if all(digit(i)==n for i in x)] for n in families}
 edges=[(e.vertices[0],e.vertices[1],e.calc_length() if hasattr(e,'calc_length') else (obj.data.vertices[e.vertices[0]].co-obj.data.vertices[e.vertices[1]].co).length) for e in obj.data.edges if any(digit(i)!='-' for i in e.vertices)]
 for pose in bank:
  key='bar_12' if pose=='29' else 'walk_6'
  matrices={n:Matrix(v).transposed() for n,v in motion[key]['transforms'].items()}
  for i,s in enumerate('rl'):
   hand=matrices['hand_'+s]
   if pose=='29':hand=Matrix(data['bar'][key+'staffr']['wrist'][i])@hand
   bones=['hand_'+s]+[f'{name}_0{j}_{s}' for name in families for j in (1,2,3)]
   for name,f in zip(bones,data['poses'][s+pose]['local']):matrices[name]=hand@Matrix(f)
  for b in rig.pose.bones:
   target=C@matrices[b.name]@C.inverted()@rest[b.name]
   if b.parent:
    parent=b.parent.name
    target=rest[b.name].inverted()@rest[parent]@(C@matrices[parent]@C.inverted()@rest[parent]).inverted()@target
   else:target=rest[b.name].inverted()@target
   b.matrix_basis=target
  for k in obj.data.shape_keys.key_blocks[1:]:
   k.value=json.loads((r/(p+'.json')).read_text())['channels'][key][k.name]
  bpy.context.view_layer.update()
  verts=[v.co.copy() for v in obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices]
  ratios=[(verts[a]-verts[b]).length/l for a,b,l in edges if l>.001]
  trees=[BVHTree.FromPolygons(verts,faces[n],all_triangles=True) for n in families]
  overlaps={families[i]+'-'+families[j]:len(trees[i].overlap(trees[j])) for i in range(5) for j in range(i)}
  err=max(((C.inverted()@b.matrix@rest[b.name].inverted()@C).translation-matrices[b.name].translation).length*1000 for b in rig.pose.bones)
  out.append(dict(profile=p,pose=pose,frame=key,max_ratio=max(ratios),bad_edges=sum(x>3 for x in ratios),overlap=overlaps,skin_translation_mm=err))
  print('HAND',p,pose,round(max(ratios),2),sum(overlaps.values()),round(err,5))
(t/'blender.json').write_text(json.dumps(out))
