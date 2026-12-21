"""Isolate shoulder pose and weight contributions on immutable full-body sources."""
import sys,json
from pathlib import Path
import bpy
from mathutils import Matrix
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
import deformation as lab

base,old,out=map(Path,sys.argv[-3:])
frames=json.loads((old/'motion.json').read_text())['frames']
conv=Matrix.Rotation(-1.57079632679,4,'X')
result={}
for p in 'ABC':
    bpy.ops.wm.open_mainfile(filepath=str(base/'loose'/('drop'+p+'base.blend')),use_scripts=False)
    body=bpy.data.objects['Fixed']
    rig=lab.rig=bpy.data.objects['Human.rig']
    weights=lab.weights(body)
    measure=lab.measurement(body)
    for k in ['raise120','armsR12','cross08','swing03','swing09']:
        ts={n:conv.inverted()@Matrix(c).transposed()@conv for n,c in frames[k]['transforms'].items()}
        def apply(mode):
            for b in rig.pose.bones:
                n=b.name
                rest=b.bone.matrix_local
                parent=ts[b.parent.name] if b.parent else Matrix.Identity(4)
                b.matrix_basis=rest.inverted()@parent.inverted()@ts[n]@rest
            side='l' if k=='raise120' else 'r'
            clav=rig.pose.bones['clavicle_'+side]
            arm=rig.pose.bones['upperarm_'+side]
            target=arm.matrix_basis.copy()
            if mode=='fixed':
                clav.matrix_basis=Matrix.Identity(4)
            if mode in ('share','counter'):
                # Rotate the clavicle through 20% of the upper-arm rotation, preserving arm direction.
                r=arm.bone.matrix_local.to_3x3()
                part=r@Matrix.Identity(3).lerp(target.to_3x3(),.2)@r.inverted()
                c=clav.bone.matrix_local.to_3x3()
                if mode=='counter':
                    part=c@Matrix.Identity(3).lerp(clav.matrix_basis.to_3x3().inverted(),.65)@c.inverted()
                clav.matrix_basis=clav.matrix_basis@(c.inverted()@part@c).to_4x4()
                arm.matrix_basis=(r.inverted()@part.inverted()@r).to_4x4()@target
            bpy.context.view_layer.update()
            m=measure()
            edge=body.data.edges[m['edge']]
            m.update(weights=[weights[i] for i in edge.vertices],rest_mm=edge_length(edge),
                     angle=clav.matrix_basis.to_quaternion().angle,arm_axis=list(arm.vector.normalized()))
            return m
        def edge_length(edge):
            a,b=edge.vertices
            return (body.data.vertices[a].co-body.data.vertices[b].co).length*1000
        result[p+k]={m:apply(m) for m in ['original','fixed','share','counter']}
(out/'shoulder.json').write_text(json.dumps(result,indent=2))
