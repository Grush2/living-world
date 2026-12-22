"""Re-use the 004.5.2 CPU reconstruction with 004.5.3's frozen neutral captures."""
import sys,json
from pathlib import Path
out=Path(sys.argv[-1])
sys.argv[-1]=str(out.parent/"individuality_review")
source=Path(__file__).with_name("audit0452.py").read_text(encoding="utf-8-sig")
exec(compile(source[:source.index("for model,parts in meta")],"audit0452.py","exec"))
assets=json.loads((root/"init453.json").read_text())["assets"]
def maps(model,name,m):
    faces=np.array(m["tris"])
    yield faces
    for level in [1,2]:
        buf=np.fromfile(out/(assets[model][name]+str(level)+".lod"),"<i4")
        yield buf[1:1+buf[0]][buf[1+buf[0]:]].reshape(-1,3)
def prepare(p,f):
    edges=np.vstack([f[:,[0,1]],f[:,[1,2]],f[:,[0,2]]])
    edges.sort(axis=1)
    a,b=divmod(np.unique(edges[:,0]*len(p)+edges[:,1]),len(p))
    lengths=np.linalg.norm(p[a]-p[b],axis=1)
    valid=lengths>.001
    return f.tolist(),a[valid],b[valid],lengths[valid]
for model,parts in meta["groups"].items():
    print(model,flush=True)
    profile=json.loads((root.parent/(model[0]+".json")).read_text())
    meshes={n:load_mesh(model,n,spec) for n,spec in parts.items()}
    layouts={n:[prepare(m["base"][0],f) for f in maps(model,n,m)] for n,m in meshes.items()}
    for key in meta["tests"]:
        slot=meta["keys"].index(key)
        skeleton=np.array(meta["poses"][model+key],"f").transpose(0,2,1)
        bodies=[]
        for name in sorted(meshes,key=lambda n:n!="Fixed"):
            p,norm=sample(meshes[name])[2]
            assert np.isfinite(p).all() and np.isfinite(norm).all()
            original=set()
            for level,(faces,a,b,length) in enumerate(layouts[name]):
                ratios=np.linalg.norm(p[a]-p[b],axis=1)/length
                hits=set(zip(a[ratios>3].tolist(),b[ratios>3].tolist()))
                if not level:original=hits
                pairs=0
                if name in ["Fixed","Wrap","Cord","Vest","Hem","Cape","Leather"]:
                    tree=BVHTree.FromPolygons(p.tolist(),faces,all_triangles=True)
                    if name=="Fixed":bodies.append(tree)
                    else:pairs=len(bodies[level].overlap(tree))
                rows.append([model,key,name,level,len(hits),len(hits-original),float(ratios.max()),pairs])
(out/"stress.json").write_text(json.dumps(rows))

baseline=json.loads((root/"geometry_rows.json").read_text())
expected={(r["model"],r["pose"],r["part"]):(r["stretch"][2][1],r["pairs"][2]) for r in baseline}
assert all(expected[tuple(r[:3])]==(r[4],r[7]) for r in rows[::3])
summary=[]
for level in range(3):
    subset=rows[level::3]
    extra=[(r[:3],r[7]-base[7]) for r,base in zip(subset,rows[::3]) if r[7]>base[7]]
    summary.append(dict(level=level,rows=len(subset),stretch=sum(r[4] for r in subset),
                        new_stretch=sum(r[5] for r in subset),pairs=sum(r[7] for r in subset),
                        increased_count=len(extra),increases=extra))
(out/"stress_summary.json").write_text(json.dumps(summary,indent=2))

