"""Blender в фоне. Сверка выгруженных текстур с позами Godot и исходными формами."""
import json
import sys
import hashlib
from pathlib import Path
import numpy as np
from mathutils.bvhtree import BVHTree

root = Path(sys.argv[-1])
data = root/"data"
meta = json.loads((root/"geometry.json").read_text())
bat = np.fromfile(data/"bat","<f4").reshape(len(meta["keys"]),54,3,4)
rows = []
all_errors = [[],[],[],[]]
for digest,size in meta["sizes"].items():
    raw=(data/digest).read_bytes()
    assert len(raw)==size and hashlib.sha256(raw).hexdigest()==digest

def load_mesh(model, name, spec):
    count, indices, labels, panel = spec
    key=model+"_"+name
    with (data/key).open("rb") as f:
        base=np.fromfile(f,"<f4",count*6).reshape(2,count,3)
        tris=np.fromfile(f,"<i4",indices).reshape(-1,3)
        assert tris.min()>=0 and tris.max()<count
        edges=np.unique(np.sort(np.vstack([tris[:,[0,1]],tris[:,[1,2]],tris[:,[0,2]]]),axis=1),axis=0)
        lengths=np.linalg.norm(base[0,edges[:,0]]-base[0,edges[:,1]],axis=1)
        valid=lengths>.001
        obj=dict(base=base,tris=tris.tolist(),edges=edges[valid],lengths=lengths[valid])
        if panel:
            uv=np.fromfile(f,"<f4").reshape(count,2)
            obj["col"]=(uv[:,0]*1600).astype(int)
            assert obj["col"].min()>=0 and obj["col"].max()<1600
            obj["map"]=np.fromfile(data/(model+".map"),"<f4").astype(int)
            obj["vat"]=np.fromfile(root.parent/(model+".bin"),"<f2").reshape(-1,1600,2,4)
            return obj
        ids=np.fromfile(f,"<f4",count*4).reshape(count,4).astype(int)
        weights=np.fromfile(f,"<f4",count*4).reshape(count,4)
        assert ids.min()>=0 and ids.max()<53 and np.max(abs(weights.sum(axis=1)-1))<.0001
        obj.update(ids=ids,weights=weights,labels=labels)
        if labels:
            obj["shapes"]=np.fromfile(f,"<f4").reshape(len(labels),2,count,3)-base
            buf=np.fromfile(data/meta["hash"][key+"_changes"],"<f4")
            table=buf.reshape(len(labels),2,-1,4)
            idx=np.fromfile(data/meta["hash"][key+"_remap"],"<f4")[:count].astype(int)
            assert idx.min()>=-1 and idx.max()<table.shape[2]
            obj["delta"]=table[:,:,idx,:3].copy()
            obj["delta"][:,:,idx<0]=0
            assert np.array_equal(obj["delta"],obj["shapes"])
            obj["factors"]=np.fromfile(data/meta["hash"][key+"_factors"],"<f4").reshape(-1,len(labels))
        return obj

def skin(mesh, matrices, points):
    m=np.einsum("nkij,nk->nij",matrices[mesh["ids"]],mesh["weights"])
    out=np.einsum("nij,knj->kni",m[:,:,:3],points)
    out[0]+=m[:,:,3]
    out[1]/=np.linalg.norm(out[1],axis=1)[:,None]
    assert np.isfinite(out).all()
    return out

def stats(arr):
    return [float(arr.mean()),float(np.percentile(arr,95)),float(arr.max())]

def sample(mesh):
    if "vat" in mesh:
        row=mesh["map"][slot]
        assert row==profile["models"][model]["samples"][key] and 0<=row<len(mesh["vat"])
        v=mesh["vat"][row,mesh["col"],:,:3].astype("f").transpose(1,0,2)
        assert np.isfinite(v).all()
        return [v]*3
    base=mesh["base"]
    ref=base
    gpu=base
    if mesh["labels"]:
        coeff=np.array([profile["channels"][key][label] for label in mesh["labels"]],"f")
        assert np.array_equal(coeff,mesh["factors"][slot])
        ref=base+np.einsum("i,ijkl->jkl",coeff,mesh["shapes"])
        gpu=base+np.einsum("i,ijkl->jkl",mesh["factors"][slot],mesh["delta"])
    plain=skin(mesh,bat[slot],base)
    return [skin(mesh,skeleton,ref),plain,skin(mesh,bat[slot],gpu) if mesh["labels"] else plain]

for model,parts in meta["groups"].items():
    print(model,flush=True)
    profile=json.loads((root.parent/(model[0]+".json")).read_text())
    meshes={n:load_mesh(model,n,spec) for n,spec in parts.items()}
    for key in meta["tests"]:
        slot=meta["keys"].index(key)
        skeleton=np.array(meta["poses"][model+key],"f").transpose(0,2,1)
        for name in sorted(meshes,key=lambda n:n!="Fixed"):
            mesh=meshes[name]
            variants=sample(mesh)
            item=dict(model=model,pose=key,part=name,errors=[],stretch=[],pairs=[0]*3,new_pairs=[0,0],new_edges=[0,0])
            for i,v in enumerate(variants):
                if i:
                    dist=np.linalg.norm(v[0]-variants[0][0],axis=1)*1000
                    angle=np.degrees(np.arctan2(np.linalg.norm(np.cross(v[1],variants[0][1]),axis=1),np.sum(v[1]*variants[0][1],axis=1)))
                    item["errors"].append([stats(dist),stats(angle)])
                    all_errors[(i-1)*2].append(dist)
                    all_errors[(i-1)*2+1].append(angle)
                edges=mesh["edges"]
                ratios=np.linalg.norm(v[0,edges[:,0]]-v[0,edges[:,1]],axis=1)/mesh["lengths"]
                stretched=set(np.flatnonzero(ratios>3))
                item["stretch"].append([float(ratios.max()),len(stretched)])
                if not i: original=stretched
                else:item["new_edges"][i-1]=len(stretched-original)
            if name in ["Fixed","Wrap","Cord","Vest","Hem","Cape","Leather"]:
                trees=[BVHTree.FromPolygons(v[0].tolist(),mesh["tris"],all_triangles=True) for v in variants]
                if name=="Fixed":body=trees
                else:
                    hits=[set(x.overlap(y)) for x,y in zip(body,trees)]
                    item["pairs"]=list(map(len,hits))
                    item["new_pairs"]=[len(h-hits[0]) for h in hits[1:]]
            rows.append(item)
    (root/"geometry_rows.json").write_text(json.dumps(rows))
summary=[stats(np.concatenate(v)) for v in all_errors]
print(summary)
(root/"error_summary.json").write_text(json.dumps(dict(metrics=summary,vertices=sum(map(len,all_errors[0])))))
