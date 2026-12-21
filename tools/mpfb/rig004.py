"""Audit approved Blender sources before building the shared motion library."""
import sys, json, hashlib
from pathlib import Path
import bpy
from mathutils import Matrix

def audit(base, root):
    contract=json.loads((base/'manifests/contract.json').read_text())
    rows={}
    for profile in 'ABC':
        source=base/'loose'/('drop'+profile+'base.blend')
        bpy.ops.wm.open_mainfile(filepath=str(source),use_scripts=False)
        rig=bpy.data.objects['Human.rig']
        bones=rig.data.bones
        skin=bpy.data.objects['Fixed']
        errors=[]
        for b in bones:
            ref=contract['bones'][b.name]
            assert ref['parent']==(b.parent.name if b.parent else None)
            assert Matrix(ref['rest'])==b.matrix_local
            assert b.length>0 and b.matrix_local.to_3x3().is_orthogonal and abs(b.matrix_local.determinant()-1)<1e-5
            if b.name.endswith('_l'):
                other=bones[b.name[:-1]+'r']
                for x,y in [(b.head_local,other.head_local),(b.tail_local,other.tail_local)]:
                    errors.append((x-Matrix.Diagonal((-1,1,1))@y).length)
        assert len(bones)==len(contract['bones'])==53 and rig.matrix_world==Matrix.Identity(4)
        weights=[[g.weight for g in v.groups if skin.vertex_groups[g.group].name in bones and g.weight>0] for v in skin.data.vertices]
        info=dict(hash=hashlib.sha256(source.read_bytes()).hexdigest(),symmetry=max(errors),
            vertices=len(weights),influences=max(map(len,weights)),error=max(abs(sum(w)-1) for w in weights),
            scale=bpy.context.scene.unit_settings.scale_length,shoe=min(v.co.z for v in bpy.data.objects['Leather'].data.vertices))
        print(profile,info,flush=True)
        rows[profile]=info
    (root/'audit.json').write_text(json.dumps(rows,indent=2))

if __name__=='__main__':
    audit(*map(Path,sys.argv[-2:]))
