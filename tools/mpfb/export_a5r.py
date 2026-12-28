from hand_a5r import *
keys=['old','A','X','C','E3','R1','R2']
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
  z=data(key+'fist')
  parts=list(full(key,z));file.write(struct.pack('<I',len(parts)))
  for p,f in parts:put(file,p,f)
  put(file,z['opened'],z['faces'])
  for m in ['fist','grip','open','release']:
   if m in ("open","release") and key in keys[:3]:
    for _ in range(41):put(file,z['opened'],z['faces']) # Unused slots for absent clips
    continue
   d=data(key+m)
   for y in d['positions'][::(len(d['positions'])-1)//40]:put(file,y,d['faces'])
