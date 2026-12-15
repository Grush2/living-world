"""Blender deformation measurements on independent evaluated copies."""
import bpy, json, math
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

def clone(ob,name):
    copy=ob.copy()
    copy.data=bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.context.scene.collection.objects.link(copy)
    copy.name=name
    copy.modifiers.clear()
    copy.modifiers.new('Deform','ARMATURE').object=rig
    copy.hide_render=True
    return copy

def xyz(mesh):
    a=np.empty(3*len(mesh.vertices),np.float32)
    mesh.vertices.foreach_get('co',a)
    return a.reshape(-1,3).astype(float)

def ev(ob):
    return ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data

def weights(ob):
    groups={g.index:g.name for g in ob.vertex_groups if g.name in rig.data.bones}
    return [{groups[g.group]:g.weight for g in v.groups if g.group in groups and g.weight>0} for v in ob.data.vertices]

def setup(armature,body,suit,folder,args):
    global rig, bare, raw, out, options
    rig,out,options=armature,folder,args
    bare=clone(body,'Full')
    raw=clone(suit,'Native')
    print('SAMPLES',len(bare.data.vertices),len(raw.data.vertices))

def ease_short_sleeves(ob):
    """04 only. Ease out the two cuff loops, feather over adjacent rings."""
    from collections import Counter
    counts=Counter(e for p in ob.data.polygons for e in p.edge_keys)
    mesh=ob.data
    border={i for e,n in counts.items() if n==1 for i in e
            if abs(mesh.vertices[i].co.x)>.15 and mesh.vertices[i].co.z>1.16}
    assert len(border)==40
    done=set()
    delta={}
    for distance in (.012,.010,.006,.003):
        for i in sorted(border):
            v=mesh.vertices[i]
            delta[i]=v.normal.copy()*distance
        done.update(border)
        border={i for e in counts if border.intersection(e) for i in e}-done
    for i,d in delta.items():
        mesh.vertices[i].co+=d
    mesh.update()
    (out/'ease.json').write_text(json.dumps({k:list(v) for k,v in delta.items()}))

def prepare(body,suit,eyes,metrics):
    global skin, cloth, eye, before, full4
    skin,cloth,eye=body,suit,eyes
    before=clone(cloth,'Four')
    full4=clone(bare,'FullFour')
    for v in full4.data.vertices:
        items=sorted([(g.weight,g.group) for g in v.groups if full4.vertex_groups[g.group].name in rig.data.bones],reverse=True)
        for w,i in items[4:]:
            full4.vertex_groups[i].remove([v.index])
        for w,i in items[:4]:
            full4.vertex_groups[i].add([v.index],w/sum(x for x,_ in items[:4]),'REPLACE')
    global data
    data=metrics

def solve(ob,transforms):
    # Limit the change in bone influence only across overstretched mesh edges.
    names=[g.name for g in ob.vertex_groups if g.name in rig.data.bones]
    initial=weights(ob)
    w=np.array([[row.get(k,0) for k in names] for row in initial])
    orig=w.copy()
    co=xyz(ob.data)
    edge=np.array([tuple(e.vertices) for e in ob.data.edges])
    i,j=edge.T
    rest=np.linalg.norm(co[i]-co[j],axis=1)
    # Cache only joints implicated by the trial motions.
    moved=np.array([t for t in transforms])
    selected=[rig.data.bones.find(n) for n in names]
    matrices=moved[:,selected,:3,:]
    variants=[np.load(out.parent.parent/('samples04' if '--second' in options else 'samples01')/id/'coords.npz')[ob.name] for id in 'ABC']
    assert np.allclose(variants[1],co,atol=.000001)
    homogeneous=np.stack([np.column_stack((x,np.ones(len(x)))) for x in variants])
    lens=np.stack([np.linalg.norm(x[i]-x[j],axis=1) for x in variants])
    def worst(active):
        result=np.ones(len(active))
        u,v=i[active],j[active]
        nodes,order=np.unique(np.r_[u,v],return_inverse=True)
        for mat in matrices:
            loc=(w[nodes]@mat.reshape(len(names),12)).reshape(-1,3,4)
            points=np.einsum('ijk,aik->aij',loc,homogeneous[:,nodes])[:,order]
            ratios=np.linalg.norm(points[:,:len(u)]-points[:,len(u):],axis=2)/np.maximum(.001,lens[:,active])
            result=np.maximum(result,ratios.max(axis=0))
        return result
    active=np.flatnonzero(rest>.001)
    for step in range(120):
        r=worst(active)
        fail=r>2.06
        if not fail.any():
            break
        idx=active[fail]
        u,v=i[idx],j[idx]
        delta=(w[v]-w[u])*np.minimum(.43,.45*(r[fail]-2)/(r[fail]-1))[:,None]
        change=np.zeros_like(w)
        np.add.at(change,u,delta)
        np.add.at(change,v,-delta)
        counts=np.bincount(np.r_[u,v],minlength=len(w))
        nodes=np.flatnonzero(counts)
        w[nodes]+=change[nodes]/counts[nodes,None]
        # Hold the same four-influence delivery budget throughout relaxation.
        for n in nodes:
            w[n,np.argsort(w[n])[:-4]]=0
            w[n]/=w[n].sum()
        active=np.flatnonzero(((counts[i]+counts[j])>0)&(rest>.001))
    return {str(k):{names[g]:float(w[k,g]) for g in np.flatnonzero(w[k])}
            for k in np.flatnonzero(np.max(abs(w-orig),axis=1)>1e-7)}

def assign(ob,changes):
    for k,row in changes.items():
        v=ob.data.vertices[int(k)]
        for idx in [g.group for g in v.groups if ob.vertex_groups[g.group].name in rig.data.bones]:
            ob.vertex_groups[idx].remove([v.index])
        for name,val in row.items():
            (ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)).add([v.index],val,'REPLACE')
    ob.data.update()

def correct(poses,apply,metrics):
    global fixed
    fixed=clone(full4,'Fixed')
    if out.name.startswith('B'):
        matrices=[]
        training=list(poses.values())
        if '--primary' in options:
            from motions import frames, group
            training.extend(p for key,p in frames() if group(key)=='primary' and key.endswith('5'))
        for settings in training:
            apply(settings)
            matrices.append([list(map(list,rig.pose.bones[b.name].matrix @ b.matrix_local.inverted())) for b in rig.data.bones])
        apply({})
        plan=[solve(o,matrices) for o in (full4,before)]
        if '--sleeves' in options and '--second' in options:
            from pathlib import Path
            directory=Path(options[options.index('--sleeves')+1])
            records=[json.loads((directory/(name+'.json')).read_text()) for name in 'ABC']
            if '--primary' not in options or '--ease' in options or any(
                r['decision']!='visual review' or r['patch']!=records[0]['patch'] for r in records):
                raise ValueError('Only a shared screened patch on the first weight correction is allowed')
            plan[1].update(records[0]['patch'])
    else:
        plan=json.loads((out.parent/'B/plan.json').read_text())
    (out/'plan.json').write_text(json.dumps(plan,sort_keys=True))
    assign(fixed,plan[0])
    assign(cloth,plan[1])
    from mathutils.kdtree import KDTree
    lookup=KDTree(len(full4.data.vertices))
    for v in full4.data.vertices:
        lookup.insert(v.co,v.index)
    lookup.balance()
    mapped={}
    for v in skin.data.vertices:
        _,index,distance=lookup.find(v.co)
        assert distance<1e-5
        if str(index) in plan[0]:
            mapped[str(v.index)]=plan[0][str(index)]
    assign(skin,mapped)
    for o in (skin,cloth):
        from hashlib import sha256
        m=metrics['meshes'][o.name]
        current=weights(o)
        m.update(weights=sha256(json.dumps(current,sort_keys=True).encode()).hexdigest(),
                 max_after=max(map(len,current)),zero=sum(not r for r in current),
                 error=max(abs(sum(r.values())-1) for r in current))
    print('PATCH',list(map(len,plan)))


def arm(deg,split=True):
    # Angle of the humerus in the frontal plane, measured from vertical down.
    bone=rig.data.bones['upperarm_l']
    d=bone.tail_local-bone.head_local
    rest=math.degrees(math.atan2(d.x,-d.z))
    clav=max(0,deg-45)*.30 if split else 0
    return {'clavicle_l':('Y',-clav),'upperarm_l':('Y',rest-deg+clav)}

def measurement(ob):
    edge=np.array([tuple(e.vertices) for e in ob.data.edges])
    def lengths(co):
        return np.linalg.norm(co[edge[:,0]]-co[edge[:,1]],axis=1)
    co=xyz(ob.data)
    rest=lengths(co)
    def sample():
        cur=xyz(ev(ob))
        val=lengths(cur)
        ratio=np.divide(val,rest,out=np.ones_like(val),where=rest>.001)
        i=int(np.argmax(ratio))
        return dict(max=float(ratio[i]),p95=float(np.percentile(ratio[rest>.001],95)),count=int(sum(ratio>3)),
            mm=float((val[i]-rest[i])*1000),max_mm=float(max(val-rest)*1000),edge=i,
            anomalies=np.flatnonzero(ratio>3).tolist(),displacement=float(max(np.linalg.norm(cur-co,axis=1))))
    return sample

def inspect(poses,apply):
    all_poses={**poses,**{f'{d}_{k}':arm(d,k=='split') for d in (30,60,90,120) for k in ('fixed','split')}}
    if '--samples' in options:
        np.savez(out/'coords.npz',FullFour=xyz(full4.data),Four=xyz(before.data))
        (out/'contacts.json').write_text(json.dumps(contacts(ev(skin),ev(cloth))))
        return
    correct(all_poses,apply,data)
    samples={o.name:measurement(o) for o in (bare,full4,fixed,raw,before,cloth,skin)}
    report={}
    for name,p in all_poses.items():
        apply(p)
        row={key:sample() for key,sample in samples.items()}
        for ob in (raw,bare):
            ob.modifiers[0].use_deform_preserve_volume=True
            row[ob.name+'DQ']=samples[ob.name]()
            ob.modifiers[0].use_deform_preserve_volume=False
        report[name]=row
        if name in ('neutral','arm','120_split','stride','squat','head'):
            row['contacts']=contacts(ev(skin),ev(cloth))
        d=rig.pose.bones['upperarm_l']
        row['angle']=math.degrees(math.atan2(d.tail.x-d.head.x,d.head.z-d.tail.z))
    apply({})
    ids=sorted({i for r in report.values() for i in r['Four']['anomalies']})
    links=[set() for _ in before.data.vertices]
    for e in before.data.edges:
        i,j=e.vertices
        links[i].add(j)
        links[j].add(i)
    w0,w1,w2=map(weights,(raw,before,cloth))
    def info(i):
        return dict(vertex=i,xyz=list(cloth.data.vertices[i].co),native=w0[i],limited=w1[i],result=w2[i],neighbors=sorted(links[i]))
    ids=sorted(set(ids)|{i for r in report.values() for i in r['Suit']['anomalies']})
    diag={i:[info(j) for j in before.data.edges[i].vertices] for i in ids}
    wrong=[i for i,v in enumerate(before.data.vertices) if v.co.z<.8 and abs(v.co.x)>.04 and
           w1[i].get('thigh_'+('r' if v.co.x>0 else 'l'),0)>.1]
    full_ids=sorted({i for r in report.values() for i in r['Full']['anomalies']})
    full_w=list(map(weights,(bare,full4,fixed)))
    full_diag={i:[dict(index=j,point=list(bare.data.vertices[j].co),influences=[w[j] for w in full_w]) for j in bare.data.edges[i].vertices] for i in full_ids}
    (out/'diagnosis.json').write_text(json.dumps(dict(samples=report,edges=diag,body_edges=full_diag,opposite=wrong),indent=1))
    print('OPPOSITE',len(wrong),'BAD',len(ids))
    finish(poses,apply)

def finish(poses,apply):
    stages={**{str(d):arm(d) for d in (30,60,90,120)},**{k:poses[k] for k in ('stride','squat','elbow','knee')}}
    frames={}
    conv=Matrix.Rotation(-math.pi/2,4,'X')
    # Blender (x,y,z) -> glTF (x,z,-y).
    for name,p in stages.items():
        apply(p)
        bounds={}
        for ob in [skin,cloth]:
            verts=xyz(ev(ob))[:,[0,2,1]]
            verts[:,2]*=-1
            bounds[ob.name]=[list(verts.min(axis=0)),list(verts.max(axis=0))]
        frames[name]=dict(bounds=bounds,offset=rig.location.z,
            transforms={b.name:[list(v) for v in (conv @ b.matrix @ b.bone.matrix_local.inverted() @ conv.inverted()).transposed()] for b in rig.pose.bones})
    (out/'frames.json').write_text(json.dumps(frames))
    apply({})
    if out.name.endswith('repeat'):
        return
    from views import views
    views(out,rig,skin,cloth,eye,before,full4,fixed,arm,poses,apply,'--second' in options)


def contacts(a,c):
    def tree(m):
        return BVHTree.FromPolygons([v.co for v in m.vertices],[p.vertices[:] for p in m.polygons])
    t,u=tree(a),tree(c)
    pairs=t.overlap(u)
    # Test skin near crossing faces, not a count of visible defects.
    directions=[Vector((math.cos(i*math.pi/4),math.sin(i*math.pi/4),z)).normalized()
                for z in (-.32,.32) for i in range(8)]
    stats=dict(pairs=len(pairs),contact=0,hidden=0,exposed_edge=0,interior=0)
    lengths={}
    for p in c.polygons:
        for edge in p.edge_keys:
            lengths[edge]=lengths.get(edge,0)+1
    border={x for e,n in lengths.items() if n==1 for x in e}
    suspects=[]
    for i in sorted(set(i for i,j in pairs)):
        poly=a.polygons[i]
        status=0
        for vertex in poly.vertices:
            p=a.vertices[vertex].co
            q,n,k,dist=u.find_nearest(p)
            if (p-q).dot(n)<.0005:
                continue
            status=max(status,1)
            if any(not t.ray_cast(p+d*.0001,d)[0] and not u.ray_cast(p+d*.0001,d)[0] for d in directions if d.dot(poly.normal)>.1):
                rim=any(v in border for v in c.polygons[k].vertices)
                status=max(status,2 if rim else 3)
        stats[('contact','hidden','exposed_edge','interior')[status]]+=1
        if status==3:
            suspects.append([i,list(poly.center)])
    stats['suspects']=suspects
    return stats
