"""Blender background audit. Run after series.ps1, with its isolated environment."""
import hashlib, json, math, runpy, sys
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector, Matrix

here = Path(__file__).parent
sys.path.insert(0,str(here))
sys.dont_write_bytecode=True
from motions import frames, group
import deformation as lab

# Rebuild from the same presets. The solver finishes before it sees any new poses.
state=runpy.run_path(str(here/'build.py'))
out,rig,pose,scene=[state[k] for k in ('out','rig','pose','scene')]
skin,suit,eye=lab.skin,lab.cloth,lab.eye
second='--second' in lab.options
profile=state['profile']
old=out.parents[1]/('second' if second else 'final')/profile
if '--primary' not in lab.options:
    for f in ['plan.json','character.glb','metrics.json','diagnosis.json']:
        assert (old/f).read_bytes()==(out/f).read_bytes(), f
for ob in list(scene.objects):
    if ob.type=='MESH':
        ob.hide_render=ob not in (skin,suit,eye)
        ob.hide_set(ob.hide_render)
bpy.ops.wm.save_as_mainfile(filepath=str(out/'corrected.blend'),copy=True)
for ob in (lab.fixed,lab.before,lab.full4):
    ob.hide_set(False)

def gradient(ob):
    w=lab.weights(ob)
    a=np.array([[row.get(b.name,0) for b in rig.data.bones] for row in w])
    i,j=np.array([e.vertices[:] for e in ob.data.edges]).T
    diff=np.abs(a[i]-a[j]).sum(axis=1)/2
    return dict(error=float(abs(a.sum(axis=1)-1).max()), influences=max(map(len,w)),
                gradient=np.percentile(diff,[95,99,100]).tolist(), abrupt=int(sum(diff>.8)))

def rim_faces(mesh):
    counts={}
    for p in mesh.polygons:
        for edge in p.edge_keys:
            counts[edge]=counts.get(edge,0)+1
    rim={i for e,n in counts.items() if n==1 for i in e}
    return {p.index for p in mesh.polygons if rim.intersection(p.vertices)}

rim=rim_faces(suit.data)
dirs=[Vector((math.sin(i*math.pi/4),-math.cos(i*math.pi/4),z)).normalized()
      for z in (-.35,.35) for i in range(8)]
def visibility():
    a,c=lab.ev(skin),lab.ev(suit)
    t,u=state['tree'](a),state['tree'](c)
    pairs=t.overlap(u)
    found={}
    for i,j in pairs:
        if i in found:
            continue
        p=a.polygons[i]
        hits=set()
        depth=0
        # Probe face interiors as well as near each corner. Both meshes occlude.
        for point in [p.center]+[v.co.lerp(p.center,.08) for v in (a.vertices[k] for k in p.vertices)]:
            q,n,k,dist=u.find_nearest(point)
            signed=(point-q).dot(n)
            depth=max(depth,signed)
            if signed<=.0005:
                continue
            for index,d in enumerate(dirs):
                start=point+d*.00005
                if d.dot(p.normal)>.05 and not t.ray_cast(start,d)[0] and not u.ray_cast(start,d)[0]:
                    hits.add(index)
        found[i]=[round(depth*1000,3),sorted(hits),[round(x,5) for x in p.center]]
    return [[i,j,j in rim,*found[i]] for i,j in pairs]

# Relative volume of a fixed vertex cloud in the middle of each limb.
rest=lab.xyz(lab.fixed.data)
regions={}
for name in ['upperarm','lowerarm','thigh','calf']:
    for side in 'lr':
        bone=rig.data.bones[name+'_'+side]
        axis=np.array(bone.tail_local-bone.head_local)
        offset=rest-np.array(bone.head_local)
        along=offset@axis/(axis@axis)
        idx=(abs(along-.5)<.2)&(np.linalg.norm(offset-along[:,None]*axis,axis=1)<(.115 if name=='thigh' else .082))
        assert idx.sum()>8
        regions[bone.name]=idx
def volume(x):
    return {name:float(np.sqrt(abs(np.linalg.det(np.cov(x[idx].T))/np.linalg.det(np.cov(rest[idx].T)))) )
            for name,idx in regions.items()}

scene.render.engine='BLENDER_WORKBENCH'
scene.display.shading.color_type='MATERIAL'
scene.display.shading.light='STUDIO'
scene.display.render_aa='8'
scene.view_settings.view_transform='Standard'
scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'
cam=bpy.data.cameras.new('Audit')
camera=bpy.data.objects.new('Audit',cam)
scene.collection.objects.link(camera)
scene.camera=camera
cam.type='ORTHO'
def render(name,angle,center=(0,0,1),span=2.25,size=(560,760)):
    d=Vector((math.sin(math.radians(angle)),-math.cos(math.radians(angle)),.12))
    camera.location=Vector(center)+5*d
    camera.rotation_euler=(-d).to_track_quat('-Z','Y').to_euler()
    cam.ortho_scale=span
    scene.render.resolution_x,scene.render.resolution_y=size
    scene.render.filepath=str(out/(name+'.png'))
    bpy.ops.render.render(write_still=True)

conv=Matrix.Rotation(-math.pi/2,4,'X')
def points(ob):
    return [list(conv@ob.vertices[i].co) for i in range(0,len(ob.vertices),137)]
def snapshot():
    return dict(offset=rig.location.z,
        points={o.name:points(lab.ev(o)) for o in (skin,suit)},
        transforms={b.name:[list(v) for v in (conv@b.matrix@b.bone.matrix_local.inverted()@conv.inverted()).transposed()] for b in rig.pose.bones})

objects=[lab.full4,lab.fixed,lab.before,suit,skin]
samples={o.name:lab.measurement(o) for o in objects}
data=dict(weights={o.name:gradient(o) for o in objects},frames={},
          rest={o.name:points(o.data) for o in (skin,suit)},
          motion_sha=hashlib.sha256((here/'motions.py').read_bytes()).hexdigest())
poses={}
sequence=list(frames())
original_names={key for key,_ in sequence}
if '--sleeves' in lab.options:
    from sleeve_control import holdout,extra,apply_pose
    if second:
        from sleeve_probe import bands
        indices={i for _,_,ids in bands(suit.data,lab.weights(suit)) for i in ids}
        data['sleeve_faces']=[p.index for p in suit.data.polygons if indices.intersection(p.vertices)]
    sequence.extend(holdout())
    sequence.extend(extra())
    data['control_sha']=hashlib.sha256((here/'sleeve_control.py').read_bytes()).hexdigest()
for name,settings in sequence:
    if '--sleeves' in lab.options:
        apply_pose(rig,pose,settings)
    else:
        pose(settings)
    row={key:sample() for key,sample in samples.items()}
    row.update(group=group(name),pose=settings,volume=volume(lab.xyz(lab.ev(lab.fixed))),
               pairs=visibility())
    if name not in original_names:
        row['group']='fresh'
        if name.startswith('squat_twist'):
            row['group']='extra'
            if profile=='B' and second:
                render('video'+name,0,(0,0,1.35+rig.location.z),1.04,(800,800))
        if name.endswith('08'):
            render(name,20)
            render(name+'detail0',0,(0,0,1.35+rig.location.z),1.04,(800,800))
    data['frames'][name]=row
    if '--sleeves' in lab.options and profile=='B' and second and name.startswith(('reach','rise','swing','cross')):
        render('video'+name,0,(0,0,1.35+rig.location.z),1.04,(800,800))
    poses[name]=snapshot()
    if name in ('reference','lift5','diagonal5','rise06','walk04','reach5','flex5','knee_up5','turn5','balance5','back5','lean5','combo5'):
        render(name,0 if name=='reference' else 35)
    if profile=='B' and (name.startswith('walk') or name.startswith('lift')):
        render('anim'+name,55)
    if name in ('reference','lift5','rise06','diagonal5','reach5'):
        for angle in (0,90,180,270):
            render(name+'detail'+str(angle),angle,(0,0,1.35+rig.location.z),1.04,(800,800))
    if name=='reference':
        data['rest']=poses[name]['points']
(out/'study.json').write_text(json.dumps(data))
(out/'transfer.json').write_text(json.dumps(dict(rest=data['rest'],frames=poses)))
