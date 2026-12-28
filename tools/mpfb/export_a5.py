from transfer_a5 import *
from metrics_a2 import read
for key,tag,mode in [('C','C','fist'),('E','E3','fist'),('D','C','grip'),('G','E3','grip')]:
 z=np.load(t/(tag+mode+'.npz'))
 w=z['weights'];ids=np.argsort(-w)[:,:4]
 seq=z['matrices']
 if len(seq)==41:
  seq=np.array([seq[i//2] if i%2==0 else old(i/80) for i in range(81)])
 raw=b''.join(x.astype(dtype).tobytes() for x,dtype in [(np.array([len(w),z['faces'].size]),'<i4'),(z['rest'],'<f4'),(z['faces'],'<i4'),(ids,'<i4'),(np.take_along_axis(w,ids,axis=1),'<f4'),(seq[:,:,:3],'<f4')])
 if tag=='E3':
  raw+=np.pad(z['shapes'],((0,0),(0,0),(0,1))).astype('<f2').tobytes()+z['coeff'].astype('<f4').tobytes()
 path=t/(key+'.bin')
 if sys.argv[3]=='repeat':assert raw==path.read_bytes()
 else:path.write_bytes(raw)
for key in ['C','E3']:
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
 if key=='E3':
  raw+=np.pad(z['shapes']@back[:3,:3].T,((0,0),(0,0),(0,1))).astype('<f2').tobytes()+z['coeff'].astype('<f4').tobytes()
 path=t/('full'+key+'.bin')
 assert tri.max()<len(w)
 if sys.argv[3]=='repeat':assert raw==path.read_bytes()
 else:path.write_bytes(raw)
keys=['old','A','X','C','E2','E3']
def put(file,p,f):
 a,b,c=p[f].transpose(1,0,2)
 normal=np.zeros_like(p)
 np.add.at(normal,f.ravel(),np.repeat(np.cross(b-a,c-a),3,axis=0))
 for x in [np.array([len(p),f.size],'<i4'),p.astype('<f4'),safe(normal).astype('<f4'),f.astype('<i4')]:file.write(x.tobytes())
def full(key,data):
 # Rigid torso in the imported bind pose, replace only the tested region.
 base=get(a['attributes']['POSITION']).astype(float)*1000
 body=get(a['indices']).reshape(-1,3)
 x=data['positions'][-1]
 if key!='B':
  base[keep]=x[:len(V)]@M[:3,:3]-M[:3,3]@M[:3,:3]*1000
  body=body[~keep[body].all(1)]
  remap=np.r_[np.where(keep)[0],np.arange(len(base),len(base)+len(x)-len(V))]
  body=np.vstack([body,remap[data['faces']]])
  base=np.vstack([base,(x[len(V):]-M[:3,3]*1000)@M[:3,:3]])
 else:
  body=body[~keep[body].all(1)]
  from cuff_a2 import bridge
  kept,strip=bridge(V,I,data['rest'],data['faces'])
  remap=np.r_[np.where(keep)[0],np.arange(len(base),len(base)+len(x))]
  body=np.vstack([body,len(base)+kept,remap[strip]])
  np.savez(t/'strip.npz',faces=strip,kept=kept)
  base=np.vstack([base,(x-M[:3,3]*1000)@M[:3,:3]])
 yield base,body
 for h in [0,1,2,4,5,6,7]:
  for part in g['meshes'][h]['primitives']:
   yield get(part['attributes']['POSITION']).astype(float)*1000,get(part['indices']).reshape(-1,3)
if sys.argv[3]=='repeat':sys.exit()
with open(t/'scene.bin','wb') as file:
 put(file,rv,rf)
 for key in keys:
  z=dict(np.load(t/(key+'fist.npz')))
  parts=list(full(key,z));file.write(struct.pack('<I',len(parts)))
  for p,f in parts:put(file,p,f)
  put(file,z['opened'],z['faces'])
  for m in ['fist','grip','open','release']:
   if m in ("open","release") and not (t/(key+m+".npz")).exists():
    z0=np.load(t/(key+"fist.npz"));seq=np.linspace(0,1,41)
    if m=="open":
     for u in seq:put(file,z0["opened"]*(1-u)+u*z0["positions"][0],z0["faces"])
    else:
     for u in seq:put(file,z0["positions"][-1]*(1-u)+u*z0["opened"],z0["faces"])
    continue
   d=np.load(t/(key+m+'.npz'))
   for y in d['positions'][::(len(d['positions'])-1)//40]:put(file,y,d['faces'])
