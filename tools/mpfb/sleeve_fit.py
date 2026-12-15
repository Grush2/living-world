"""Local weight-only proposal. Input is a read-only fit04 delivery copy."""
import json,sys
from pathlib import Path
import bpy
import numpy as np
from mathutils import Matrix
from mathutils.bvhtree import BVHTree
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
from sleeve_probe import bands,weights

def collision_region(folder,mesh):
    # Authorised calibration poses only. Derive a common region for all shapes.
    region={}
    for profile in 'ABC':
        frames=json.loads((folder.parent/profile/'study.json').read_text())['frames']
        for label in ('reach5','rise06','back5','combo5'):
            for _,j,*_ in frames[label]['pairs']:
                for i in mesh.polygons[j].vertices:
                    region[i]=1.
    for value in (.8,.4,.12):
        extra={i for e in mesh.edges if any(j in region for j in e.vertices) for i in e.vertices}
        for i in extra:
            region.setdefault(i,value)
    return region

def proposal(mesh,original,relax=False,region=None):
    patch={}
    # Encourage a rigid cuff, with progressively more spine motion near the torso.
    floors=(.995,.99,.96,.89,.75,.56,.34,.15)
    if relax:
        floors=(1.,1.,.995,.98,.93,.82,.59,.28)
    for bone,layer,ids in bands(mesh,original):
        for i in ids:
            row=original[i]
            w=row.get(bone,0.)
            bound=floors[layer]
            if region is not None:
                # Avoid dragging the upper shoulder and collar with the armpit.
                if layer>=2 and w<.2:
                    continue
                if layer>=2 or '--loop' not in sys.argv:
                    bound=w+(bound-w)*region.get(i,0)
            if w>=bound or w<=0:
                continue
            if i in patch:
                raise ValueError('Overlapping sleeve regions')
            patch[i]={key:(bound if key==bone else val*(1-bound)/(1-w)) for key,val in row.items()}
    return patch

def constrain(folder,mesh,original,patch):
    """Relax the field on short edges using the same three rest shapes for all builds."""
    root=folder.parents[3]
    conv=Matrix.Rotation(-1.57079632679,4,'X')
    names=sorted({b for row in original for b in row})
    transforms=[]
    rest=[]
    for profile in 'ABC':
        path=folder.parent/profile
        tr=json.loads((path/'transfer.json').read_text())['frames']
        old=json.loads((path/'frames.json').read_text())
        for f in [*old.values(),*[tr[k] for k in ('reach5','back5','lift5','combo5','rise06')]]:
            transforms.append([np.array(conv.inverted()@Matrix(f['transforms'][b]).transposed()@conv)[:3] for b in names])
        with np.load(root/'weights/builds/samples04'/profile/'coords.npz') as data:
            rest.append(data['Four'])
    assert np.allclose(rest['ABC'.index(folder.name)],np.array([v.co[:] for v in mesh.vertices]),atol=1e-6)
    co=np.stack([np.column_stack((x,np.ones(len(x)))) for x in rest])
    mats=np.array(transforms).reshape(3,-1,len(names),3,4)
    w=np.array([[patch.get(i,row).get(k,0.) for k in names] for i,row in enumerate(original)])
    edges=np.array([e.vertices[:] for e in mesh.edges])
    allowed={i for _,_,ids in bands(mesh,original) for i in ids}
    i,j=edges.T
    active=np.array([k for k,(a,b) in enumerate(edges) if a in allowed or b in allowed])
    lengths=np.linalg.norm(co[:,i]-co[:,j],axis=2)
    for _ in range(90):
        ids,order=np.unique(edges[active].flatten(),return_inverse=True)
        loc=np.einsum('atbkj,anj,nb->atnk',mats,co[:,ids],w[ids],optimize=True)
        val=np.linalg.norm(loc[:,:,order[::2]]-loc[:,:,order[1::2]],axis=-1)
        ratio=(val/np.maximum(.001,lengths[:,None,active])).max(axis=(0,1))
        bad=active[ratio>2.65]
        if not len(bad):
            break
        u,v=i[bad],j[bad]
        delta=(w[v]-w[u])*np.minimum(.4,.42*(ratio[ratio>2.65]-2.55)/(ratio[ratio>2.65]-1))[:,None]
        change=np.zeros_like(w)
        np.add.at(change,u,delta)
        np.add.at(change,v,-delta)
        count=np.bincount(np.r_[u,v],minlength=len(w))
        for n in np.flatnonzero(count):
            if n not in allowed:
                continue
            w[n]+=change[n]/count[n]
            w[n,np.argsort(w[n])[:-4]]=0
            w[n]/=w[n].sum()
            patch[int(n)]={names[g]:float(w[n,g]) for g in np.flatnonzero(w[n])}
        active=np.flatnonzero((count[i]+count[j])>0)
    return patch

def evaluate(folder,patch):
    objects=bpy.data.objects
    a,c=objects['Body'],objects['Suit']
    rig=next(o for o in objects if o.type=='ARMATURE')
    bones=[b.name for b in rig.data.bones]
    transfer=json.loads((folder/'transfer.json').read_text())
    def cloud(ob,changes):
        rows=weights(ob,rig)
        for i,row in changes.items():
            rows[i]=row
        xyz=np.array([list(v.co)+[1.] for v in ob.data.vertices])
        w=np.array([[row.get(b,0.) for b in bones] for row in rows])
        assert abs(w.sum(axis=1)-1).max()<1e-6 and np.max((w>0).sum(axis=1))<=4
        poly=[p.vertices[:] for p in ob.data.polygons]
        def place(matrices):
            co=np.einsum('ijk,ik->ij',(w@matrices).reshape(-1,3,4),xyz)
            return co,BVHTree.FromPolygons(co.tolist(),poly)
        return place
    body=cloud(a,{})
    suit=cloud(c,patch)
    mesh=c.data
    zone={i for _,_,ids in bands(mesh,weights(c,rig)) for i in ids}
    faces={p.index for p in mesh.polygons if zone.intersection(p.vertices)}
    i,j=np.array([e.vertices[:] for e in mesh.edges]).T
    def lengths(co):
        return np.linalg.norm(co[i]-co[j],axis=1)
    rest=lengths(np.array([v.co[:] for v in mesh.vertices]))
    conv=Matrix.Rotation(-1.57079632679,4,'X')
    result={}
    for name,f in transfer['frames'].items():
        matrices=np.array([list(conv.inverted()@Matrix(f['transforms'][b]).transposed()@conv)[:3]
                           for b in bones]).reshape(len(bones),12)
        _,t=body(matrices)
        co,u=suit(matrices)
        pairs=t.overlap(u)
        ratio=np.divide(lengths(co),rest,out=np.ones_like(rest),where=rest>.001)
        result[name]=dict(sleeve=sum(k in faces for _,k in pairs),all=len(pairs),
                          stretch=float(ratio.max()),edge=int(ratio.argmax()))
    return result

if __name__=='__main__':
    folder=Path(bpy.data.filepath).parent
    assert folder.parent.name=='fit04'
    dest=Path(sys.argv[sys.argv.index('--')+1])
    rig=next(o for o in bpy.data.objects if o.type=='ARMATURE')
    suit=bpy.data.objects['Suit']
    original=weights(suit,rig)
    region=collision_region(folder,suit.data) if '--local' in sys.argv else None
    patch=proposal(suit.data,original,'--relax' in sys.argv,region)
    if '--relax' in sys.argv:
        patch=constrain(folder,suit.data,original,patch)
    result=evaluate(folder,patch)
    worst=max((row['stretch'],k,row['edge']) for k,row in result.items())
    defects={k:v['sleeve'] for k,v in result.items() if v['sleeve']}
    decision='reject' if worst[0]>3 or defects else 'visual review'
    print(folder.name,len(patch),worst,defects,decision)
    with (dest/(folder.name+'.json')).open('x') as output:
        json.dump(dict(patch=patch,frames=result,decision=decision),output,indent=2)
