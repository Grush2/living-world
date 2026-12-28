"""Snow Rig (CC) Blender Foundation | studio.blender.org — CC BY 4.0
Local direction transfer, limits and grip adaptation on a copy of the B hand.
"""
from anatomy_a2 import *
import checks04611 as ck
from metrics_a2 import serialize
from scipy.sparse import csr_matrix
import shutil
prev3=out.parent/'stage_a3'/'technical'
z=dict(np.load(prev3/'Xfist.npz'))
p,j,w,f,l=[z[k] for k in ('rest','centers','weights','faces','labels')]
def snow(name):
 v=np.array(json.loads((t/'snow.json').read_text())['poses'][name]['segments'])
 return v[:,3:]-v[:,:3]
y0=np.array(json.loads((t/'snow.json').read_text())['poses']['Flat']['segments'])
y=unit(y0[0,:3]-y0[6,:3]);ax=unit(snow('Flat')[:12].mean(0));az=unit(np.cross(ax,y));y=unit(np.cross(az,ax))
basis=np.array([ax,y,az]).T
if (snow('Fist')[:12]@basis)[:,2].mean()<0:basis[:,2]*=-1
def local(v):
 side=safe(np.array([0,1,0])-v*v[:,1,None])
 return np.stack([v,side,np.cross(v,side)],2)
def pal(q):
 b=dirs(j);thumb=safe(np.diff(j[13:],axis=0));thumb=np.vstack([thumb,thumb[-1]])
 a=q[12:]
 r=Rotation.from_quat(np.c_[np.cross(thumb,a),1+(thumb*a).sum(1)]).as_matrix()
 return chain(j,np.concatenate([local(q[:12])@local(b).transpose(0,2,1),r]))
def polar(k):
 v=safe(snow(k)@basis)
 theta=np.degrees(np.unwrap(np.arctan2(v[:12,2],v[:12,0]).reshape(4,3)))
 delta=np.diff(theta,prepend=0,axis=1)
 # Compress excessive curl for the shorter MPFB palm and enforce previous limits.
 delta=np.clip(delta,[-14,0,0],[84,95,68])
 return delta,v[:12,1].reshape(4,3),v[12:]
flat,rel,closed=map(polar,('Flat','Relaxed','Fist'))
def vec(a,b,c):
 phi=np.radians(a.cumsum(1));u=np.sqrt(1-b*b)
 return np.vstack([np.stack([u*np.cos(phi),b,u*np.sin(phi)],2).reshape(12,3),safe(c)])
# Constrain the transferred closure against the real distal and proximal vertex clouds.
def fit(grip):
 a,b,c=closed
 a=a.copy();b=b*.4
 if grip:a*=np.array([.50,.6,.54])
 b+=np.array([[-.07],[0],[.15],[.06]])
 base=np.c_[a,b].ravel()
 mask=[np.where((l>=h)&(l<h+3))[0] for h in order[:4]]
 pads=[np.where(l==h+2)[0] for h in order[:4]]
 palm=cKDTree(p[l==0])
 def res(u):
  d=u.reshape(4,6);q=vec(d[:,:3],d[:,3:],c);P=skin(pal(q),p,w)
  err=list((u-base)/np.tile([9,10,9,.085,.085,.085],4))
  for h,idx in enumerate(mask):
   y=P[idx]
   if grip:
    dist=norm((y-center)[:,[0,2]])-17.5
    err.extend([min(0,dist.min()-.35)*2,np.min(norm((P[pads[h]]-center)[:,[0,2]]))-18.3])
   else:
    err.extend([palm.query(P[pads[h]])[0].min()-2.5, min(0,P[pads[h],2].mean()-17)*.5])
   if h:
    err.extend([(cKDTree(y).query(P[mask[h-1]])[0].min()-1.6), (cKDTree(P[pads[h]]).query(P[pads[h-1]])[0].min()-2.2)*.7])
  return err
 d=least_squares(res,base,bounds=(np.tile([10,12,4,-.48,-.48,-.48],4),np.tile([87,100,74,.48,.48,.48],4)),max_nfev=18).x.reshape(4,6)
 return d[:,:3],d[:,3:],safe(.65*c+.35*safe(np.array([[.25,.48,.86],[.73,.27,.68],[.8,-.4,.4]])))
def make(a,b,u):
 return vec(*[(1-u)*x+u*y for x,y in zip(a,b)])
def save(tag,mode,vs,opened):
 seq=np.array([pal(q) for q in vs])
 np.savez(t/(tag+mode+'.npz'),rest=p,centers=j,weights=w,labels=l,faces=f,matrices=seq,positions=[skin(b,p,w) for b in seq],opened=opened,directions=vs)
def control():
 opened=skin(pal(vec(*flat)),p,w)
 for mode in ('open','fist','grip','release'):
  start,end=(flat,rel) if mode=='open' else (closedfit,flat) if mode=='release' else (rel,gripfit if mode=='grip' else closedfit)
  save('C',mode,[make(start,end,smooth(np.clip((u-.24)/.64,0,1) if mode=='grip' else u)) for u in np.linspace(0,1,81)],opened)
 np.savez(t/'rod.npz',v=rv,f=rf,offset=[[0,0,60*(1-smooth(min(1,u/.44)))] for u in np.linspace(0,1,81)])
 for tag in ['old','A','X']:
  for mode in ['fist','grip']:
   shutil.copyfile(prev3/(tag+mode+'.npz'),t/(tag+mode+'.npz'))
def blend(mats):
 return np.einsum('ij,jkl->ikl',w,mats[:,:3,:3])
def rotate(mats):
 a=blend(mats);u,_,v=np.linalg.svd(a)
 return u@v
def bulge(mats):
 a=blend(mats);rot=rotate(mats)
 centers=(mats[:,:3,:3]@j[:,:,None])[:,:,0]+mats[:,:3,3]
 # Pivot at shared articulation of the two strongest influences.
 ids=np.argsort(-w)[:,:2];h=ids.max(1);v=p-j[h]
 d=np.einsum('ijk,ik->ij',rot-a,v)
 return safe(d)*np.minimum(norm(d)[:,None],3.5)*np.clip((p[:,0,None]+86)/15,0,1)
def inv(mats,d):
 return np.einsum('ijk,ik->ij',np.linalg.pinv(blend(mats),rcond=.12),d)
def generate(tag):
 shapes=[]
 for mode in ['fist','grip']:
  q=np.load(t/('C'+mode+'.npz'));m=q['matrices'][-1]
  shapes.append(inv(m,bulge(m)*.82))
 return np.array(shapes)
def driver(v):
 # Joint-space RBF, two reusable shared bases, without per-frame surface caches.
 a,b,c=anchors
 length=lambda q:norm((v-q).reshape(-1))
 d,e=length(b),length(c)
 u=min(length(a),length(vec(*flat)))
 return np.array([e**2,d**2])/max(e*e+d*d,1e-8)*smooth(min(1,u/(u+min(d,e)+1e-10)))
def apply(tag,shapes):
 for mode in ['open','fist','grip','release']:
  q=dict(np.load(t/('C'+mode+'.npz')))
  coeff=np.array([driver(v) for v in q['directions']])
  q['positions']=np.array([skin(m,p+np.einsum('s,sij->ij',u,shapes),w) for m,u in zip(q['matrices'],coeff)])
  q.update(coeff=coeff,shapes=shapes)
  np.savez(t/(tag+mode+'.npz'),**q)
def corrective(v,m,grip):
 # Learn rest-space offsets from a safer local bend envelope on the target.
 # Bone palette and all weights stay identical to C.
 q=v.copy();phi=np.unwrap(np.arctan2(v[:12,2],v[:12,0]).reshape(4,3))
 ang=np.degrees(np.diff(phi,prepend=0,axis=1))
 alpha=smooth(np.clip((ang.mean()-10)/58,0,1))
 if not grip:ang-=alpha*np.maximum(ang-[74,82,52],0)
 q[:12]=vec(ang,v[:12,1].reshape(4,3),v[12:])[:12]
 # Thumb saddle counter-rotation relative to the rest web.
 frac=smooth(np.clip((v[12,2]+.16)/.72,0,1))
 end=np.array([[.26,.46,.85],[.74,.27,.62],[.81,.06,.59]]) if grip else np.array([[.18,.39,.91],[.67,.17,.74],[.82,-.5,.32]])
 start=safe(.65*safe(np.diff(j[13:],axis=0))+.35*np.array([[.6,.75,.3],[.85,.49,.25]]))
 q[12:]=safe((1-frac)*np.vstack([start,start[-1]])+frac*end)
 h=pal(q);y=skin(h,p,w)+bulge(h)
 # Cross-section restoration in the bent phalanx frame.
 for i in range(1,16):
  a=h[i,:3,:3];axis=q[i-1]
  off=(p-j[i])@a.T
  y+=w[:,i,None]*(off-(off@axis)[:,None]*axis)*(.065*alpha if i<=12 else .03*frac)
 return inv(m,y-skin(m,p,w))
def basis2():
 samples=[]
 for mode,k in [('open',0),('open',80),('fist',40),('fist',80),('grip',80)]:
  q=np.load(t/('C'+mode+'.npz'))
  v=q['directions'][k]
  samples.append((v,corrective(v,q['matrices'][k],mode=='grip')))
 return np.array([a for a,b in samples]),np.array([b for a,b in samples])
def kernel(v,refs):
 d=norm((refs-v).reshape(len(refs),-1))
 return np.exp(-.32*d*d)
def compact():
 # Pairwise joint-direction coordinates, smooth partition of unity. Additional
 # nodes at web fold and object approach, common to all clips.
 samples=[]
 for mode,k in [('open',0),('open',80),('fist',24),('fist',50),('fist',80),('grip',40),('grip',80),('release',40)]:
  z=np.load(t/('C'+mode+'.npz'))
  v=z['directions'][k];m=z['matrices'][k]
  grip=mode=='grip'
  q=v.copy()
  phi=np.unwrap(np.arctan2(v[:12,2],v[:12,0]).reshape(4,3))
  ang=np.degrees(np.diff(phi,prepend=0,axis=1))
  alpha=smooth(np.clip((ang.mean()-10)/58,0,1))
  if not grip:
   ang-=alpha*np.maximum(ang-[70,81,48],0)
  q[:12]=vec(ang,v[:12,1].reshape(4,3),v[12:])[:12]
  start=np.array([[.09,.77,.62],[.49,.73,.49],[.68,.64,.34]])
  finish=np.array([[.14,.42,.90],[.60,.19,.78],[.83,-.5,.32]])
  if grip:finish=np.array([[.26,.46,.85],[.71,.29,.64],[.79,.05,.61]])
  frac=smooth(np.clip((v[12,2]-.16)/.43,0,1))
  q[12:]=safe((1-frac)*start+frac*finish+np.sin(np.pi*frac)*np.array([-.18,.06,.12]))
  h=pal(q);y=skin(h,p,w)+bulge(h)
  for i in range(1,16):
   axis=q[i-1];off=(p-j[i])@h[i,:3,:3].T
   y+=w[:,i,None]*(off-(off@axis)[:,None]*axis)*(.067*alpha if i<=12 else .026*frac)
  if grip:
   r=(y-center)*[1,0,1]
   y+=safe(r)*np.maximum(0,18.1-norm(r))[:,None]
  samples.append((v,inv(m,y-skin(m,p,w))))
 return np.array([a for a,b in samples]),np.array([b for a,b in samples]).astype(np.float16).astype(float)
def adapt(tag):
 refs,shapes=compact() if tag=='E3' else basis2()
 def basis(v):
  if tag=='E2':return kernel(v,refs)
  d=norm((refs-v).reshape(len(refs),-1))
  return 1/(1+.24*d*d)
 H=np.linalg.inv(np.array([basis(x) for x in refs]))
 for mode in ['open','fist','grip','release']:
  q=dict(np.load(t/('C'+mode+'.npz')))
  coeff=np.array([(basis(v)@H)/(basis(v)@H).sum() if tag=="E3" else basis(v)@H for v in q['directions']])
  q['positions']=np.array([skin(m,p+np.einsum('s,sij->ij',u,shapes),w) for m,u in zip(q['matrices'],coeff)])
  q.update(coeff=coeff,shapes=shapes)
  np.savez(t/(tag+mode+'.npz'),**q)

if __name__=='__main__':
 tag=sys.argv[3]
 if tag=='E1':
  closedfit=fit(False);gripfit=fit(True);control()
 anchors=[np.load(t/('C'+m+'.npz'))['directions'][i] for m,i in [('open',-1),('fist',-1),('grip',-1)]]
 if tag=='E1':apply(tag,generate(tag))
 else:adapt(tag)
