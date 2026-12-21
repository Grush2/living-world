"""Offline posed GLB triangle checks, using actual VAT texel addresses."""
import json,sys,struct
from pathlib import Path
import numpy as np
from mathutils.bvhtree import BVHTree
from mathutils import Vector,Matrix

def interpolate(a,b,bones):
    conv=Matrix.Rotation(-1.57079632679,4,'X')
    rest={n:conv@Matrix(v['rest']) for n,v in bones.items()}
    def local(f):
        world={n:Matrix(m).transposed()@rest[n] for n,m in f.items()}
        return {n:world[v['parent']].inverted()@world[n] if v['parent'] else world[n] for n,v in bones.items()}
    lo,hi=local(a),local(b)
    world={}
    def joint(n):
        if n not in world:
            p=bones[n]['parent']
            m=lo[n].lerp(hi[n],.5)
            world[n]=joint(p)@m if p else m
        return world[n]
    return {n:list(map(list,(joint(n)@rest[n].inverted()).transposed())) for n in bones}

def read(path):
    return json.loads(path.read_text())

def load(path,name):
    raw=path.read_bytes()
    size=struct.unpack_from('<I',raw,12)[0]
    doc=json.loads(raw[20:20+size])
    def array(i):
        a=doc['accessors'][i]
        if 'sparse' in a:
            s=a['sparse']
            assert a['type']=='VEC3' and 'bufferView' not in a
            def block(k,fmt,count):
                view=doc['bufferViews'][s[k]['bufferView']]
                return np.frombuffer(raw,fmt,count*s['count'],28+size+view.get('byteOffset',0)+s[k].get('byteOffset',0))
            out=np.zeros((a['count'],3),'f')
            out[block('indices',{5121:'u1',5123:'<u2',5125:'<u4'}[s['indices']['componentType']],1)]=block('values','<f4',3).reshape(-1,3)
            return out
        bv=doc['bufferViews'][a['bufferView']]
        n={'VEC3':3,'VEC4':4,'VEC2':2,'SCALAR':1}[a['type']]
        assert 'byteStride' not in bv and 'sparse' not in a
        return np.frombuffer(raw,{5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']],
            a['count']*n,28+size+bv.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,n)
    node=next(x for x in doc['nodes'] if x.get('name')==name)
    mesh=doc['meshes'][node['mesh']]
    p=mesh['primitives'][0]
    a={k:array(i) for k,i in p['attributes'].items()}
    a['tri']=array(p['indices']).reshape(-1,3)
    a['morph']={k:array(v['POSITION']) for k,v in zip(mesh.get('extras',{}).get('targetNames',[]),p.get('targets',[]))}
    a['bones']=[doc['nodes'][i]['name'] for i in doc['skins'][node['skin']]['joints']]
    return a

def skin(mesh,frame,channels):
    xyz=mesh['POSITION'].copy()
    for name,d in mesh['morph'].items():
        xyz+=channels[name]*d
    mat=np.array([frame[n] for n in mesh['bones']],dtype='f')
    tr=np.einsum('ij,ijkl->ikl',mesh['WEIGHTS_0'],mat[mesh['JOINTS_0']])
    return np.einsum('ij,ijk->ik',xyz,tr[:,:3,:3])+tr[:,3,:3]

def tree(x,f):
    return BVHTree.FromPolygons(x.tolist(),f.tolist(),all_triangles=True)

def overlap(points,faces,other,tri):
    vertices=points[np.unique(faces)]
    lo,hi=vertices.min(0)-.025,vertices.max(0)+.025
    near=np.all((other>lo)&(other<hi),axis=1)
    sub=tri[near[tri].any(1)]
    if not len(sub):
        return None
    b=tree(other,sub)
    pairs=tree(points,faces).overlap(b)
    if not pairs:
        return None
    # Signed normal distance on the nearest local surface. An open hem has no solid interior.
    depth=0.
    for q in points[np.unique(faces[[i for i,j in pairs]])]:
        pos,n,idx,d=b.find_nearest(q)
        if pos is not None and (Vector(q)-pos).dot(n)<0:
            depth=max(depth,d)
    return [len(pairs),round(depth*1000,3)]

def inspect(root,output,p,source=None):
    reg=read(root/'registry.json')['clips']
    frames=read(root/'motion.json')['frames']
    if source:
        root=source
    data=read(root/(p+'.json'))
    model=root/'godot'/(p+'fitted.glb')
    meshes={k:load(model,k) for k in ('Fixed','Wrap','Vest','Cord')}
    body=meshes['Fixed']
    domin=np.array(body['bones'])[np.take_along_axis(body['JOINTS_0'],body['WEIGHTS_0'].argmax(1)[:,None],axis=1)[:,0]]
    def group(n):
        if n.startswith(('hand','thumb','index','middle','ring','pinky')):return 'hand'+n[-1]
        if n.startswith('lowerarm'):return 'forearm'+n[-1]
        if n.startswith(('thigh','calf','foot','ball')):return 'legs'
        if n.startswith(('pelvis','spine','neck','head')):return 'torso'
        return 'other'
    g=np.array(list(map(group,domin)))
    tris=body['tri']
    parts={name:tris[(g[tris]==name).sum(1)>=2] for name in set(g)}
    weights={n:int(sum(domin==n)) for n in body['bones'] if group(n).startswith('hand')}
    cache={}
    for cat in ['tunic','skirt','cloak']:
        name=p+cat
        m=load(root/'godot'/(name+'.glb'),'Cape' if cat=='cloak' else 'Hem')
        uv=(1600*m['TEXCOORD_0'][:,0]).astype(int)
        assert len(set(uv))==1600
        cache[cat]=(np.fromfile(root/(name+'.bin'),'<f2').reshape(-1,1600,8),uv,m['tri'],data['models'][name]['samples'])
    result={}
    audit={}
    extended='--stable' in sys.argv
    if extended:
        digits={}
        for s in 'lr':
            digits[s]={d:tris[(np.char.startswith(domin,d)&np.char.endswith(domin,'_'+s))[tris].all(1)] for d in ('index','middle','ring','pinky','thumb')}
    middle='--mid' in sys.argv
    bones=read(root/'contract.json')['bones']
    for k,spec in reg.items():
        if source and k.startswith('demo_'):
            continue
        keys=spec['keys'][:-1] if middle else spec['keys']
        for i,key in enumerate(keys):
            f=frames[key]['transforms']
            channels=data['channels'][key]
            if middle:
                nxt=spec['keys'][i+1]
                f=interpolate(f,frames[nxt]['transforms'],bones)
                channels={n:(v+data['channels'][nxt][n])/2 for n,v in channels.items()}
            posed={n:skin(m,f,channels) for n,m in meshes.items()}
            x=posed['Fixed']
            tests={n:(x,parts[n]) for n in ['legs','torso']}
            tests.update({n:(posed[n],m['tri']) for n,m in meshes.items() if n!='Fixed'})
            for cat,(vat,uv,tri,index) in cache.items():
                tests[cat]=(vat[index[key],uv,:3].astype('f'),tri)
            row={}
            for part in ('handl','handr','forearml','forearmr'):
                for name,(xyz,faces) in tests.items():
                    hit=overlap(x,parts[part],xyz,faces)
                    if hit:row[part+'/'+name]=hit
            result[key]=row
            if extended:
                hits={}
                for s in 'lr':
                    clouds={d:tree(x,t) for d,t in digits[s].items()}
                    for d,bv in clouds.items():
                        for other,second in clouds.items():
                            if d<other:
                                n=len(bv.overlap(second))
                                if n:hits[s+d+'-'+other]=n
                layers={}
                for group,layer in [('legs','Wrap'),('torso','Vest'),('torso','tunic')]:
                    xyz,faces=tests[layer]
                    layers[group+'/'+layer]=len(tree(x,parts[group]).overlap(tree(xyz,faces)))
                audit[key]=dict(digits=hits,layers=layers)
        print(p,k,sum(bool(result[key]) for key in keys),flush=True)
    if extended:
        (output/(p+('.half_extra.json' if middle else '.extra.json'))).write_text(json.dumps(audit))
    (output/(p+('.mid.json' if middle else '.contacts.json'))).write_text(json.dumps(dict(weights=weights,rows=result),indent=2))

if __name__=='__main__':
    inspect(Path(sys.argv[-3]),Path(sys.argv[-2]),sys.argv[-1])
