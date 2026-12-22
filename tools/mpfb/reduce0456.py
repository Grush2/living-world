"""Blender background, imported neutral points -> indexed LOD3 retaining BAT/VAT addresses."""
import sys,json,time,hashlib
from pathlib import Path
import bpy,bmesh,numpy as np
from mathutils.kdtree import KDTree

q=Path(sys.argv[-1])
prev=q.parent/'lod_review'
out=q/'technical'
budget=dict(Fixed=280,Hair=56,Cap=40,Vest=78,Leather=48,Wrap=38,Cord=12,EyeMesh=8,Features=10,Hem=80 if "--dense-hem" not in sys.argv else 240,Cape=72)
def collapse(p,f,goal):
    me=bpy.data.meshes.new("neutral")
    me.from_pydata(p.tolist(),[],f.tolist())
    bm=bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm,verts=bm.verts[:],dist=.00001)
    bm.to_mesh(me)
    bm.free()
    ob=bpy.data.objects.new("reduce",me)
    bpy.context.collection.objects.link(ob)
    mod=ob.modifiers.new('lod3','DECIMATE')
    mod.ratio=goal/len(me.polygons)
    mod.use_collapse_triangulate=True
    result=ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    tree=KDTree(len(p))
    for j,x in enumerate(p):tree.insert(x,j)
    tree.balance()
    refs=np.array([tree.find(v.co)[1] for v in result.vertices])
    faces=refs[np.array([list(x.vertices) for x in result.polygons])]
    a,b,c=p[faces].transpose(1,0,2)
    faces=faces[np.linalg.norm(np.cross(b-a,c-a),axis=1)>1e-12]
    faces=faces[np.unique(np.sort(faces,axis=1),axis=0,return_index=True)[1]]
    ids,index=np.unique(faces.ravel(),return_inverse=True)
    assert len(faces)>0 and ids.min()>=0 and ids.max()<len(p) and np.isfinite(p[ids]).all()
    bpy.data.objects.remove(ob,do_unlink=True)
    bpy.data.meshes.remove(me)
    return np.r_[len(ids),ids,index].astype('<i4').tobytes(),len(faces)

stats={}
start=time.perf_counter()
for key,(name,n,t) in json.loads((prev/'technical/source.json').read_text()).items():
    raw=(prev/'intermediate'/(key+'.raw')).read_bytes()
    p=np.frombuffer(raw,'<f4',n*3).reshape(-1,3)
    f=np.frombuffer(raw,'<i4',offset=n*12).reshape(-1,3)
    blob,tris=collapse(p,f,budget[name])
    assert blob==collapse(p,f,budget[name])[0]
    (out/(key+'3.lod')).write_bytes(blob)
    stats[key]=[name,t,tris,hashlib.sha256(blob).hexdigest()]
    print(name,tris,flush=True)
(out/'maps.json').write_text(json.dumps(dict(stats=stats,seconds=time.perf_counter()-start)))

