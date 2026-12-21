"""Frame cache for the isolated Compatibility experiment. Positions in rig space."""
import numpy as np
import deformation as lab
import sys

sections='--sections' in sys.argv
continuous='--continuous' in sys.argv

def temple(body,short):
    # A continuous strip behind the temples only. Never traverse the face.
    from mathutils.bvhtree import BVHTree
    from mathutils import Vector
    import bmesh
    tree=BVHTree.FromPolygons([v.co for v in body.data.vertices],[p.vertices[:] for p in body.data.polygons])
    bm=bmesh.new()
    bm.from_mesh(short.data)
    weights=bm.verts.layers.deform.verify()
    group=short.vertex_groups['head'].index
    prev=[]
    for j in range(7):
        row=[]
        for i,a in enumerate(np.linspace(1.09,2*np.pi-1.09,65)):
            u=j/6
            start=1.566+.044*max(0.,np.cos(a)+.52)+.004*np.cos(17*a)
            origin=Vector((0,-.052,start*(1-u)+1.626*u))
            ray=Vector((np.sin(a),-np.cos(a),0))
            hit=tree.ray_cast(origin+ray*.17,-ray,.17)[0]
            margin=.008+.002*np.cos(22*a)-.006*u**4-.009*max(0,1-min(i,64-i)/4)
            v=bm.verts.new((hit if hit is not None else origin+.07*ray)+float(margin)*ray)
            v[weights][group]=1.
            for layer in bm.verts.layers.float_color.values():
                v[layer]=(.085,.034,.02,1.)
            row.append(v)
        if prev:
            for i in range(1,len(row)):
                bm.faces.new((prev[i-1],prev[i],row[i],row[i-1])).smooth=True
        prev=row
    bm.to_mesh(short.data)
    bm.free()
    short.data.update()

def mark(ob,body):
    if continuous and ob.name=='Cape':
        # Shape a single yoke from the upper contour, not independent vertical hits.
        skin=lab.xyz(body.data)
        for i,v in enumerate(ob.data.vertices):
            j=i//64
            if j>=5:break
            x=2*(i%64)/63-1
            u=j/5
            neck=np.exp(-5*x*x)
            a=.155*x
            y0=-.027+.108*neck
            y=y0*(1-u)+.16*u
            z=1.469+.04*neck-.011*x*x
            near=skin[(abs(skin[:,0]-a)<.017)&(abs(skin[:,1]-y)<.018)&(skin[:,2]<1.505)]
            z=max(z-.145*u*u,near[:,2].max(initial=1.29)+.015)
            v.co=(a*(1+.12*u),y,z)
        base=lab.xyz(ob.data)[:320].reshape(5,64,3)
        for _ in range(4):
            base[:,1:-1,2]=.25*(base[:,:-2,2]+2*base[:,1:-1,2]+base[:,2:,2])
        for v,p in zip(ob.data.vertices,base.reshape(-1,3)):
            v.co=p
        ob.data.update()
    elif sections and ob.name=='Cape':
        for i,v in enumerate(ob.data.vertices):
            u=(i//64)/4
            if u>=1:break
            x=2*(i%64)/63-1
            v.co.y+=(1-u)*(.072*np.exp(-6*x*x)+.009)
            v.co.z+=(1-u)*.021
        ob.data.update()
    uv=ob.data.uv_layers.new(name='Sample')
    for loop in ob.data.loops:
        uv.data[loop.index].uv=((loop.vertex_index+.5)/len(ob.data.vertices),.5)

def smooth(a,n=3):
    for _ in range(n):
        a=(np.vstack([a[:1],a[:-1]])+2*a+np.vstack([a[1:],a[-1:]]))*.25
    return a

def hat(short):
    # Keep side locks, pull roots inward under the cap, leave the face open.
    for v in short.data.vertices:
        x,y,z=v.co
        f=min(1.,max(0.,(z-1.583)/.042))
        v.co=(x*(1-.28*f),-.052+(y+.052)*(1-.28*f),z)
    short.data.update()

class Cache:
    def __init__(self,body,ob,role,path):
        self.body,self.ob,self.role,self.path=body,ob,role,path
        self.rest=lab.xyz(ob.data).reshape(25,64,3)
        skin=lab.xyz(body.data)
        self.lower=(skin[:,2]<1.09)&(abs(skin[:,0])<.206)
        if continuous:
            self.lower=(skin[:,2]<1.09)&(abs(skin[:,0])<.34)
            edges=np.array([e.vertices[:] for e in body.data.edges])
            self.pairs=edges[self.lower[edges].all(1)]
        self.torso=(skin[:,2]<1.50)&(abs(skin[:,0])<.224)
        self.records=[]
        self.index={}
        self.edges=np.array([e.vertices[:] for e in ob.data.edges])
        self.base=self.lengths(self.rest.reshape(-1,3))
        self.base_area=self.area(self.rest)
        self.prev=None

    def area(self,p):
        x,y=p[:,:,0],p[:,:,1]
        return abs((x*np.roll(y,-1,1)-y*np.roll(x,-1,1)).sum(axis=1))*.5

    def lengths(self,p):
        return np.linalg.norm(p[self.edges[:,0]]-p[self.edges[:,1]],axis=1)

    def hem(self,skin,pose,pelvis):
        # Half rings respond to their own leg with a smooth transition at the centre.
        m=np.array(pelvis)
        local=(skin[self.lower]-m[:3,3])@m[:3,:3]
        if continuous:
            mids=skin[self.pairs].mean(axis=1)
            local=np.vstack([local,(mids-m[:3,3])@m[:3,:3]])
        if sections:
            return self.section_fit(local,pose,m)
        p=self.rest.copy()
        z=p[:,:,2].mean(1)
        h=(z[0]-z)[:,None]
        side=np.tanh(p[:,:,0]/.11)
        front=.5-.5*np.tanh((p[:,:,1]+.015)/.08)
        bounds=[]
        for sign in (-1,1):
            limb=local[local[:,0]*sign>-.028]
            cut=np.array([limb[abs(limb[:,2]-level)<.046,1].min(initial=-.1) for level in z])
            back=np.array([limb[abs(limb[:,2]-level)<.046,1].max(initial=.085) for level in z])
            bounds.append(smooth(np.column_stack([cut,back]),5))
        lo,hi=bounds
        fwd=np.maximum(0,-lo[:,0:1]-.102)*(.5-.28*side)+np.maximum(0,-hi[:,0:1]-.102)*(.5+.28*side)
        rear=np.maximum(0,lo[:,1:]-.082)*(.5-.28*side)+np.maximum(0,hi[:,1:]-.082)*(.5+.28*side)
        # Continue a fold below the knee rather than wrapping the shin.
        fwd=np.maximum.accumulate(fwd,axis=0)
        rear=np.maximum.accumulate(rear,axis=0)
        ease=np.clip((h-.023)/.17,0,1)
        ease=ease*ease*(3-2*ease)
        p[:,:,1]+=ease*((1-front)*rear-front*fwd)
        p[:,:,0]+=ease*side*(.014+.07*(fwd+rear))
        p[:,:,2]+=np.minimum(h*.34,(fwd*front+rear*(1-front))*.32)*ease
        q=p@m[:3,:3].T+m[:3,3]
        t=np.clip((np.arange(25)-1)/5,0,1)[:,None,None]
        return q*t+pose*(1-t)

    def section_fit(self,local,pose,m):
        # A convex cross-section keeps two legs inside one loose garment.
        p=self.rest.copy()
        angle=np.arange(64)*np.pi/32
        dirs=np.column_stack([np.sin(angle),-np.cos(angle)])
        dot=dirs@dirs.T
        inv=np.where(dot>.05,1/np.maximum(dot,.05),1e4)
        proj=local[:,:2]@dirs.T
        supports=[]
        for ring in p:
            z=ring[:,2].mean()
            band=proj[abs(local[:,2]-z)<(.045 if continuous else .031)]
            base=(ring[:,:2]@dirs.T).max(0)
            supports.append(np.maximum(base,band.max(0,initial=-1)+.012))
        hull=np.array(supports)
        # Retain ease below the leading knee, allowing gradual return towards the ankle.
        for j in range(5,25):
            hull[j]=np.maximum(hull[j],hull[j-1]-.009)
        hull=np.maximum(hull,smooth(hull,4))
        centre=np.column_stack([(hull[:,16]-hull[:,48])/2,(hull[:,32]-hull[:,0])/2])
        centres=centre@dirs.T
        radius=((hull-centres)[:,:,None]*inv[None,:,:]).min(axis=1)
        p[:,:,:2]=centre[:,None,:]+dirs[None,:,:]*(radius+.003*np.sin(angle*11)[None,:])[:,:,None]
        t=np.clip((np.arange(25)-1)/3,0,1)[:,None,None]
        if continuous:
            t=np.clip(np.arange(25)/2,0,1)[:,None,None]
            p[1:,:,:2]*=1.024
            p[1:,:,2]=p[1:,:,2].mean(1,keepdims=True)
        return (p@m[:3,:3].T+m[:3,3])*t+pose*(1-t)

    def cape(self,skin,pose,lower):
        p=pose.copy()
        # Sweep from shoulder to hem, against a shared envelope of the lower outfits.
        points=np.vstack([skin[self.torso]]+[v[0] for v in lower.values()])
        grid=np.full((160,120),-.9)
        def idx(q):
            return np.clip(((q[...,2]+.2)*88).astype(int),0,159),np.clip((q[...,0]*88+60).astype(int),0,119)
        np.maximum.at(grid,idx(points),points[:,1])
        for _ in range(3):
            grid=np.maximum.reduce([grid]+[np.roll(grid,d,a) for d in (-1,1) for a in (0,1)])
        back=grid[idx(p)]
        target=np.maximum(p[:,:,1],back+.018)
        for _ in range(5):
            target=np.maximum(target,smooth(target,1))
            target=np.maximum(target,.25*(np.roll(target,1,1)+np.roll(target,-1,1)+2*target))
        p[:,:,1]+=np.clip((np.arange(25)[:,None]-2)/3,0,1)*(target-p[:,:,1])
        p[:3,:,2]+=.01
        p[1:4]=smooth(p[:5].reshape(5,-1),2).reshape(5,64,3)[1:4]
        if continuous:
            p[:4]=pose[:4]
            p[4:]=smooth(p[4:].reshape(21,-1),1).reshape(21,64,3)
        elif sections:
            # Continuous shoulder yoke, with a curved cut-out for the neck.
            for j in range(4):
                u=j/4
                p[j]=(1-u)*pose[0]+u*p[4]
                p[j,:,2]+=(1-u)*.018*np.sin(np.pi*u)
            p[4:]=smooth(p[4:].reshape(21,-1),1).reshape(21,64,3)
        return p

    def frame(self,key,pelvis,lower,reuse=None):
        ob=self.ob
        skin=lab.xyz(lab.ev(self.body))
        pose=lab.xyz(lab.ev(ob)).reshape(25,64,3)
        p=reuse if reuse is not None else (self.cape(skin,pose,lower) if self.role=='Cape' else self.hem(skin,pose,pelvis))
        if '--probe043' in sys.argv and self.role=='Hem':
            from forms043 import project
            p=project(p,self.body)
        p=p.astype(np.float16).astype(float)
        # Apply the same quantized surface for BVH checks and playback.
        ob.modifiers[0].show_viewport=False
        ob.data.vertices.foreach_set('co',p.astype(np.float32).ravel())
        ob.data.update()
        import bpy
        bpy.context.view_layer.update()
        normals=np.empty(p.size,np.float32)
        ob.data.vertices.foreach_get('normal',normals)
        q=p.reshape(-1,3)
        n=normals.reshape(-1,3)
        self.index[key]=len(self.records)
        self.records.append(np.column_stack([q[:,0],q[:,2],-q[:,1],np.ones(len(q)),n[:,0],n[:,2],-n[:,1],np.zeros(len(q))]).astype('<f2'))
        ratio=self.lengths(q)/np.maximum(.001,self.base)
        edge=np.linalg.norm(np.diff(p[-1],axis=0),axis=1)
        area=self.area(p)/np.maximum(.00001,self.base_area)
        return dict(minimum=float(ratio.min()),edge=float(edge.max()),volume=float(area[6:].mean()),
                    anchor=float(np.linalg.norm(p[0]-pose[0],axis=1).max()))

    def reset(self):
        self.ob.data.vertices.foreach_set('co',self.rest.astype(np.float32).ravel())
        self.ob.data.update()
        self.ob.modifiers[0].show_viewport=True

    def finish(self):
        buf=np.array(self.records).tobytes()
        self.path.write_bytes(buf)
        return dict(samples=self.index,cache_bytes=len(buf))
