"""Диагностические профили поверх неизменённого результата outfits.ps1."""
import sys,json,time,shutil,hashlib,struct
from pathlib import Path
from math import sin,cos,pi
import bpy
import numpy as np
from mathutils import Matrix,Vector
from mathutils.bvhtree import BVHTree
sys.dont_write_bytecode=True
here=Path(__file__).parent
sys.path.insert(0,str(here))
import deformation as lab
from outfit_parts import resolve

root,base=map(Path,sys.argv[-3:-1])
profile=sys.argv[-1]
fit='--fit' in sys.argv
hybrid='--hybrid' in sys.argv
layered='--layers' in sys.argv
heads='--heads' in sys.argv
if heads:
    assert layered and hybrid and fit and (root/(profile+'.json')).exists()
if layered:
    import layer_fit
    lower={}
pilot='--local' in sys.argv
if '--crop-only' in sys.argv:
    assert profile=='B' and hybrid and fit and not pilot and (root/'B.json').exists()
if hybrid:
    import garment_controls,drape
if fit:
    import garment_fit as tailoring
def read(path):
    return json.loads(path.read_text(encoding='utf8'))
def save(path,obj):
    path.write_text(json.dumps(obj,indent=2),encoding='utf8')
catalog=read(here/'outfits.json')
styles=read(here/'garments.json')
cache_mode='--cache' in sys.argv
library='--library' in sys.argv
hands='--hands' in sys.argv
stable='--stable' in sys.argv
alternative='--alternative' in sys.argv
probe='--probe043' in sys.argv
if alternative:
    import forms043
    assert stable
if stable:assert hands
if hands:
    prior=base.parent/('ART-PIPE-004.1/full' if stable else 'MPFB-004/v3')
    previous=read(prior/(profile+'.json'))['models']
    historical=read(prior/'motion.json')['frames']
if library:
    import clips004
    assert cache_mode and layered and hybrid and fit
    styles={k:v for k,v in styles.items() if k not in ('hat','crop')}
if cache_mode:
    import garment_cache
    if not library:
        styles['flared']=dict(styles['skirt'],length=.56)
frames=read(base/'build/motion.json')['frames']
curve=read(base/'loose/curve.json')
contract=read(base/'manifests/contract.json')
labels=['reference','raise120','elbow','turn5','head','stride']+[k for k in frames if k.startswith(('rise','walk','knee_up'))]
conv=Matrix.Rotation(-pi/2,4,'X')
tests={}
models={}
def clip(t):
    return max(0.,min(1.,t))

def mesh(name,points,faces,weights,shade):
    data=bpy.data.meshes.new(name)
    data.from_pydata(points,[],faces)
    data.update()
    assert not data.validate()
    ob=bpy.data.objects.new(name,data)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent=rig
    ob.modifiers.new('Follow','ARMATURE').object=rig
    mat=objects['Wrap'].active_material.copy()
    mat.name=name+'Dye'
    data.materials.append(mat)
    layer=data.color_attributes.new(name='Art',type='FLOAT_COLOR',domain='POINT')
    for i,w in enumerate(weights):
        for bone,val in w.items():
            if val>0:
                g=ob.vertex_groups.get(bone) or ob.vertex_groups.new(name=bone)
                g.add([i],val,'REPLACE')
        layer.data[i].color=(*[c*shade[i] for c in style['color']],1.)
    for face in data.polygons:
        face.use_smooth=True
    return ob

def vest():
    # Сглаживаем только направление отступа, чтобы соседние нормали не сжимали короткие рёбра.
    verts=body.data.vertices
    weights=lab.weights(body)
    def inside(p):
        x,y,z=p.center
        return .977<z<1.472 and abs(x)<.159 and (z<1.414 or abs(x)>.071)
    faces=[p.vertices[:] for p in body.data.polygons if inside(p)]
    ids=sorted(set(i for f in faces for i in f))
    local={v:i for i,v in enumerate(ids)}
    normals=np.array([v.normal[:] for v in verts])
    a,b=np.array([e.vertices[:] for e in body.data.edges]).T
    for _ in range(4):
        sums=normals.copy()
        np.add.at(sums,a,normals[b])
        np.add.at(sums,b,normals[a])
        normals=sums/np.maximum(np.linalg.norm(sums,axis=1)[:,None],1e-8)
    return mesh('Vest',[verts[i].co+.008*Vector(normals[i]) for i in ids],
        [[local[i] for i in f] for f in faces],[weights[i] for i in ids],
        [1.32 if verts[i].co.z<1.027 else 1. for i in ids])

def grid(n,rows,closed=True):
    return [(i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j)
            for i in range(rows-1) for j in range(n if closed else n-1)]

def morph(ob,deltas):
    uv=ob.data.uv_layers.new(name='Local')
    for loop in ob.data.loops:
        i=loop.vertex_index
        uv.data[loop.index].uv=(i%64/64,i//64/24)
    ob.shape_key_add(name='Basis')
    for name,offsets in deltas.items():
        key=ob.shape_key_add(name=name,from_mix=False)
        for v,d in zip(key.data,offsets):
            v.co+=Vector(d)

def hem():
    # Пояс и нижняя кромка в системе таза. Раздельные запасы объёма спереди и сзади.
    n,rows=64,25
    points,shade,front,back=[],[],[],[]
    for i in range(rows):
        t=i/(rows-1)
        h=style['length']*t
        for j in range(n):
            a=2*pi*j/n
            u,v=sin(a),cos(a)
            scale=(u**4+v**4)**(-.25)
            flare=clip(h/.24)
            fold=.009*sin(12*a)*t
            x=(waist[0]+.076*flare+.039*t+fold)*u*scale
            y=-.03-(waist[1]+.049*flare+.055*t+fold)*v*scale
            points.append((x,y,1.036-h))
            shade.append((1+.12*sin(12*a))*(1.45 if i in (0,1,23) else 1))
            f=clip(.5+.75*v)
            front.append((.023*u*flare,-.39*clip(h/.32)*f,.36*h*f))
            back.append((0,.24*t*(1-f),.05*t*(1-f)))
    ob=mesh('Hem',points,[f[::-1] for f in grid(n,rows)],[{'pelvis':1}]*len(points),shade)
    morph(ob,{'Forward':front,'Trail':back})
    return ob

def cape():
    points,weights,shade,back=[],[],[],[]
    for i in range(25):
        t=i/24
        for j in range(64):
            u=2*j/63-1
            # Верх огибает основание шеи, затем переходит в полотно за спиной.
            neck=clip(1-abs(u)*2.1)
            y=.059+.070*clip(t/.09)+.031*clip(t/.42)+.055*t-.024*u*u+.008*sin(14*u)
            y-=(.095*(1-neck))*max(0,1-t/.082)
            z=1.493-.986*t-.042*u*u+.018*sin(pi*clip(t/.085))
            points.append((u*(.186+.13*t),y,z))
            blend=clip((t-.05)/.43)
            weights.append({'spine_03':1-blend,'pelvis':blend})
            shade.append((1+.14*sin(14*u))*(1.55 if j in (0,1,62,63) or i==23 else 1))
            back.append((0,.18*t*t,.035*t*t))
    ob=mesh('Cape',points,grid(64,25,False),weights,shade)
    morph(ob,{'Trail':back})
    return ob

def hat():
    # Сокращённая копия сохраняет нижние пряди, макушка помещается под купол.
    hair=objects['Hair']
    short=hair.copy()
    short.data=hair.data.copy()
    short.name='Short'
    bpy.context.scene.collection.objects.link(short)
    for v in short.data.vertices:
        x,y,z=v.co
        f=clip((z-1.602)/.054)
        v.co=(x*(1-.23*f),-.047+(y+.047)*(1-.26*f),z-.48*max(0,z-1.659))
    short.data.update()
    points,shade=[],[]
    for i,(radius,z) in enumerate([(1.13,1.653),(1.13,1.665),(1,1.666),(1,1.692),(.97,1.725),(.78,1.757),(.5,1.776),(.22,1.786)]):
        for j in range(48):
            a=j*pi/24
            points.append((.116*radius*sin(a),-.047-.15*radius*cos(a),z))
            shade.append(.48 if i in (2,3) else 1.)
    return mesh('Cap',points,grid(48,8)+[tuple(range(336,384))],[{'head':1}]*len(points),shade)

def transforms(label):
    return {n:conv.inverted()@Matrix(c).transposed()@conv for n,c in frames[label]['transforms'].items()}

def controls(label):
    ts=transforms(label)
    def shift(n):
        joint=rig.data.bones[n].head_local
        return (ts['pelvis'].inverted()@ts[n]@joint-joint).y
    controls_by_side={}
    if fit:
        for s in 'lr':
            controls_by_side['Lift'+s.upper()]=clip(-shift('calf_'+s)/.35)
            controls_by_side['Back'+s.upper()]=clip(shift('foot_'+s)/.34)
        controls_by_side['Bowing']=min(controls_by_side['LiftL'],controls_by_side['LiftR'])
    return dict(**controls_by_side,Forward=clip(max(-shift('calf_'+s) for s in 'lr')/.35),
        Trail=clip(max(shift('foot_'+s) for s in 'lr')/.34),RearDrop=curve[label],
        Bend32=frames[label]['bend'][0],Bend65=frames[label]['bend'][1])

def pose(label):
    ts=transforms(label)
    for b in rig.pose.bones:
        local=b.bone.matrix_local
        parent=ts[b.parent.name] if b.parent else Matrix.Identity(4)
        b.matrix_basis=local.inverted()@parent.inverted()@ts[b.name]@local
    for m in parts:
        if m.data.shape_keys:
            for key in list(m.data.shape_keys.key_blocks)[1:]:
                key.value=channels[label][key.name]
    bpy.context.view_layer.update()

def tree(ob):
    m=lab.ev(ob)
    return BVHTree.FromPolygons([v.co for v in m.vertices],[p.vertices[:] for p in m.polygons])

def check(tag,value):
    tests[name+' '+tag]=bool(value)

for category,style in styles.items():
    if probe and category not in ('loose','tunic'):continue
    if heads and category not in ('hat','crop'):
        continue
    if '--crop-only' in sys.argv and category!='crop':
        continue
    if pilot and category!='skirt':
        continue
    if category=='crop' and profile!='B':
        continue
    name=profile+category
    start=time.perf_counter()
    bpy.ops.wm.open_mainfile(filepath=str(base/'loose'/('drop'+profile+'base.blend')),use_scripts=False)
    objects=bpy.data.objects
    rig=lab.rig=objects['Human.rig']
    body=objects['Fixed']
    recipe=read(base/'recipes'/(profile+'base.json'))
    xyz=lab.xyz(body.data)
    torso=xyz[(abs(xyz[:,2]-1.025)<.028)&(abs(xyz[:,0])<.20)]
    waist=np.ptp(torso,axis=0)[:2]*.5+[.012,.013]
    if fit and not models:
        tailoring.extend(frames,curve,labels,rig,conv)
        if hybrid:
            garment_controls.extend(frames,curve,labels,rig,conv)
            if layered:
                tailoring.extend(frames,curve,labels,rig,conv,{
                    'blend':(['reference','stride','walk03','holdTurn12','turn5','elbow','reference'],12),
                    'novel':(['reference','holdStep09','holdTurn08','holdReach10','reference'],9)
                })
        if cache_mode:
            tailoring.extend(frames,curve,labels,rig,conv,{
                'blind':(['reference','holdReach07','armsL10','rise05','left4','stride','reference'],6)})
            labels=list(dict.fromkeys(labels))
        if library:
            registry=clips004.build(rig,conv,frames,curve,contract,hands,stable,(root.parent.parent if root.name=='repeat' else root.parent)/'source' if alternative and not probe else None)
            if '--hands' in sys.argv and profile=='B':
                save(root/'contract.json',contract)
            labels=['reference','raise120','elbow','armsR12']+[k for c in registry['clips'].values() for k in c['keys']]
            for k in frames:
                if k.startswith(('swing','cross','reach','rise','squat_twist')) and k not in labels:
                    labels.append(k)
                    curve.setdefault(k,0.)
            if profile=='B':
                save(root/'registry.json',registry)
        if profile=='B':
            save(root/'motion.json',dict(frames={k:frames[k] for k in labels}))
    if probe:
        labels=['reference','armsR12','cross08','elbow','demo_fist0','walk_6','run_2','pickup_16','pickup_24','bar_12']
    channels={key:controls(key) for key in labels}
    if alternative and not models: all_channels={k:{} for k in labels}
    if category=='crop' and layered:
        for v in objects['Hair'].data.vertices:
            x,y,z=v.co
            t=clip((1.638-z)/.105)
            v.co=(x*(.96-.16*t),-.052+(y+.052)*(.94-.26*t),z+.066*t-.46*max(0.,z-1.687))
        objects['Hair'].data.update()
    elif category=='crop':
        with bpy.data.libraries.load(str(base/'build/Bhair.blend'),link=False) as (_,lib):
            lib.objects=['Hair']
        source=lib.objects[0]
        objects['Hair'].data=source.data
    if stable and category in ('loose','fitted','cloak'):
        wrap=objects['Wrap']
        for side,sign in [('L',1),('R',-1)]:
            key=wrap.shape_key_add(name='Lift'+side,from_mix=False)
            for v in key.data:
                x,y,z=v.co
                lift=tailoring.smooth((1.012-z)/.225)*tailoring.smooth((sign*x+.08)/.16)
                v.co.y-=.118*lift*tailoring.smooth((-y+.015)/.07)
                v.co.x+=.015*lift*sign
        for label,ch in channels.items():
            if label.startswith(('walk_','run_','pickup_')) or 'To' in label:
                if label.startswith('pickup_'):
                    ch['LiftL']*=.24
                    ch['LiftR']*=.24
                continue
            ch['LiftL']=ch['LiftR']=0.
    layers=style['layers']
    baked={}
    panel=None
    for role,fn in [('Vest',vest),('Hem',hem),('Cape',cape),('Cap',hat)]:
        if role in layers:
            if fit:
                actions={'Vest':lambda:tailoring.fitted(body,mesh),
                         'Hem':lambda:tailoring.skirt(body,mesh,grid,morph,style['length']),
                         'Cape':lambda:tailoring.cloak(body,mesh,grid,morph),
                         'Cap':lambda:tailoring.cap(body,objects['Hair'],mesh,grid)}
                if hybrid:
                    skip=lambda ob,delta: None
                    actions.update(Vest=lambda:tailoring.fitted(body,mesh,True,stable),
                        Hem=lambda:tailoring.skirt(body,mesh,grid,morph if pilot else skip,style['length'],True),
                        Cape=lambda:tailoring.cloak(body,mesh,grid,skip,True),
                        Cap=lambda:drape.soft_cap(body,objects['Hair'],mesh,grid,category=='crop'))
                actions[role]()
                if cache_mode and role=='Cap':
                    garment_cache.hat(objects['Short'])
                    if garment_cache.sections:
                        garment_cache.temple(body,objects['Short'])
                elif layered and role=='Cap':
                    layer_fit.hairline(body,objects['Short'],category=='crop','--tuck' in sys.argv)
                if layered and role in ('Hem','Cape'):
                    layer_fit.attach(body,objects[role],category=='tunic')
                if cache_mode and role in ('Hem','Cape'):
                    if category=='flared':
                        for v in objects[role].data.vertices:
                            v.co.x*=1+.24*clip((1-v.co.z)/.52)**2
                    garment_cache.mark(objects[role],body)
                    panel=garment_cache.Cache(body,objects[role],role,root/(name+'.bin'))
                elif hybrid and not pilot and role in ('Hem','Cape'):
                    baked=drape.bake(body,objects[role],rig,frames,labels,transforms,morph,root,name,lower if layered else None)
                    for label in labels:
                        channels[label].update(baked['tracks'][label])
            else:
                fn()
    names=resolve(catalog,recipe)
    if 'Hem' in layers:
        names.remove('Wrap')
        names.remove('Cord')
    if 'Cap' in layers:
        cap=dict(catalog['sets']['base'],headgear='Cap',hair='short',short_mesh='Short')
        c=dict(catalog,sets={'base':cap})
        check('restore',resolve(c,recipe,False)==names)
        names=list(dict.fromkeys(names+resolve(c,recipe)))
    else:
        names+=layers
    parts=[objects[n] for n in names]
    active=layers or ['Wrap']
    check('shoes','Leather' in names)
    check('rig',all([list(r) for r in b.matrix_local]==contract['bones'][b.name]['rest'] for b in rig.data.bones))
    check('weights',all(0<len(w)<=4 and abs(sum(w.values())-1)<.0001 for m in parts for w in lab.weights(m)))
    if alternative:
        before=lab.measurement(body)
        info={}
        for obj in [body]+[m for m in parts if m.name in ('Vest','Wrap')]:
            if obj==body:
                cases={'armsR12':['upperarm_r','clavicle_r'],'demo_fist0':['index_03_r','thumb_03_r','index_03_l','thumb_03_l'],'elbow':['lowerarm_r'],'bar_12':['hand_r','lowerarm_r']}
            elif obj.name=='Vest':
                cases={'bar_12':['upperarm_l','upperarm_r']}
            else:
                cases={'walk_6':['thigh_l','thigh_r'],'run_2':['thigh_l','thigh_r']}
            info.update(forms043.bake(obj,cases,pose,transforms,channels,None if obj==body else body))
        for k,ch in channels.items():all_channels[k].update(ch)
        print('CORRECT',info,flush=True)
    pose('reference')
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active=rig
    for m in parts+[rig]:
        m.hide_set(False)
        m.select_set(True)
    file=root/'godot'/('local.glb' if pilot else name+'.glb')
    if stable and not alternative and category=='skirt':
        shutil.copyfile(prior/'godot'/file.name,file)
    elif not stable and category=='loose':
        shutil.copyfile(base/'loose'/('drop'+profile+'base.glb'),file)
    else:
        bpy.ops.export_scene.gltf(filepath=str(file),export_format='GLB',use_selection=True,
                                  export_animations=False,export_extras=False)
    duration=time.perf_counter()-start
    buf=file.read_bytes()
    doc=json.loads(buf[20:20+struct.unpack_from('<I',buf,12)[0]])
    row=models[name]=dict(seconds=duration,bytes=len(buf),sha=hashlib.sha256(buf).hexdigest(),
        mesh={m.name:[len(m.data.vertices),sum(len(p.vertices)-2 for p in m.data.polygons)] for m in parts},
        materials=len(doc['materials']),bones=len(doc['skins'][0]['joints']),
        keys={m.name:[k.name for k in list(m.data.shape_keys.key_blocks)[1:]] for m in parts if m.data.shape_keys},
        frames={})
    row.update(baked)
    if alternative: row['forms']=info
    samples={n:lab.measurement(objects[n]) for n in active}
    if library and category=='loose':
        measure_body=lab.measurement(body)
        shoes=objects['Leather']
        left=lab.xyz(shoes.data)[:,0]>0
    if fit:
        import bmesh
        for n in active:
            bm=bmesh.new()
            bm.from_mesh(objects[n].data)
            check('integrity '+n,all(e.is_manifold or e.is_boundary for e in bm.edges)
                  and all(f.calc_area()>1e-12 for f in bm.faces))
            bm.free()
    if panel and hands:
        old_cache=np.fromfile(prior/(name+'.bin'),'<f2').reshape(-1,25,64,8)
    for label in labels:
        if fit and label.startswith(('pace','sit','knees','look')) and ('--quick' in sys.argv or
              (label.startswith('look') != ('Cap' in layers))):
            continue
        pose(label)
        if library and category=='loose':
            z=lab.xyz(lab.ev(shoes))[:,2]+frames[label]['offset']
            metric=measure_body()
            peak=metric['max']
            if peak>3:
                edge=body.data.edges[metric['edge']]
                row.setdefault('outliers',{})[label]=dict(metric=metric,rest=[list(body.data.vertices[i].co) for i in edge.vertices])
            check('body '+label,peak<=3)
            row.setdefault('body',{})[label]=dict(peak=peak,ground=[float(z[left].min()),float(z[~left].min())])
        if panel:
            reuse=None
            if hands and not alternative and (not stable or category=="skirt") and label in historical and historical[label]==frames[label]:
                row.setdefault('reused',[]).append(label)
                reuse=old_cache[previous[name]['samples'][label]][:,:,[0,2,1]]*[1,-1,1]
            shape=panel.frame(label,transforms(label)['pelvis'],lower[label],reuse)
            row.setdefault('shape',{})[label]=shape
            check('compression '+label,shape['minimum']>=1/3)
            check('attachment '+label,shape['anchor']<.025)
            if panel.role=='Hem':
                check('volume '+label,shape['volume']>=.7)
        skin=tree(body)
        hits={n:len(tree(objects[n]).overlap(skin)) for n in active if n!='Short'}
        if layered and category=='loose':
            lower[label]={n:layer_fit.intersections(objects[n]) for n in ('Wrap','Cord')}
        if layered and category in ('skirt','tunic','cloak','flared'):
            extras={}
            if category=='cloak':
                extras={n:layer_fit.intersections(objects[n]) for n in ('Wrap','Cord')}
                extras.update(lower[label])
            else:
                lower.setdefault(label,{})[category]=layer_fit.intersections(objects['Hem'])
                if category=='tunic':
                    extras['Vest']=layer_fit.intersections(objects['Vest'])
                    lower[label]['Vest']=extras['Vest']
            tests2=layer_fit.test_layers(objects['Cape' if category=='cloak' else 'Hem'],extras)
            row.setdefault('layers',{})[label]=tests2
            for other,count in tests2.items():
                check('layer_'+other+' '+label,count==0)
        if 'Cap' in layers:
            hits['hair']=len(tree(objects['Cap']).overlap(tree(objects['Short'])))
        peaks={n:fn()['max'] for n,fn in samples.items()}
        row['frames'][label]=dict(hits=hits,peak=peaks)
        check('contact '+label,not any(hits.values()))
        check('stretch '+label,max(peaks.values())<=3)
        if panel:
            panel.reset()
    if panel:
        row.update(panel.finish())
        row['full_seconds']=time.perf_counter()-start
    print(name,duration,flush=True)
anchors={key:{s:list(conv@transforms(key)['hand_'+s]@rig.data.bones['hand_'+s].matrix_local@
          Vector([contract['grips'][s][i][3] for i in range(3)])) for s in 'lr'} for key in labels}
if '--crop-only' in sys.argv or heads:
    before=read(root/(profile+'.json'))
    assert before['anchors']==anchors and before['channels']==channels
    before['models'].update(models)
    before['checks'].update(tests)
    save(root/(profile+'.json'),before)
else:
    save(root/('local.json' if pilot else profile+'.json'),dict(models=models,checks=tests,channels=all_channels if alternative else channels,anchors=anchors))
