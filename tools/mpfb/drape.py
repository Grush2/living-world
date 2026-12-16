"""Перенос офлайн-расчёта Blender Cloth в набор общих относительных форм."""
import time
from math import sin,cos,pi
import bpy
import numpy as np
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
import deformation as lab

def soft_cap(body,hair,mesh,grid,cropped=False):
    # Радиальная посадка по поверхности, с более узким околышем и мягкой макушкой.
    data=body.data
    surface=BVHTree.FromPolygons([v.co for v in data.vertices],[p.vertices[:] for p in data.polygons])
    short=hair.copy()
    short.data=hair.data.copy()
    short.name='Short'
    bpy.context.scene.collection.objects.link(short)
    center=-.052
    for v in short.data.vertices:
        x,y,z=v.co
        # У короткой причёски сохраняем видимый затылок ниже околыша.
        a=min(1.,max(0.,(z-1.601)/.025 if cropped else (z-1.583)/.04))
        v.co=(x*(1-.46*a),center+(y-center)*(1-.49*a),z-.7*max(0.,z-1.637))
    short.data.update()
    top=max(v.co.z for v in data.vertices)
    points,shade=[],[]
    rings=[(1.639,.006),(1.628,.006),(1.628,.012),(1.635,.014),(1.645,.014),(1.648,.009)]
    rings.extend((1.65+(top-1.651)*i/14,.009) for i in range(15))
    for z,margin in rings:
        ring=[]
        for j in range(64):
            angle=j*pi/32
            ray=Vector((sin(angle),-cos(angle),0))
            hit,normal,_,_=surface.ray_cast(Vector((0,center,z))+ray*.23,-ray,.23)
            if hit is None:
                hit=Vector((0,center,z))+ray*.009
                normal=Vector((0,0,1))
            ring.append(np.array(hit)+margin*np.array(ray)+[0.,0.,.007*max(0.,(z-1.65)/(top-1.65))])
        ring=np.array(ring)
        for _ in range(2):
            ring=(np.roll(ring,1,0)+np.roll(ring,-1,0)+2*ring)/4
        points.extend(ring.tolist())
        shade.extend([.65 if z<1.646 else 1.]*64)
    mesh('Cap',points,grid(64,len(rings))+[tuple(range(len(points)-64,len(points)))],
         [{'head':1.}]*len(points),shade)

def bake(body,ob,rig,frames,labels,transforms,morph,root,name,lower=None):
    start=time.perf_counter()
    scene=bpy.context.scene
    scene.render.fps=24
    ref='reference'
    pace=['pace%03d'%((j+12)%48) for j in range(48)]
    timeline=[ref]*10+pace*2+[ref]*9
    for prefix in ('sit','knees','armsL','armsR','holdTurn','holdStep','holdReach'):
        if prefix=='holdTurn':
            for key in ('stride','elbow','turn5'):
                timeline+=[key]*4+[ref]*6
        seq=[k for k in labels if k.startswith(prefix)]
        timeline+=seq
        if prefix.startswith(('arms','hold')):
            timeline+=seq[-2::-1]
        timeline+=[ref]*7
    scene.frame_end=len(timeline)
    if lower is not None:
        import layer_fit
        timeline=[ref]*10+pace*2+[ref]*12
        for prefix in ('sit','knees','armsL','armsR','holdTurn','holdStep','holdReach','blend','novel'):
            seq=[k for k in labels if k.startswith(prefix)]
            timeline+=seq
            if prefix.startswith(('arms','hold')):
                timeline+=seq[-2::-1]
            timeline+=[ref]*10
        scene.frame_end=len(timeline)
    body.modifiers.new('Contact','COLLISION')
    body.collision.thickness_outer=.004
    group=ob.vertex_groups.new(name='Pin')
    group.add(list(range(256 if ob.name=='Cape' else 128)),1.,'REPLACE')
    cloth=ob.modifiers.new('Fabric','CLOTH')
    cloth.settings.vertex_group_mass='Pin'
    cloth.settings.quality=7
    cloth.settings.mass=.22
    cloth.settings.bending_stiffness=.4
    cloth.collision_settings.use_collision=True
    cloth.collision_settings.distance_min=.006
    cloth.collision_settings.collision_quality=4
    cloth.point_cache.frame_end=len(timeline)
    # Привязка ткани в обратное пространство скелета до сжатия.
    weights=lab.weights(ob)
    bones=sorted({n for w in weights for n in w})
    mat=np.array([[w.get(n,0.) for n in bones] for w in weights])
    rest=lab.xyz(ob.data)
    inv={}
    for i,label in enumerate(timeline,1):
        ts=transforms(label)
        if label not in inv:
            summed=(mat@np.array([np.array(ts[n]).reshape(16) for n in bones])).reshape(-1,4,4)
            inv[label]=np.linalg.inv(summed)
        for b in rig.pose.bones:
            m=b.bone.matrix_local
            b.matrix_basis=m.inverted()@(ts[b.parent.name].inverted() if b.parent else Matrix.Identity(4))@ts[b.name]@m
            for path in ('location','rotation_quaternion' if b.rotation_mode=='QUATERNION' else 'rotation_euler','scale'):
                b.keyframe_insert(data_path=path,frame=i)
    cache={}
    worst=0.
    sample=lab.measurement(ob)
    raw={}
    for i,label in enumerate(timeline,1):
        scene.frame_set(i)
        if label in cache and not label.startswith('pace'):
            continue
        coords=lab.xyz(lab.ev(ob))
        if lower is not None:
            raw[label]=len(BVHTree.FromPolygons(*layer_fit.intersections(body)).overlap(
                BVHTree.FromPolygons(*layer_fit.intersections(ob))))
            if ob.name=='Cape':
                layer_fit.rear_envelope(coords,[v[0] for v in lower[label].values()])
        assert np.isfinite(coords).all()
        worst=max(worst,sample()['max'])
        cache[label]=(np.einsum('ijk,ik->ij',inv[label][:,:3,:3],coords)+inv[label][:,:3,3]-rest).ravel()
    ob.modifiers.remove(cloth)
    body.modifiers.remove(body.modifiers[-1])
    rig.animation_data_clear()
    for b in rig.pose.bones:
        b.matrix_basis=Matrix.Identity(4)
    scene.frame_set(1)
    ob.vertex_groups.remove(group)
    cache[ref]=np.zeros(rest.size)
    keys=[key for key in cache if not key.startswith('novel' if lower is not None else 'hold')]
    x=np.array([cache[k] for k in keys])
    # Базис обучается только на основных движениях. Контрольные клипы проецируются отдельно.
    eigen,u=np.linalg.eigh(x@x.T)
    rank=20 if ob.name=='Cape' else 36
    basis=(u[:,-rank:].T@x)/np.sqrt(np.maximum(eigen[-rank:],1e-10))[:,None]
    scale=np.maximum(np.abs(x@basis.T).max(axis=0)*1.12,1e-6)
    forms={'Drape%02d'%j:(vec*s).reshape(-1,3) for j,(vec,s) in enumerate(zip(basis,scale))}
    morph(ob,forms)
    for block in list(ob.data.shape_keys.key_blocks)[1:]:
        block.slider_min=-1.
    channels={}
    for label in labels:
        key=label
        if lower is not None:
            key={'stride':'blend012','turn5':'blend048','elbow':'blend060'}.get(label,label)
        if label.startswith('walk'):
            key='pace%03d'%(3*int(label[-2:]))
        if label.startswith('rise'):
            key='sit%03d'%((int(label[-2:])*4)%48)
        if label.startswith(('knee_up','left')):
            key='knees%03d'%((30 if label.startswith('knee') else 0)+3*int(label[-1]))
        if label=='raise120':
            key='armsL12'
        channels[label]=dict(zip(forms,np.clip((cache.get(key,cache[ref])@basis.T)/scale,-1.,1.).tolist()))
    return dict(tracks=channels,raw_peak=worst,**({'before_projection':raw} if lower is not None else {}),seconds=time.perf_counter()-start,
                raw_bytes=len(cache)*rest.size*4,rank=rank)
