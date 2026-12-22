"""Deterministic endpoint collapse over Godot's imported vertex order. Blender Python."""
import json, sys, time, hashlib
from pathlib import Path
import numpy as np

root=Path(sys.argv[-1])
ratios={"Fixed":(.46,.19),"Hair":(.32,.10),"Leather":(.38,.16),"Cap":(.45,.2),
        "EyeMesh":(1.,1.),"Features":(.75,.45),"Hem":(1.,1.),"Cape":(1.,1.)}

def normals(points, faces):
    a,b,c=points[faces].transpose(1,0,2)
    return np.cross(b-a,c-a)

def simplify(p,f,target,protected):
    n=len(p)
    while len(f)>target:
        normal=normals(p,f)
        normal/=np.maximum(np.linalg.norm(normal,axis=1,keepdims=True),1e-18)
        edges=np.sort(np.vstack((f[:,[0,1]],f[:,[1,2]],f[:,[2,0]])),axis=1)
        codes,counts=np.unique(edges[:,0]*n+edges[:,1],return_counts=True)
        a,b=divmod(codes,n)
        locked=np.zeros(n,bool)
        locked[protected]=True
        locked[a[counts!=2]]=True
        locked[b[counts!=2]]=True
        # Both directions, fixed open boundaries and seams.
        src,dst=np.r_[a,b],np.r_[b,a]
        ok=~locked[src]
        src,dst=src[ok],dst[ok]
        if not len(src):break
        q=np.zeros((n,3,3))
        for vertex in f.T:
            np.add.at(q,vertex,normal[:,:,None]*normal[:,None,:])
        d=p[src]-p[dst]
        cost=np.einsum("ni,nij,nj->n",d,q[src],d)+.04*(d*d).sum(axis=1)
        neighbors=[set() for _ in range(n)]
        for x,y in zip(a.tolist(),b.tolist()):
            neighbors[x].add(y)
            neighbors[y].add(x)
        mapping=np.arange(n)
        selected=0
        reserved=set()
        for idx in np.argsort(cost,kind="stable").tolist():
            x,y=int(src[idx]),int(dst[idx])
            if x in reserved or y in reserved:continue
            if len(neighbors[x]&neighbors[y])!=2:continue
            mapping[x]=y
            reserved.update(neighbors[x])
            reserved.add(x)
            selected+=1
            if selected*2>=len(f)-target:break
        g=mapping[f]
        keep=(g[:,0]!=g[:,1])&(g[:,1]!=g[:,2])&(g[:,0]!=g[:,2])
        new=normals(p,g)
        bad=keep&((new*normal).sum(axis=1)<=np.maximum(1e-13,.25*np.linalg.norm(new,axis=1)))
        mapping[f[bad]]=f[bad]
        g=mapping[f]
        keep=(g[:,0]!=g[:,1])&(g[:,1]!=g[:,2])&(g[:,0]!=g[:,2])
        if keep.all():break
        f=g[keep]
    return f

def generate(key,spec):
    name,n,t=spec
    data=(root/(key+".raw")).read_bytes()
    p=np.frombuffer(data,"<f4",n*3).reshape(-1,3).astype(float)
    f=np.frombuffer(data,"<i4",offset=n*12).reshape(-1,3)
    assert len(f)==t and np.isfinite(p).all()
    result=[[n,t]]
    protected=np.zeros(n,bool)
    if name=="Fixed":
        protected=np.all((p>=low)&(p<=high),axis=1)
    blobs=[]
    for level,ratio in enumerate(ratios.get(name,(.42,.15)),1):
        f=simplify(p,f,int(t*ratio),protected)
        ids,indices=np.unique(f.ravel(),return_inverse=True)
        assert np.array_equal(ids[indices].reshape(-1,3),f)
        assert ids.min()>=0 and ids.max()<n
        assert np.all(np.linalg.norm(normals(p,f),axis=1)>0)
        blob=np.r_[len(ids),ids,indices].astype("<i4").tobytes()
        blobs.append(blob)
        result.append([len(ids),len(f)])
    return blobs,result

start=time.perf_counter()
stats={}
catalog=json.loads((root/"source.json").read_text())
vest=np.vstack([np.fromfile(root/(k+".raw"),"<f4",v[1]*3).reshape(-1,3)
                for k,v in catalog.items() if v[0]=="Vest"])
low,high=vest.min(axis=0)-.025,vest.max(axis=0)+.025
ratios["Vest"]=(1.,1.)
for key,spec in catalog.items():
    blobs,stats[key]=generate(key,spec)
    assert blobs==generate(key,spec)[0]
    for i,blob in enumerate(blobs,1):
        (root/(key+str(i)+".lod")).write_bytes(blob)
    print(spec[0],stats[key],flush=True)
(root/"levels.json").write_text(json.dumps(dict(stats=stats,seconds_with_repeat=time.perf_counter()-start,
    bytes=sum(p.stat().st_size for p in root.glob("*.lod")))))

