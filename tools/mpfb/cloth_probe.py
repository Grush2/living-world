"""Вариант B. Проба Blender Cloth на профиле B без изменения исходного файла."""
import bpy,sys,json,time,math
from pathlib import Path
from mathutils import Matrix
from mathutils.bvhtree import BVHTree
import numpy as np
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
import deformation as lab
import garment_fit as fit

root=Path(sys.argv[-1])
o=bpy.data.objects
rig=lab.rig=o['Human.rig']
body=o['Fixed']
frames=json.loads((root.parent/'MPFB-003.3/motion.json').read_text())['frames']
conv=Matrix.Rotation(-math.pi/2,4,'X')
scene=bpy.context.scene
scene.render.fps=24
def make(name,points,faces,weights,shade):
    data=bpy.data.meshes.new(name)
    data.from_pydata(points,[],faces)
    data.update()
    ob=bpy.data.objects.new(name,data)
    scene.collection.objects.link(ob)
    ob.parent=rig
    for i,w in enumerate(weights):
        for bone,val in w.items():
            if val:
                (ob.vertex_groups.get(bone) or ob.vertex_groups.new(name=bone)).add([i],val,'REPLACE')
    ob.modifiers.new('Follow','ARMATURE').object=rig
    data.materials.append(o['Wrap'].active_material)
    tint=data.color_attributes.new(name='Art',type='FLOAT_COLOR',domain='POINT')
    for i,v in enumerate(tint.data):
        v.color=(.36*shade[i],.082*shade[i],.05*shade[i],1.)
    for p in data.polygons:
        p.use_smooth=True
    return ob

def grid(n,rows):
    return [(i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j)
            for i in range(rows-1) for j in range(n)]
fit.skirt(body,make,grid,lambda *args:None,.65)
skirt=o['Hem']
body.modifiers.new('Contact','COLLISION')
body.collision.thickness_outer=.004
pin=skirt.vertex_groups.new(name='Pin')
pin.add(list(range(128)),1.,'REPLACE')
cloth=skirt.modifiers.new('Fabric','CLOTH')
cloth.settings.vertex_group_mass='Pin'
cloth.settings.quality=7
cloth.settings.mass=.22
cloth.settings.bending_stiffness=.4
cloth.collision_settings.use_collision=True
cloth.collision_settings.distance_min=.006
cloth.collision_settings.collision_quality=4
labels=['reference']*10+['pace%03d'%((12+i)%48) for i in range(48)]
cloth.point_cache.frame_end=len(labels)
for i,label in enumerate(labels,1):
    ts={n:conv.inverted()@Matrix(c).transposed()@conv for n,c in frames[label]['transforms'].items()}
    for b in rig.pose.bones:
        m=b.bone.matrix_local
        b.matrix_basis=m.inverted()@(ts[b.parent.name].inverted() if b.parent else Matrix.Identity(4))@ts[b.name]@m
        for path in ('location','rotation_quaternion' if b.rotation_mode=='QUATERNION' else 'rotation_euler','scale'):
            b.keyframe_insert(data_path=path,frame=i)
def tree(ob):
    m=lab.ev(ob)
    return BVHTree.FromPolygons([v.co for v in m.vertices],[p.vertices[:] for p in m.polygons])

measure=lab.measurement(skirt)
data=[]
samples=[]
start=time.perf_counter()
for i,label in enumerate(labels,1):
    scene.frame_set(i)
    p=lab.xyz(lab.ev(skirt))
    assert np.isfinite(p).all()
    data.append(dict(label=label,hits=len(tree(body).overlap(tree(skirt))),peak=measure()['max']))
    samples.append(p)
    if label=='pace024':
        snapshot=p.copy()
        local=np.array(conv.inverted()@Matrix(frames[label]['transforms']['pelvis']).transposed()@conv)
elapsed=time.perf_counter()-start
np.save(root/'pilot/cloth.npy',np.array(samples,dtype=np.float32))
(root/'pilot/cloth.json').write_text(json.dumps(dict(seconds=elapsed,samples=data),indent=2))
# Один срез рассчитанного движения для сравнения в Godot, привязанный к тазу.
skirt.modifiers.remove(cloth)
body.modifiers.remove(body.modifiers[-1])
for b in rig.pose.bones:
    b.matrix_basis=Matrix.Identity(4)
rig.animation_data_clear()
skirt.vertex_groups['spine_01'].remove(list(range(len(snapshot))))
skirt.vertex_groups['pelvis'].add(list(range(len(snapshot))),1.,'REPLACE')
for v,p in zip(skirt.data.vertices,(snapshot-local[:3,3])@local[:3,:3]):
    v.co=p
skirt.data.update()
bpy.ops.object.select_all(action='DESELECT')
for ob in [body,skirt,rig,o['EyeMesh'],o['Hair'],o['Leather'],o['Features']]:
    ob.hide_set(False)
    ob.select_set(True)
bpy.context.view_layer.objects.active=rig
bpy.ops.export_scene.gltf(filepath=str(root/'godot/cloth.glb'),export_format='GLB',use_selection=True,export_animations=False,export_extras=False)
