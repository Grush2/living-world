"""Isolated A2. Arguments: BAT root, 0461 root, mode, stage_a2."""
from checks04611 import *
from scipy.spatial.transform import Slerp
from trimesh.creation import cylinder
import time
prev=out.parent/'stage_a'/'technical'
dest=out/'manual_review'
center=np.array(bank['35']['center'])
rod=cylinder(radius=17.5,height=150,sections=64)
rv=rod.vertices[:,[0,2,1]]+center
rf=rod.faces[:,::-1]
def safe(v):return v/np.maximum(norm(v)[...,None],1e-10)
def foreign():
 raw=(out/'archive/right.glb').read_bytes()
 size=struct.unpack_from('<I',raw,12)[0]
 doc=json.loads(raw[20:20+size])
 def data(i,n):
  acc=doc['accessors'][i]
  return np.frombuffer(raw,{5126:'<f4',5123:'<u2',5121:'u1'}[acc['componentType']],acc['count']*n,28+size+doc['bufferViews'][acc['bufferView']].get('byteOffset',0)).reshape(-1,n).astype(float)
 ids=[0,6,7,8,11,12,13,21,22,23,16,17,18,1,2,3]
 q=np.linalg.inv(data(6,16).reshape(-1,4,4).transpose(0,2,1))[:,:3,3]*1000
 y=unit(q[6]-q[21]);z=unit(np.cross(q[11]-q[0],y))
 if z@(q[2]-q[11])<0:z=-z
 T=np.array([unit(np.cross(z,y)),y,z]).T*[.94,1.08,1.06]
 p=(1000*data(0,3)-q[11])@T
 j=(q[ids]-q[11])@T
 w=np.zeros((len(p),16))
 remap=np.array([ids.index(i) if i in ids else 0 for i in range(25)])
 np.add.at(w,(np.arange(len(p))[:,None],remap[data(3,4).astype(int)]),data(4,4))
 f=data(5,1).reshape(-1,3).astype(int)
 if np.linalg.det(T)>0:f=f[:,::-1]
 uv=data(2,2)
 # Fit the cuff to the B wrist cross section, preserve original UV islands.
 border=V[rim(I)]
 k=np.clip((-p[:,0]-62)/33,0,1)
 p[:,1:]+=k[:,None]*(border.mean(0)[1:]-p[k>.9].mean(0)[1:])
 p[:,0]+=k*(border[:,0].mean()-p[:,0].min())
 if __name__=='__main__' and sys.argv[3]=='build':np.save(t/'uvB.npy',uv)
 return p,j,w,f
def refine(p,w,f,j):
 # Conforming bisection only across the direction of flexion.
 mids={};verts=list(p);weights=list(w);faces=[]
 for tri in f:
  stack=[list(tri)]
  while stack:
   a,b,c=stack.pop()
   for _ in range(3):
    key=tuple(sorted((a,b)))
    if max(key)<len(p):
     mid=(p[a]+p[b])/2
     h=int(norm(j[1:]-mid).argmin())+1
     axis=axes[h-1] if h<13 else unit(j[h]-j[h-1])
     if norm(mid-j[h])<14 and abs((p[a]-p[b])@axis)>5:
      if key not in mids:
       mids[key]=len(verts)
       verts.append(mid);weights.append((w[a]+w[b])/2)
      m=mids[key];stack.extend([[a,m,c],[m,b,c]])
      break
    a,b,c=b,c,a
   else:faces.append([a,b,c])
 return np.array(verts),np.array(weights),np.array(faces)
def setup(key):
 p,j,w,f=foreign() if key=='B' else (V.copy(),J.copy(),W.copy(),I.copy())
 if key in ['A','C']:
  for b in range(1,16):
   axis=M[:3,:3]@R[b,:3,1]
   q=p-j[b];sl=q[(abs(q@axis)<3)&(norm(q)<(13 if b%3!=1 else 16))]
   if len(sl)>=5:
    off=(sl.min(0)+sl.max(0))/2
    j[b]+=.65*(off-axis*(axis@off))
  if key=='C':p,w,f=refine(p,w,f,j)
  for b in range(1,16):
   parent=0 if b%3==1 else b-1
   axis=unit(j[b]-j[parent]) if parent else M[:3,:3]@R[b,:3,1]
   total=w[:,b]+w[:,parent]
   region=(total>.78)&(norm(p-j[b])<15)&(w[:,b]>.001)&(w[:,parent]>.001)
   k=smooth(np.clip(.5+(p[region]-j[b])@axis/(14 if key=='A' else 24),0,1))
   w[region,b]=.35*w[region,b]+.65*total[region]*k
   w[region,parent]=total[region]-w[region,b]
 for row in w:row[np.argsort(row)[:-4]]=0
 w=np.maximum(w,0);w/=w.sum(1,keepdims=True)
 return p,j,w,f
def dirs(j):
 a=j[1:13].reshape(4,3,3)
 v=safe(np.diff(a,axis=1))
 return np.concatenate([v,v[:,1:]],1).reshape(12,3)
def chain(j,rotations):
 F=np.tile(np.eye(4),(16,1,1))
 for i,A in enumerate(rotations,1):
  H=F[0 if i%3==1 else i-1]
  F[i,:3,:3]=A;F[i,:3,3]=(H[:3,:3]-A)@j[i]+H[:3,3]
 return F
def fit(key,p,j,w,grip):
 # Joint-space calibration at the endpoint only, constant weights for all frames.
 l=w.argmax(1);pads=[np.where(l==h+2)[0] for h in order]
 palm=np.where(l==0)[0];tree=cKDTree(p[palm])
 base=framebasis(dirs(j))
 def compose(u,z):
  a=advanced(u,3)[1:,:3,:3].copy()
  a[:12]=a[:12]@anatomical@base.transpose(0,2,1)
  if key=='B':
   for i in range(13,16):
    x=unit(j[i]-j[i-1]);y=unit(J[i]-J[i-1])
    a[i-1]=a[i-1]@Rotation.from_rotvec(unit(np.cross(x,y))*np.arccos(x@y)).as_matrix()
  if grip:
   target=np.array(bank['35']['matrix'])[1:,:3,:3]
   if key=='B':target[:12]=target[:12]@anatomical@base.transpose(0,2,1)
   if key=='B':target[12:]=a[12:]
   a=Rotation.from_rotvec((Rotation.from_matrix(target@a.transpose(0,2,1)).as_rotvec()*smooth(u))).as_matrix()@a
  h=smooth(u)
  a[:12]=rot(np.stack([np.zeros(12),-z[:12].reshape(4,3).cumsum(1).ravel(),np.repeat(z[12:16],3)],1)*h)@a[:12]
  a[12:]=rot(np.tile(z[16:],(3,1))*h)@a[12:]
  return chain(j,a)
 def residual(z):
  x=skin(compose(1,z),p,w)
  gap=[cKDTree(x[b]).query(x[a])[0].min() for a,b in zip(pads,pads[1:4])]
  if grip:
   ds=norm((x-center)[:,[0,2]])-17.5
   touch=[ds[idx].min()-.6 for idx in pads]
   penalty=np.minimum(ds,0)
  else:
   ds=[tree.query(x[idx])[0] for idx in pads[:4]]
   touch=[d.min()-1.6 for d in ds]+[cKDTree(x[pads[0]]).query(x[pads[4]])[0].min()-2]
   penalty=np.minimum(np.concatenate(ds)-1,0)
  return np.r_[np.array(gap)-2.4,touch,penalty,z/13]
 z=least_squares(residual,np.zeros(19),bounds=(-12,12),max_nfev=18).x
 return np.array([compose(u,z) for u in np.linspace(0,1,81)]),z
def build(key):
 p,j,w,f=setup(key)
 for motion in ['fist','grip']:
  tag=key+motion
  if key in ['old','v3']:
   data=np.load(prev/('v0.npz' if key=='old' else 'v3.npz'))
   if motion=='fist':
    seq=data['matrices'];x=data['positions']
   else:
    origin=data['matrices'][0]
    target=np.array(bank['35']['matrix'])
    seq=np.array([chain(j,Rotation.from_rotvec(Rotation.from_matrix(target[1:,:3,:3]@origin[1:,:3,:3].transpose(0,2,1)).as_rotvec()*smooth(u)).as_matrix()@origin[1:,:3,:3]) for u in np.linspace(0,1,41)])
    x=np.array([skin(b,p,w) for b in seq])
   z=[]
  else:
   seq,z=fit(key,p,j,w,motion=='grip')
   x=np.array([skin(b,p,w) for b in seq])
  op=np.array(bank['open']['matrix'])
  if key not in ['old','v3']:op=chain(j,np.concatenate([framebasis(dirs(j)).transpose(0,2,1),np.tile(np.eye(3),(3,1,1))]))
  arrays=dict(rest=p,faces=f,labels=w.argmax(1),weights=w,centers=j,positions=x,matrices=seq,opened=skin(op,p,w),adjust=z)
  if sys.argv[3]=='repeat':
   with np.load(t/(tag+'.npz')) as file:assert all(np.array_equal(file[k],v) for k,v in arrays.items())
  else:np.savez(t/(tag+'.npz'),**arrays)
  print(tag,len(p),len(f),x[-1].min(0).round(),x[-1].max(0).round(),flush=True)
if __name__=='__main__':
 for key in ['old','v3','A','B','C']:build(key)
