"""Blender background audit for the human MPFB family, isolated from the game."""
import hashlib, json, sys, time
from pathlib import Path
from math import exp, pi
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

sys.dont_write_bytecode=True
here=Path(__file__).parent
sys.path.insert(0,str(here))
import deformation as lab

root=Path(sys.argv[-1])
base=root.parent/'MPFB-002.5.2'
previous=root.parent/'MPFB-002.4.1/verify/builds'
master=base/'build/candidate.blend'
motion=json.loads((root/'build/motion.json').read_text())['frames']
conv=Matrix.Rotation(-pi/2,4,'X')
tests={}
def dump(path,data):
    path.write_text(json.dumps(data,indent=2,sort_keys=True),encoding='utf8')

def digest(b):
    return hashlib.sha256(b).hexdigest()

def checksum(p):
    return digest(p.read_bytes())

def opened(path):
    bpy.ops.wm.open_mainfile(filepath=str(path),use_scripts=False)
    lab.rig=bpy.data.objects['Human.rig']
    return bpy.data.objects

def signature(rig):
    return {b.name:dict(parent=b.parent.name if b.parent else None,
            rest=[list(row) for row in b.matrix_local],end=list(b.tail_local)) for b in rig.data.bones}

def topology(m):
    return digest(repr([tuple(p.vertices) for p in m.data.polygons]).encode())

def grip(s):
    obj=bpy.data.objects['Rod_'+s]
    bone=lab.rig.pose.bones['hand_'+s]
    return (lab.rig.matrix_world@bone.matrix).inverted()@obj.matrix_world

pinned=json.loads((here/'family_sources.json').read_text())
for name,value in pinned.items():
    if checksum(root.parent/name)!=value:
        raise ValueError('Изменился исходник. Требуется проверка совместимости: '+name)
if checksum(root/'build/motion.json')!=checksum(base/'build/motion.json'):
    raise ValueError('Библиотека движений не совпадает с версией контракта')
o=opened(master)
rest=signature(lab.rig)
sockets={s:grip(s) for s in 'lr'}
contract=dict(family='mpfb.human',version=1,axis='Blender -Y / +Z',units='m',
              origin=[0,0,0],bones=rest,grips={s:list(map(list,m)) for s,m in sockets.items()},
              topology=topology(o['Fixed']))
dump(root/'manifests/contract.json',contract)
delta=np.load(base/'build/face_delta.npy')
original=lab.xyz(o['Fixed'].data)-delta
versions=dict(rig=1,body=1,face=1,hair=1,outfit=1,shoe=1,motion=1,palette=1)
palette={1:{'skin':[1,1,1],'hair':[1,1,1],'cloth':[1,1,1],'shoe':[1,1,1],'style':.50},
         2:{'skin':[.72,.53,.42],'hair':[.34,.27,.25],'cloth':[.32,.68,1.14],'shoe':[.48,.61,.77],'style':.88}}
dump(root/'manifests/palette.json',palette)
def config(k,suit='base',face='standard',hair='layered'):
    return dict(family=contract['family'],contract=1,profile=k,face=face,hair=hair,outfit=suit,
                shoes='leather' if suit=='base' else 'native',versions=versions.copy(),
                pigment={'A':.90,'B':1.,'C':.78}[k])

def validate(c):
    if c['family']!=contract['family'] or c['contract']!=1:
        raise ValueError('Несовместимое семейство или версия контракта')
    if c['versions'] not in [dict(versions,palette=p) for p in palette]:
        raise ValueError('Неизвестная версия компонента')
    if (c['profile'] not in ('A','B','C') or c['outfit'] not in ('base','01','04')
        or c['hair'] not in ('layered','crop') or c['face'] not in ('standard','wide')
        or c['shoes']!=('leather' if c['outfit']=='base' else 'native')):
        raise ValueError('Неизвестный профиль или несовместимый комплект обуви')

recipes={k+'base':config(k) for k in 'ABC'}
recipes.update(Bface=config('B',face='wide'),Bhair=config('B',hair='crop'),
               Bboth=config('B',face='wide',hair='crop'))
for k in 'ABC':
    recipes[k+'01']=config(k,'01','wide','layered')
    recipes[k+'04']=config(k,'04','standard','crop')
for id,c in recipes.items():
    dump(root/'recipes'/(id+'.json'),c)
for field,val in [('contract',2),('versions',dict(versions,rig=9)),('shoes','unknown')]:
    try:
        validate(dict(config('B'),**{field:val}))
    except ValueError as e:
        tests['reject '+field]=True
        print('Rejected',field,e)
    else:
        raise AssertionError(field)

def source(k,suit):
    return previous/('extended'+('04' if suit=='base' else suit))/k/'corrected.blend'

inputs=[master,base/'build/face_delta.npy',base/'build/motion.json']+[
    source(k,s) for k in 'ABC' for s in ['01','04']]
hashes={str(p):checksum(p) for p in inputs}
profiles={}
def measure(p):
    def region(z,x0,x1):
        q=p[(abs(p[:,2]-z)<.022)&(p[:,0]>x0)&(p[:,0]<x1)]
        return np.round(np.ptp(q,axis=0)[:2]*1000,2).tolist()
    return dict(chest=region(1.32,-.185,.185),waist=region(1.08,-.20,.20),
        arm=region(1.25,.214,.45),leg=region(.72,.01,.28),shoulder=region(1.397,-.38,.38))

for k in 'ABC':
    o=opened(source(k,'04'))
    if signature(lab.rig)!=rest or topology(o['Fixed'])!=contract['topology']:
        raise ValueError('Profile topology or bind pose mismatch: '+k)
    p=lab.xyz(o['Fixed'].data)
    profiles[k]=dict(params=json.loads((here/(k+'.json')).read_text()),mm=measure(p),
                     peak_mm=float(np.linalg.norm(p-original,axis=1).max()*1000))
dump(root/'manifests/profiles.json',profiles)

def coords(m,p):
    m.data.vertices.foreach_set('co',np.asarray(p,dtype=np.float32).ravel())
    m.data.update()

def wide(m):
    # One continuous field shared by head, eyelids, eyeballs, brows and glints.
    for v in m.data.vertices:
        x,y,z=v.co
        if z<1.485 or y>-.061 or abs(x)>.093:
            continue
        a=abs(x)
        s=1 if x>0 else -1
        def g(c,w):
            return exp(-((z-c)/w)**2)
        f=min(1.,(-y-.061)/.066,(z-1.485)/.025,(.093-a)/.017)
        eye=g(1.62,.022)*exp(-((a-.031)/.029)**2)
        v.co.x+=f*s*(a*(.21*g(1.536,.037)+.082*g(1.59,.019))+.0035*eye+.14*a*g(1.555,.011))
        v.co.z+=f*(-.008*g(1.515,.037)+eye*(.002-.22*(z-1.62)))
        v.co.y+=f*(-.008*g(1.58,.014)*exp(-(a/.014)**2)+.003*g(1.555,.012)-.005*g(1.518,.022))
    m.data.update()

def crop(m):
    # Keep the cap and the inner three rows on each side. Remove outer locks by topology.
    import bmesh
    if len(m.data.vertices)!=12000:
        raise ValueError('Unexpected hair layout')
    bm=bmesh.new()
    bm.from_mesh(m.data)
    bm.verts.ensure_lookup_table()
    remove=[]
    for v in bm.verts:
        j=(v.index-480)//72
        if j>=0 and (j>=118 or j%59<20 or 50<=j%59<59):
            remove.append(v)
        else:
            x,y,z=v.co
            v.co.z=min(z,1.728+(z-1.728)*.28) if z>1.728 else z+max(0,1.619-z)*.53
    bmesh.ops.delete(bm,geom=remove,context='VERTS')
    bm.to_mesh(m.data)
    bm.free()
    m.data.update()

def transfer(m,k):
    src=lab.xyz(m.data)
    if k=='B':
        return
    # Change radial clearance with body dimensions, including both pose correctives.
    ratio=np.array(profiles[k]['mm']['waist'])/profiles['B']['mm']['waist']
    if m.name=='Leather':
        foot=shapes[k]
        ix=(original[:,2]<.12)&(original[:,0]>0)
        diff=(foot[ix]-original[ix]).mean(0)
        change=np.tile(diff,(len(src),1))
        change[:,0]*=np.sign(src[:,0])
    else:
        change=(src-[0,-.035,0])*np.r_[ratio-1,0.]
    if m.data.shape_keys:
        for key in m.data.shape_keys.key_blocks:
            for v,d in zip(key.data,change):
                v.co+=Vector(d)
    coords(m,src+change)

shapes={}
for k in 'ABC':
    shapes[k]=lab.xyz(opened(source(k,'04'))['Fixed'].data)

def assemble(id,c,phase):
    validate(c)
    k,suit=c['profile'],c['outfit']
    start=time.perf_counter()
    objects=opened(master)
    rig=lab.rig
    with bpy.data.libraries.load(str(source(k,suit)),link=False) as (_,lib):
        lib.objects=['Body','Suit','Human.rig','Fixed']
    masked,garment,other,full=lib.objects
    # The two original suits differ by <= 5.6e-17 m at the symmetry plane.
    if signature(other)!=rest or topology(full)!=contract['topology'] or not np.allclose(lab.xyz(full.data),shapes[k],rtol=0,atol=1e-14):
        raise ValueError('Incompatible body, topology or skeleton: '+id)
    body=objects['Fixed']
    profile=shapes[k]
    # Keep the accepted head and interpolate across the collar.
    t=np.clip((profile[:,2]-1.425)/.073,0,1)[:,None]
    xyz=profile*(1-t)+(original+delta)*t
    coords(body,xyz)
    body.hide_set(False)
    eye,features,hair=[objects[n] for n in ('EyeMesh','Features','Hair')]
    if c['face']=='wide':
        for ob in [body,eye,features]:
            wide(ob)
    if c['hair']=='crop':
        crop(hair)
    skin=body
    if suit!='base':
        for ob in (masked,garment):
            bpy.context.scene.collection.objects.link(ob)
            ob.parent=rig
            ob.hide_set(False)
            ob.hide_render=False
            for mod in ob.modifiers:
                if mod.type=='ARMATURE':
                    mod.object=rig
        # The existing per-outfit masked subset and original garment weights are authoritative.
        tree=KDTree(len(profile))
        for i,p in enumerate(profile):
            tree.insert(p,i)
        tree.balance()
        skin=masked
        skin.data.materials.clear()
        skin.data.materials.append(body.active_material)
        layer=skin.data.color_attributes.new(name='Art',type='FLOAT_COLOR',domain='POINT')
        for v in skin.data.vertices:
            _,i,dist=tree.find(v.co)
            if dist>1e-5:
                raise ValueError('Unmapped skin vertex')
            v.co=body.data.vertices[i].co
            layer.data[v.index].color=body.data.color_attributes['Art'].data[i].color
        garment.data.materials.clear()
        garment.data.materials.append(objects['Wrap'].active_material)
        layer=garment.data.color_attributes.new(name='Art',type='FLOAT_COLOR',domain='POINT')
        for v in garment.data.vertices:
            layer.data[v.index].color=(.19,.102,.056,1) if v.co.z>1 else (.093,.063,.046,1)
        clothes=[garment]
    else:
        clothes=[objects[n] for n in ('Wrap','Cord','Leather')]
        for ob in clothes:
            transfer(ob,k)
    parts=[skin,eye,features,hair]+clothes
    for ob in bpy.context.scene.objects:
        ob.hide_render=ob not in parts+[rig]
        ob.hide_set(ob.hide_render)
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active=rig
    pal=palette[c['versions']['palette']]
    for ob in parts:
        ob.select_set(True)
        role='skin' if ob==skin else 'hair' if ob==hair else 'shoe' if ob.name=='Leather' else 'cloth' if ob in clothes else None
        if role:
            attr=ob.data.color_attributes['Art']
            rgba=np.empty(len(attr.data)*4,dtype=np.float32)
            attr.data.foreach_get('color',rgba)
            rgba.reshape(-1,4)[:,:3]*=np.array(pal[role])*(c['pigment'] if role=='skin' else 1.)
            attr.data.foreach_set('color',rgba)
    rig.select_set(True)
    bpy.context.view_layer.update()
    dest=root/phase
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(dest/(id+'.blend')),copy=True)
    mid=time.perf_counter()
    file=dest/(id+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(file),export_format='GLB',use_selection=True,
                              export_animations=False,export_extras=False)
    end=time.perf_counter()
    result=dict(recipe=c,build=mid-start,export=end-mid,bytes=file.stat().st_size,sha=checksum(file),parts={})
    for ob in parts:
        m=ob.data
        m.calc_loop_triangles()
        w=lab.weights(ob)
        tests[phase+id+' weights '+ob.name]=all(0<len(a)<=4 and abs(sum(a.values())-1)<.0001 for a in w)
        result['parts'][ob.name]=dict(vertices=len(m.vertices),triangles=len(m.loop_triangles),
            geometry=digest(lab.xyz(m).tobytes()+topology(ob).encode()),weights=digest(repr(w).encode()))
    if phase=='build':
        diagnose(id,parts,body,result)
    new=opened(dest/(id+'.blend'))
    tests[phase+id+' reload']=signature(lab.rig)==rest and all(n in new for n in result['parts'])
    return result

def tree(m):
    mesh=lab.ev(m)
    return BVHTree.FromPolygons([v.co for v in mesh.vertices],[p.vertices[:] for p in mesh.polygons])

def diagnose(id,parts,body,result):
    rig=lab.rig
    for s in 'lr':
        bpy.data.objects['Rod_'+s].hide_set(False)
    body.hide_set(False)
    samples={m.name:lab.measurement(m) for m in set(parts+[body])}
    result['frames']={}
    for label in ['reference','head','raise120','elbow','knee','stride','turn5','rise06','side07','side08','flex5','carry08']+['walk%02d'%i for i in range(16)]:
        frame=motion[label]
        for m in parts:
            if m.data.shape_keys:
                for i,key in enumerate(['Bend32','Bend65']):
                    m.data.shape_keys.key_blocks[key].value=frame['bend'][i]
        transforms={n:conv.inverted()@Matrix(columns).transposed()@conv
                    for n,columns in frame['transforms'].items()}
        for b in rig.pose.bones:
            local=b.bone.matrix_local
            parent=transforms[b.parent.name] if b.parent else Matrix.Identity(4)
            b.matrix_basis=local.inverted()@parent.inverted()@transforms[b.name]@local
        bpy.context.view_layer.update()
        tests[id+' motion '+label]=max(abs(a-b) for bone in rig.pose.bones
            for u,v in zip(bone.matrix,transforms[bone.name]@bone.bone.matrix_local)
            for a,b in zip(u,v))<1e-5
        error=max(abs(grip(s)[i][j]-sockets[s][i][j]) for s in 'lr' for i in range(4) for j in range(4))
        anchors={s:list(conv@bpy.data.objects['Rod_'+s].matrix_world.translation) for s in 'lr'}
        distance=(Vector(anchors['l'])-Vector(anchors['r'])).length
        peak={k:fn()['max'] for k,fn in samples.items()}
        full=tree(body)
        skin=tree(parts[0]) if parts[0]!=body else full
        hits={m.name:len(skin.overlap(tree(m))) for m in parts[3:]}
        unmasked=len(full.overlap(tree(parts[-1]))) if parts[0]!=body else None
        result['frames'][label]=dict(peak=peak,hits=hits,unmasked=unmasked,anchors=anchors,gap=distance,error=error)
        tests[id+' attachments '+label]=error<1e-5
        tests[id+' stretch '+label]=max(peak.values())<=3
        tests[id+' contact '+label]=not any(hits.values())
    gap=result['frames']['reference']['gap']
    result['span_error']=max(abs(v['gap']-gap) for v in result['frames'].values())
    tests[id+' fixed span']=result['span_error']<1e-5

rows={}
for id in recipes:
    c=json.loads((root/'recipes'/(id+'.json')).read_text())
    rows[id]=assemble(id,c,'build')
    dump(root/'manifests'/('model_'+id+'.json'),rows[id])
    print('FINISHED',id,flush=True)
for id in ('Abase','Bboth','C04'):
    c=json.loads((root/'recipes'/(id+'.json')).read_text())
    c['versions']['palette']=2
    new=assemble(id,c,'update')
    tests[id+' geometry stable']=new['parts']==rows[id]['parts']
    tests[id+' changed']=new['sha']!=rows[id]['sha']
    tests[id+' identity']={k:v for k,v in c.items() if k!='versions'}=={k:v for k,v in recipes[id].items() if k!='versions'}
    old=assemble(id,json.loads((root/'recipes'/(id+'.json')).read_text()),'rollback')
    tests[id+' restored']=old['sha']==rows[id]['sha']
    dump(root/'manifests'/('update_'+id+'.json'),dict(updated=new,rollback=old))
for a,b,exclude in [('Bbase','Bface',['Fixed','EyeMesh','Features']),('Bbase','Bhair',['Hair']),
                     ('Bface','Bboth',['Hair']),('Bhair','Bboth',['Fixed','EyeMesh','Features'])]:
    for k,data in rows[a]['parts'].items():
        tests[a+' vs '+b+' '+k]=(data['geometry']!=rows[b]['parts'][k]['geometry'])==(k in exclude)
tests['sources']=hashes=={str(p):checksum(p) for p in inputs}
dump(root/'manifests/checks.json',tests)
dump(root/'manifests/inputs.json',hashes)
print(len(tests),sum(tests.values()))
