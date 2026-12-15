"""Blender read-only measurements on ART-PIPE-002.4 fit04 delivery copies."""
import collections
import json
import sys
from pathlib import Path
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

def loops(mesh):
    counts=collections.Counter(e for p in mesh.polygons for e in p.edge_keys)
    if max(counts.values())>2:
        raise ValueError('Non-manifold garment')
    adj=collections.defaultdict(set)
    border=collections.defaultdict(set)
    for (i,j),n in counts.items():
        adj[i].add(j)
        adj[j].add(i)
        if n==1:
            border[i].add(j)
            border[j].add(i)
    if any(len(x)!=2 for x in border.values()):
        raise ValueError('Ambiguous open edges')
    pending=set(border)
    while pending:
        ring={min(pending)}
        done=set()
        while ring:
            done.update(ring)
            ring=set.union(*(border[i] for i in ring))-done
        pending-=done
        yield done,adj

def bands(mesh,weights):
    for rim,adj in loops(mesh):
        for side in ('l','r'):
            key='upperarm_'+side
            if np.mean([weights[i].get(key,0) for i in rim])<.65:
                continue
            seen=set()
            layer=rim
            for depth in range(8):
                if not layer:
                    break
                yield key,depth,sorted(layer)
                seen.update(layer)
                layer=set.union(*(adj[i] for i in layer))-seen

def weights(ob,rig):
    groups={g.index:g.name for g in ob.vertex_groups if g.name in rig.data.bones}
    return [{groups[g.group]:g.weight for g in v.groups if g.group in groups and g.weight>0}
            for v in ob.data.vertices]

def diagnose(folder):
    objects=bpy.data.objects
    a,c=objects['Body'],objects['Suit']
    rig=next(o for o in objects if o.type=='ARMATURE')
    wa,wc=weights(a,rig),weights(c,rig)
    mesh=c.data
    source=json.loads((folder/'study.json').read_text())
    transfer=json.loads((folder/'transfer.json').read_text())
    assert len(mesh.vertices)==len(wc)
    info=[]
    zone=set()
    for key,k,ids in bands(mesh,wc):
        zone.update(ids)
        info.append(dict(bone=key,layer=k,count=len(ids),
                         ranges={name:np.percentile([wc[i].get(name,0) for i in ids],[0,50,100]).tolist()
                                 for name in (key,'clavicle_'+key[-1],'spine_03')}))
    faces={p.index for p in mesh.polygons if zone.intersection(p.vertices)}
    conv=Matrix.Rotation(-1.57079632679,4,'X')
    poses={}
    for name in ('reference','reach5','rise06','back5','combo5','lift5'):
        transforms={k:conv.inverted()@Matrix(v).transposed()@conv
                    for k,v in transfer['frames'][name]['transforms'].items()}
        def average(face,rows,point):
            return sum(((transforms[b]@point)*w for i in face.vertices for b,w in rows[i].items()),
                       Vector())/len(face.vertices)
        cases=[]
        for i,j,rim,depth,hits,pos in source['frames'][name]['pairs']:
            if j not in faces:
                continue
            p,q=a.data.polygons[i],mesh.polygons[j]
            gap=(average(p,wa,p.center)-average(q,wc,p.center)).length*1000
            cases.append(dict(body=i,cloth=j,rim=rim,visible_samples=hits,weight_gap_mm=gap,
                              skin_weights=[wa[k] for k in p.vertices],fabric_weights=[wc[k] for k in q.vertices]))
        poses[name]=cases
    return dict(bands=info,poses=poses)

if __name__=='__main__':
    folder=Path(bpy.data.filepath).parent
    assert folder.parent.name=='fit04'
    result=diagnose(folder)
    path=Path(sys.argv[sys.argv.index('--')+1])/(folder.name+'.diagnosis.json')
    with path.open('x') as output:
        json.dump(result,output,indent=2)
    print(folder.name,[(k,len(v),round(max((x['weight_gap_mm'] for x in v),default=0),2))
                       for k,v in result['poses'].items()])
