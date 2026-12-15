"""Дополнение к сборке family.ps1. Порядок вершин полотнищ задан в v03_build."""
import sys,json,hashlib,math
from pathlib import Path
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
sys.dont_write_bytecode=True
here=Path(__file__).parent
sys.path.insert(0,str(here))
import deformation as lab
from outfit_parts import resolve

root=Path(sys.argv[-1])
dest=root/'loose'
dest.mkdir(exist_ok=True)
def read(p):
    return json.loads(p.read_text(encoding='utf8'))

def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

catalog=read(here/'outfits.json')
frames=read(root/'build/motion.json')['frames']
cfg=catalog['sets']['base']['loose']
# Общая кривая клипа, без расчёта столкновений на стороне клиента.
curve={k:max(0.,(32*a+65*b-16)/49) if k.startswith(cfg['clip']) else 0.
       for k,f in frames.items() for a,b in [f['bend']]}
(dest/'curve.json').write_text(json.dumps(curve,indent=2))
panels=[np.arange(cfg['rows']*cfg['columns']).reshape(cfg['rows'],-1)+cfg['start']+
        j*cfg['rows']*cfg['columns'] for j in cfg['panels']]
rear=np.concatenate(panels).ravel()
conv=Matrix.Rotation(-math.pi/2,4,'X')
tests={}
results={}

def pose(label):
    frame=frames[label]
    if cfg['independent'] in wrap.data.shape_keys.key_blocks:
        wrap.data.shape_keys.key_blocks[cfg['independent']].value=curve[label]
    for name in ('Wrap','Cord'):
        for i,key in enumerate(('Bend32','Bend65')):
            objects[name].data.shape_keys.key_blocks[key].value=frame['bend'][i]
    ts={n:conv.inverted()@Matrix(c).transposed()@conv for n,c in frame['transforms'].items()}
    for b in rig.pose.bones:
        local=b.bone.matrix_local
        parent=ts[b.parent.name] if b.parent else Matrix.Identity(4)
        b.matrix_basis=local.inverted()@parent.inverted()@ts[b.name]@local
    bpy.context.view_layer.update()
    return ts

def correct():
    # Смещение ряда в пространстве позы переводим обратно в локальные координаты формы.
    ts=pose(cfg['pose'])
    xyz=lab.xyz(lab.ev(wrap))
    weights=lab.weights(wrap)
    key=(wrap.data.shape_keys.key_blocks[cfg['key']] if stage=='loose' else
         wrap.shape_key_add(name=cfg['independent'],from_mix=False))
    h=cfg['hinge']
    for panel in panels:
        center=xyz[panel].mean(axis=1)
        for row in panel[h+1:]:
            dy=center[h,1]-xyz[row,1].mean()
            for i in row:
                mix=sum(w*np.array(ts[n])[:3,:3] for n,w in weights[i].items())
                key.data[int(i)].co+=Vector(np.linalg.solve(mix,[0,dy,0]))
    wrap.data.update()
    pose('reference')

def tree(mesh):
    return BVHTree.FromPolygons([v.co for v in mesh.vertices],[p.vertices[:] for p in mesh.polygons])

def sample(label):
    pose(label)
    mesh=lab.ev(wrap)
    p=lab.xyz(mesh)
    hits=tree(mesh).overlap(tree(lab.ev(objects['Fixed'])))
    d=p[panels[-1][-1]].mean(axis=0)-p[panels[-1][cfg['hinge']]].mean(axis=0)
    return dict(angle=round(math.degrees(math.atan2(d[1],-d[2])),3),hits=len(hits),
                rear=sum(i in back_faces for i,j in hits),peak=sample_edges()['max'],
                belt=hashlib.sha256(p[np.concatenate([panel[:cfg['hinge']+1] for panel in panels])].tobytes()).hexdigest(),
                shape=hashlib.sha256(p.tobytes()).hexdigest())

def export(name):
    pose('reference')
    bpy.ops.object.select_all(action='DESELECT')
    for n in parts+['Human.rig']:
        objects[n].select_set(True)
    bpy.context.view_layer.objects.active=rig
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(dest/(name+'.blend')),copy=True)
    file=dest/(name+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(file),export_format='GLB',use_selection=True,
                              export_animations=False,export_extras=False)
    return sha(file)

for path in sorted((root/'recipes').glob('*.json')):
    name=path.stem
    recipe=read(path)
    parts=resolve(catalog,recipe)
    model=read(root/'manifests'/('model_'+name+'.json'))
    tests[name+' parts']=set(parts)==set(model['parts'])
    tests[name+' source']=model['sha']==sha(root/'build'/(name+'.glb'))
    if not name.endswith('base'):
        continue
    for stage in ['before','rigid','loose','drop','repeat']:
        bpy.ops.wm.open_mainfile(filepath=str(root/'build'/(name+'.blend')),use_scripts=False)
        objects=bpy.data.objects
        rig=lab.rig=objects['Human.rig']
        wrap=objects['Wrap']
        assert len(wrap.data.vertices)==rear.max()+1 and not wrap.modifiers[-1].use_deform_preserve_volume
        indices=set(rear)
        back_faces={p.index for p in wrap.data.polygons if p.vertices[0] in indices}
        sample_edges=lab.measurement(wrap)
        if stage=='rigid':
            for group in wrap.vertex_groups:
                group.remove(rear.tolist())
            wrap.vertex_groups['pelvis'].add(rear.tolist(),1.,'REPLACE')
        elif stage!='before':
            correct()
        if stage=='repeat':
            tests[name+' repeat']=export(stage+name)==results['drop'+name]['sha']
            continue
        key=stage+name
        data=results[key]=dict(frames={})
        if stage!='before':
            data['sha']=export(key)
        tests[key+' weights']=all(0<len(w)<=4 and abs(sum(w.values())-1)<.0001 for w in lab.weights(wrap))
        for label in frames:
            if stage=='rigid' and label not in model['frames']:
                continue
            row=data['frames'][label]=sample(label)
            tests[key+' stretch '+label]=row['peak']<=3
            tests[key+' contact '+label]=row['hits']==0
            if stage in ('loose','drop'):
                old=results['before'+name]['frames'][label]
                tests[key+' belt '+label]=row['belt']==old['belt']
                if not (frames[label]['bend'][1] if stage=='loose' else curve[label]):
                    tests[key+' unchanged '+label]=row['shape']==old['shape']
        print(key,data['frames']['rise06'],flush=True)
    tests[name+' vertical']=abs(results['drop'+name]['frames']['rise06']['angle'])<1
    (dest/'report.json').write_text(json.dumps(dict(catalog=catalog,results=results,checks=tests),indent=2))
