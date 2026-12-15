"""Read back the candidate delivery meshes from a saved copy, without saving."""
import bpy, hashlib, json
from pathlib import Path
base=Path(bpy.data.filepath).parent
metrics=json.loads((base/'metrics.json').read_text())
rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
assert {b.name:[b.parent.name if b.parent else '',list(b.head_local),list(b.tail_local)] for b in rig.data.bones}==metrics['bones']
for name in ['Body','Suit']:
    ob=bpy.data.objects[name]
    coords=[tuple(v.co) for v in ob.data.vertices]
    assert hashlib.sha256(json.dumps(coords).encode()).hexdigest()==metrics['meshes'][name]['coords']
    rows=[{ob.vertex_groups[g.group].name:g.weight for g in v.groups
           if g.weight>0 and ob.vertex_groups[g.group].name in rig.data.bones} for v in ob.data.vertices]
    assert hashlib.sha256(json.dumps(rows,sort_keys=True).encode()).hexdigest()==metrics['meshes'][name]['weights']
    assert any(m.type=='ARMATURE' and m.object==rig for m in ob.modifiers)
print('READBACK PASS',base)
