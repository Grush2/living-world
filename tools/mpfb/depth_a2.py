"""Sampled depth inside capped finger sections. Uses the same weld as Stage A."""
from anatomy_a2 import *
import checks04611 as c
from trimesh.proximity import closest_point_naive
import trimesh
def measure(x,f,idx):
 b,c1,d=x[f].transpose(1,0,2)
 e=c1-b;g=d-b
 ray=unit(np.array([1.,.431,.157]))
 h=np.cross(ray,g);det=(e*h).sum(1)
 inv=np.where(abs(det)>1e-8,1/np.where(det==0,1,det),0)
 q=x[idx,None]-b
 u=(q*h).sum(-1)*inv
 v=(np.cross(q,e)*ray).sum(-1)*inv
 length=(np.cross(q,e)*g).sum(-1)*inv
 inside=((u>=0)&(v>=0)&(u+v<=1)&(length>1e-6)).sum(1)%2==1
 if not inside.any():return 0.
 return float(closest_point_naive(trimesh.Trimesh(x,f,process=False),x[idx[inside]])[1].max())
info=json.loads((dest/'checks.json').read_text())
for item in info['results']:
 tag=item['summary']['tag']
 d=np.load(t/(tag+'.npz'));p=c.V=d['rest'];f=d['faces'];l=d['labels'];x=d['positions'][-1]
 depths={}
 for h in order:
  face=f[((l[f]>=h)&(l[f]<=h+2)).all(1)]
  border=c.rim(face)
  # order boundary via original welded edges
  from cuff_a2 import ring
  try:loop=ring(p,face)
  except (StopIteration,IndexError):continue
  cap=np.array([[a,b,len(x)] for a,b in zip(loop,np.roll(loop,1))])
  q=np.vstack([x,x[border].mean(0)])
  ix=np.where((l>0)&((l<h)|(l>h+2)))[0]
  ix=ix[cKDTree(x[np.unique(face)]).query(x[ix])[0]<14]
  depths[str(h)]=measure(q,np.vstack([face,cap]),ix)
 item['end_interdigit_depth_proxy_mm']=depths
 if tag.endswith('grip'):
  mesh=trimesh.Trimesh(rv,rf,process=False)
  item['end_rod_nearest_vertex_mm']=[float(closest_point_naive(mesh,x[l==h+2])[1].min()) for h in order]
 print(tag,round(max(depths.values()),2),len(depths))
q=np.load(t/'strip.npz')
b=np.load(t/'Bfist.npz')
a,b1,c1=np.vstack([V,b['positions'][-1]])[q['faces']].transpose(1,0,2)
info['B_preview_only']=dict(added_triangles=len(a),minimum_area_mm2=float(norm(np.cross(b1-a,c1-a)).min()/2),uv_range=np.stack([np.load(t/'uvB.npy').min(0),np.load(t/'uvB.npy').max(0)]).tolist(),strip_uv=False)
(dest/'checks.json').write_text(json.dumps(info,ensure_ascii=False),encoding='utf8')
