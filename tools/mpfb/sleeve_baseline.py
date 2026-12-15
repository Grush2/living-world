"""Evaluate the untouched fit copies against the new, frozen control set."""
from pathlib import Path
import bpy,sys,math,json
from mathutils import Matrix
from mathutils.bvhtree import BVHTree
sys.path.insert(0,str(Path(__file__).parent))
sys.dont_write_bytecode=True
import deformation as lab
from sleeve_control import holdout,extra,apply_pose
from sleeve_probe import bands,weights
folder=Path(bpy.data.filepath).parent
assert folder.parent.name in ('fit01','fit04')
ob=bpy.data.objects
rig=next(o for o in ob if o.type=='ARMATURE')
objects=[ob[name] for name in ('Fixed','Body','Suit')]
for obj in objects:
    obj.hide_set(False)
samples={o.name:lab.measurement(o) for o in objects}
def tree(o):
    mesh=lab.ev(o)
    return BVHTree.FromPolygons([v.co for v in mesh.vertices],[p.vertices[:] for p in mesh.polygons])
zone={i for _,_,ids in bands(ob['Suit'].data,weights(ob['Suit'],rig)) for i in ids}
faces={p.index for p in ob['Suit'].data.polygons if zone.intersection(p.vertices)}
rows={}
def reset(settings):
    for bone in rig.pose.bones:
        bone.matrix_basis=Matrix.Identity(4)
    for key,(axis,angle) in settings.items():
        bone=rig.pose.bones[key]
        rot=bone.bone.matrix_local.to_3x3()
        bone.matrix_basis=(rot.inverted()@Matrix.Rotation(math.radians(angle),3,axis)@rot).to_4x4()
    bpy.context.view_layer.update()
for name,settings in [*holdout(),*extra()]:
    apply_pose(rig,reset,settings)
    row={k:s() for k,s in samples.items()}
    pairs=tree(ob['Body']).overlap(tree(ob['Suit']))
    row.update(pairs=len(pairs),local=sum(j in faces for i,j in pairs))
    rows[name]=row
dest=Path(sys.argv[sys.argv.index('--')+1])/(folder.parent.name+folder.name+'.json')
with dest.open('x') as output:
    json.dump(rows,output)
print(dest.name,[round(max(v[k]['max'] for v in rows.values()),3) for k in samples],sum(v['local'] for v in rows.values()))
