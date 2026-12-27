"""One merged diagnostic surface, full fitted B. Only the right hand moves."""
from anatomy_a2 import *
for key in ['old','A','B','C']:
 z=np.load(t/(key+'fist.npz'))
 base=get(a['attributes']['POSITION']).astype(float)*1000
 body=get(a['indices']).reshape(-1,3)
 parts=[(base[~keep],(~keep).cumsum()[body[(~keep)[body].all(1)]]-1)]
 for h in [0,1,2,4,5,6,7]:
  for part in g['meshes'][h]['primitives']:
   parts.append((get(part['attributes']['POSITION']).astype(float)*1000,get(part['indices']).reshape(-1,3)))
 points=[];faces=[];off=0
 for p,f in parts:
  points.append(p);faces.append(f+off);off+=len(p)
 remap=np.where(keep,off+keep.cumsum()-1,(~keep).cumsum()-1)
 cut=body[keep[body].any(1)&~keep[body].all(1)]
 if key=='B':
  strip=np.load(t/'strip.npz')
  points.append(V@M[:3,:3]-M[:3,3]@M[:3,:3]*1000)
  faces.append(remap[cut]);faces.append(off+strip['faces'])
  off+=len(V)
  faces.append(off+strip['kept'])
 else:
  faces.append(remap[cut]);faces.append(off+z['faces'])
 points.append((z['rest']-M[:3,3]*1000)@M[:3,:3])
 pts=np.vstack(points);tri=np.vstack(faces)
 # Normalize all variants to the same 235-unit camera cell.
 T=np.eye(4);T[:3,:3]=np.eye(3)*.116;T[:3,3]=[0,-107,0]
 m=M.copy();m[:3,3]*=1000
 back=T@np.linalg.inv(m)
 pts=pts*.116+T[:3,3]
 w=np.zeros((len(pts),16));w[:,0]=1;w[off:]=z['weights']
 ids=np.argsort(-w)[:,:4]
 seq=z['matrices'] if key!='old' else np.array([old(i/80) for i in range(81)])
 seq=back@seq@np.linalg.inv(back)
 raw=b''.join(x.astype(dtype).tobytes() for x,dtype in [(np.array([len(w),tri.size]),'<i4'),(pts,'<f4'),(tri,'<i4'),(ids,'<i4'),(np.take_along_axis(w,ids,axis=1),'<f4'),(seq[:,:,:3],'<f4')])
 path=t/('full'+key+'.bin')
 assert tri.max()<len(w)
 if sys.argv[3]=='repeat':assert raw==path.read_bytes()
 else:path.write_bytes(raw)
