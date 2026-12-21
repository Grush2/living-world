"""Small offline Blender Cloth test on exported B surfaces, no source changes."""
import bpy,sys,json,time
from pathlib import Path
import numpy as np
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
from contacts041 import read,load,skin,tree

src,dest=map(Path,sys.argv[-2:])
frames=read(src/'motion.json')['frames']
data=read(src/'B.json')
keys=['walk_'+str(i) for i in range(25)]
def animated(name,mesh):
    seq=[skin(mesh,frames[k]['transforms'],data['channels'][k])[:,[0,2,1]]*[1,-1,1] for k in keys]
    # Weld split normals at coincident positions for the physics surface.
    _,idx,ids=np.unique(seq[0].round(5),axis=0,return_index=True,return_inverse=True)
    tri=ids.ravel()[mesh['tri']]
    tri=tri[np.all(np.diff(np.sort(tri,axis=1),axis=1)>0,axis=1)]
    geo=bpy.data.meshes.new(name)
    geo.from_pydata(seq[0][idx].tolist(),[],tri.tolist())
    ob=bpy.data.objects.new(name,geo)
    bpy.context.collection.objects.link(ob)
    ob.shape_key_add(name='Basis')
    for i,coords in enumerate(seq[1:],2):
        form=ob.shape_key_add(name=str(i),from_mix=False)
        form.data.foreach_set('co',coords[idx].astype('f').ravel())
        for frame,value in [(i-1,0),(i,1),(i+1,0)]:
            form.value=value
            form.keyframe_insert('value',frame=frame)
    return ob,tri,[x[idx] for x in seq]

bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.render.fps=24
file=src/'godot/Bfitted.glb'
body,bt,bs=animated('Body',load(file,'Fixed'))
body.modifiers.new('Body','COLLISION')
body.collision.thickness_outer=.004
cloth,ct,cs=animated('Wrap',load(file,'Wrap'))
pin=cloth.vertex_groups.new(name='Waist')
pin.add(np.flatnonzero(cs[0][:,2]>cs[0][:,2].max()-.035).tolist(),1.,'REPLACE')
sim=cloth.modifiers.new('Offline','CLOTH')
sim.settings.quality=5
sim.settings.vertex_group_mass=pin.name
sim.collision_settings.distance_min=.004
sim.point_cache.frame_end=len(keys)
report={}
records=[]
start=time.perf_counter()
for i,k in enumerate(keys):
    scene.frame_set(i+1)
    deps=bpy.context.evaluated_depsgraph_get()
    def evaluated(obj):
        return np.array([v.co[:] for v in obj.evaluated_get(deps).data.vertices])
    surf=tree(evaluated(body),bt)
    q=evaluated(cloth)
    assert np.isfinite(q).all()
    records.append(q)
    report[k]=[len(surf.overlap(tree(x,ct))) for x in (cs[i],q)]+[float(np.linalg.norm(q-cs[i],axis=1).max())]
buf=np.array(records,dtype='<f2').tobytes()
(dest/'cloth.bin').write_bytes(buf)
(dest/'cloth.json').write_text(json.dumps(dict(seconds=time.perf_counter()-start,bytes=len(buf),frames=report),indent=2))
print(report['walk_6'],report['walk_24'])
