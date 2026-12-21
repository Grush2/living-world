"""Inverse skinning for sparse, pose-dependent corrections. No rest edits."""
import numpy as np
from mathutils.bvhtree import BVHTree
import deformation as lab

def correct(ob,ts,body=None):
    base=lab.xyz(ob.data)
    co=lab.xyz(lab.ev(ob))
    q=co.copy()
    edge=np.array([e.vertices[:] for e in ob.data.edges])
    a,b=edge.T
    rest=np.linalg.norm(base[a]-base[b],axis=1)
    if body:
        mesh=lab.ev(body)
        tree=BVHTree.FromPolygons([v.co for v in mesh.vertices],[p.vertices[:] for p in mesh.polygons])
        for i,v in enumerate(co):
            pt,n,_,d=tree.find_nearest(v)
            if d<.045 and np.dot(v-pt,n)<.002:
                q[i]+=np.array(n)*min(.024,.002-np.dot(v-pt,n))
    for _ in range(12):
        delta=q[a]-q[b]
        dist=np.linalg.norm(delta,axis=1)
        active=(dist>rest*(1.55 if body else 2.64))&(rest>.001)
        if not active.any():break
        i,j=a[active],b[active]
        step=delta[active]*(1-rest[active,None]*(1.55 if body else 2.64)/dist[active,None])*.48
        corr=np.zeros_like(co)
        np.add.at(corr,i,-step)
        np.add.at(corr,j,step)
        q+=corr/np.maximum(1,np.bincount(np.r_[i,j],minlength=len(co)))[:,None]
    weights=lab.weights(ob)
    delta=np.zeros_like(q)
    for i in np.flatnonzero(np.linalg.norm(q-co,axis=1)>1e-6):
        mat=sum(w*np.array(ts[n].to_3x3()) for n,w in weights[i].items())
        x=np.linalg.pinv(mat)@(q[i]-co[i])
        delta[i]=x*min(1,(.025 if body else .014)/max(1e-9,np.linalg.norm(x)))
    return delta

def bake(ob,samples,pose,transforms,channels,body=None):
    result={}
    neutral=lab.xyz(ob.data)
    if not ob.data.shape_keys:ob.shape_key_add(name='Basis',from_mix=False)
    for label,bones in samples.items():
        key=ob.name+'_'+label
        pose(label)
        ts=transforms(label)
        delta=correct(ob,ts,body)
        if not np.any(delta):continue
        form=ob.shape_key_add(name=key,from_mix=False)
        form.data.foreach_set('co',(neutral+delta).astype('f').ravel())
        form.value=0.
        for k,ch in channels.items():
            t=transforms(k)
            angle=max(ts[n].to_quaternion().rotation_difference(t[n].to_quaternion()).angle for n in bones)
            ch[key]=0. if k=='reference' else max(0.,1-(angle/.65)**2)**2
        result[key]=[int(np.count_nonzero(np.linalg.norm(delta,axis=1))),float(np.max(np.linalg.norm(delta,axis=1)))]
    pose('reference')
    return result

def project(p,body):
    # Local quasi-static constraints in Blender, baked before FP16 quantisation.
    mesh=lab.ev(body)
    tree=BVHTree.FromPolygons([v.co for v in mesh.vertices],[f.vertices[:] for f in mesh.polygons])
    delta=np.zeros_like(p)
    for i,row in enumerate(p[1:],1):
        for j,v in enumerate(row):
            pt,n,_,d=tree.find_nearest(v,.032)
            if pt is not None:
                penetration=.0025-np.dot(v-pt,n)
                if penetration>0:delta[i,j]=np.array(n)*min(.018,penetration)
    for _ in range(4):
        # Edge springs resist changes relative to the driven panel.
        delta[1:-1]=.76*delta[1:-1]+.06*(delta[2:]+delta[:-2]+np.roll(delta[1:-1],1,1)+np.roll(delta[1:-1],-1,1))
    return p+delta
