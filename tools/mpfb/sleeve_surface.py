"""Read-only comparison against barycentric sampling. Never assign a candidate."""
from pathlib import Path
import bpy,json,sys,time,math,statistics
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
from sleeve_probe import diagnose,bands,weights
from sleeve_fit import proposal,collision_region,constrain,evaluate

folder=Path(bpy.data.filepath).parent
root=Path(sys.argv[sys.argv.index('--')+1])
rig=next(o for o in bpy.data.objects if o.type=='ARMATURE')
body,shirt,full,native=[bpy.data.objects[n] for n in ('Body','Suit','Fixed','Native')]
t=time.perf_counter()
diagnose(folder)
wc=weights(shirt,rig)
wn=weights(native,rig)
wb=weights(full,rig)
report={'diagnosis_seconds':time.perf_counter()-t}
t=time.perf_counter()
area=collision_region(folder,shirt.data)
patch=constrain(folder,shirt.data,wc,proposal(shirt.data,wc,True,area))
assert json.loads(json.dumps(patch))==json.loads((root/'loop'/(folder.name+'.json')).read_text())['patch']
report['correction_seconds']=time.perf_counter()-t
t=time.perf_counter()
evaluate(folder,patch)
report['verification_seconds']=time.perf_counter()-t
xyz=[v.co.copy() for v in full.data.vertices]
full.data.calc_loop_triangles()
visible=BVHTree.FromPolygons([v.co for v in body.data.vertices],[p.vertices[:] for p in body.data.polygons])
def gap(a,b):
    return sum(abs(a.get(k,0)-b.get(k,0)) for k in set(a)|set(b))/2
def bary(q,a,b,c):
    x,y,v=b-a,c-a,q-a
    xx,xy,yy=x.dot(x),x.dot(y),y.dot(y)
    d=xx*yy-xy*xy
    if d<1.e-18:
        raise ValueError('Degenerate triangle')
    u=(yy*v.dot(x)-xy*v.dot(y))/d
    w=(xx*v.dot(y)-xy*v.dot(x))/d
    return [1-u-w,u,w]
sample=[]
for side in ('l','r'):
    bone='upperarm_'+side
    triangles=[tuple(p.vertices) for p in full.data.loop_triangles
               if min(wb[j].get(bone,0) for j in p.vertices)>.32 and
               all(visible.find_nearest(xyz[j])[3]<1.e-5 for j in p.vertices)]
    tree=BVHTree.FromPolygons(xyz,triangles,all_triangles=True)
    for k,layer,ids in bands(shirt.data,wc):
        if bone!=k:
            continue
        for i in ids:
            if i not in patch:
                continue
            v=shirt.data.vertices[i].co
            q,n,index,distance=tree.find_nearest(v)
            if distance>.035:
                continue
            tri=triangles[index]
            coeff=bary(q,*[xyz[j] for j in tri])
            values={}
            for j,f in zip(tri,coeff):
                for key,w in wb[j].items():
                    if key.endswith('_'+('l' if side=='r' else 'r')):
                        continue
                    values[key]=values.get(key,0)+w*max(0,f)
            values=dict(sorted(values.items(),key=lambda x:-x[1])[:4])
            target={k:x/sum(values.values()) for k,x in values.items()}
            alpha=(1-distance/.035)*(1-layer/8)
            blend={k:wc[i].get(k,0)*(1-alpha)+target.get(k,0)*alpha for k in set(wc[i])|set(target)}
            blend=dict(sorted(blend.items(),key=lambda x:(-x[1],x[0]))[:4])
            preview={k:v/sum(blend.values()) for k,v in blend.items()}
            sample.append(dict(index=i,triangle=tri,bary=coeff,distance_mm=distance*1000,
                initial=gap(wc[i],target),selected=gap(patch[i],target),interpolated=gap(preview,target),
                native_count=len(wn[i]),native=gap(wn[i],target),influences=len(preview)))
report['sample']=sample
report['summary']={k:round(statistics.median(x[k] for x in sample),5) for k in
                   ['initial','selected','interpolated','distance_mm','native']}
report['over4']=sum(x['native_count']>4 for x in sample)
print(folder.name,len(sample),report['summary'],report['over4'],[round(report[k],4) for k in list(report)[:3]])
(root/(folder.name+'.surface.json')).write_text(json.dumps(report,indent=2))

# Same orthographic scale for each before/after pair. Frame the whole figure.
scene=bpy.context.scene
scene.render.engine='BLENDER_WORKBENCH'
scene.display.shading.color_type='MATERIAL'
scene.display.shading.light='STUDIO'
scene.render.film_transparent=True
scene.render.image_settings.file_format='PNG'
scene.render.image_settings.color_mode='RGBA'
scene.display.render_aa='8'
scene.view_settings.view_transform='Standard'
cam=bpy.data.cameras.new('Scale')
camera=bpy.data.objects.new('Scale',cam)
scene.collection.objects.link(camera)
scene.camera=camera
cam.type='ORTHO'
cam.ortho_scale=2.25
scene.render.resolution_percentage=100
scene.render.resolution_x=scene.render.resolution_y=900
if folder.name=='B':
    from deformation import assign
    transfer=json.loads((folder/'study.json').read_text())['frames']
    for version in ('before','after'):
        if version=='after':
            import deformation
            deformation.rig=rig
            assign(shirt,patch)
        for label in ('reach5','rise06'):
            for p in rig.pose.bones:
                p.matrix_basis=Matrix.Identity(4)
            for key,(axis,angle) in transfer[label]['pose'].items():
                p=rig.pose.bones[key]
                r=p.bone.matrix_local.to_3x3()
                p.matrix_basis=(r.inverted()@Matrix.Rotation(math.radians(angle),3,axis)@r).to_4x4()
            bpy.context.view_layer.update()
            for view,az,el in [('front',0,0),('side',90,0),('diagonal',45,0),('iso',45,35)]:
                d=Vector((math.sin(math.radians(az)),-math.cos(math.radians(az)),math.tan(math.radians(el)))).normalized()
                camera.location=Vector((0,0,.92))+d*5
                camera.rotation_euler=(-d).to_track_quat('-Z','Y').to_euler()
                scene.render.filepath=str(root/'scale'/(version+label+view+'.png'))
                bpy.ops.render.render(write_still=True)
