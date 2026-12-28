"""Right B, canonical millimetres. Snow Rig (CC) Blender Foundation | studio.blender.org
CC BY 4.0, adapted joint directions only. See references.json."""
from anatomy_a2 import *
import transfer_a5 as ta
from metrics_a2 import serialize,read,metrics,controls
import shutil
prior=out.parent/'stage_a5'/'technical'
modes=['fist','grip','open','release','index','middle','ring','little','thumb','oppose']
def save(path,data):
 path.write_text(json.dumps(data,default=serialize,ensure_ascii=False,allow_nan=False,indent=1),encoding='utf8')
def inputs():
 return {str(p):sha(p.read_bytes()) for p in [r/'godot/Bfitted.glb',prior/'snow.json',ta.prev3/'Xfist.npz',*sorted(prior.glob('*.npz'))]}
def data(key):
 return dict(np.load((t if key.startswith('R') else prior)/(key+'.npz')))
axis=safe((M[:3,:3]@R[1:,:3,1,None])[:,:,0])
edges=np.unique(np.sort(I[:,[[0,1],[1,2],[2,0]]].reshape(-1,2),1),axis=0)
def survey(i):
 v=axis[i-1];d=V-J[i]; along=d@v
 ids=np.where((abs(along)<5)&(norm(d)<(22 if i%3==1 else 15)))[0]
 e=edges[np.isin(edges,ids).all(1)]
 u=V[e[:,1]]-V[e[:,0]]
 offset=d[ids].mean(0);offset-=v*(offset@v)
 x=unit(np.cross(v,[0,0,1]));z=np.cross(v,x)
 a=M[:3,:3]@R[i,:3,0]
 return dict(bone=N[i],section_vertices=len(ids),offset_mm=offset,span_mm=np.percentile(d[ids]@np.array([x,z]).T,[0,100],axis=0),
             segment_mm=norm(J[i+1]-J[i]) if i%3 else None,distal_extent_mm=along[L==i].max(),
             roll_relative_deg=np.rad2deg(np.arctan2(a@z,a@x)),edges=len(e),edge_mm=np.percentile(norm(u),[0,50,100]),
             axial_fraction=(abs(safe(u)@v)>.75).mean(),mean_weights=W[ids].mean(0))
def diagnosis():
 c=data('Copen');e=data('E3open')
 v=c['directions'][0].copy();m=c['matrices'][0];p=ta.p;w=ta.w
 a=c['positions'][0];b=e['positions'][0];k=norm(b-a).argmax()
 v[12:]=safe(np.array([[.09,.77,.62],[.49,.73,.49],[.68,.64,.34]]))
 h=m.copy();h[13:]=ta.pal(v)[13:]
 y=skin(h,p,w)
 result=dict(vertex=k,weights=w[k],observed_mm=norm(b[k]-a[k]),disabled_mm=norm(skin(m,p,w)-a).max(),
             thumb_only_mm=norm(y[k]-a[k]),residual_mm=norm(y[k]-b[k]),rigid_mm=norm(((h[15]-m[15])@np.r_[p[k],1])[:3]),
             world_mm=norm((y[k]-a[k])@np.linalg.inv(M[:3,:3]).T),
             source=c['directions'][0,12:],target=v[12:],bind=axis[12:])
 print(result)
 return result
if __name__=='__main__' and sys.argv[3]=='measure':
 save(t/'sources.json',inputs())
 save(dest/'anatomy_checks.json',dict(rest=R,canonical=M,axes=axis,centers=J,sections=[survey(i) for i in range(1,16)],ablation=diagnosis(),
  web_vertices=np.where((W[:,13:].sum(1)>.01)&(W[:,:4].sum(1)>.01))[0]))
 shutil.copyfile(prior/'Afist.npz',t/'Afist.npz')
 shutil.copyfile(prior/'rod.npz',t/'rod.npz')



def unpack(v):
 ang=np.rad2deg(np.unwrap(np.arctan2(v[:12,2],v[:12,0]).reshape(4,3)))
 return np.diff(ang,prepend=0,axis=1),v[:12,1].reshape(4,3),v[12:]
def mix(a,b,u):
 return tuple((1-u)*x+u*y for x,y in zip(a,b))
def config(tag):
 j=J.copy()
 for i in range(1,16):
  off=survey(i)['offset_mm']
  j[i]+=off*min(.42,2/norm(off))
 w=np.maximum(0,W)**1.17
 if tag=='R2':
  # Rebuild transverse pivots with the flexion axis towards the volar side.
  for i in range(1,13):
   v=axis[i-1]
   j[i]+=unit(np.cross(v,[0,1,0]))*(1.4 if i%3==1 else 2.4)
  j[13:]+=np.array([[-3,2,0],[-2,1,1],[0,0,1]])
  w=np.maximum(0,W)**.91
  w[rim(I)]=np.eye(16)[0]
 return j,w/w.sum(1,keepdims=True)
def pose(j,q):
 # Roll defined by projected palm transverse axis. Thumb swing around CMC.
 b=np.vstack([dirs(j),safe(np.diff(j[13:],axis=0)),axis[-1]])
 b[2::3]=axis[2::3]
 u=b[12:];v=q[12:]
 thumb=Rotation.from_quat(np.c_[np.cross(u,v),1+(u*v).sum(1)]).as_matrix()
 return chain(j,np.concatenate([ta.local(q[:12])@ta.local(b[:12]).transpose(0,2,1),thumb]))
def target(mode):
 x=unpack(data('X'+mode)['directions'][-1])
 c=unpack(data('C'+mode)['directions'][-1])
 ang,side,_=mix(x,c,.38)
 return ang,side,x[2]
def cup(j,q,k):
 # Virtual metacarpals and saddle swivel composed into existing skin slots.
 f=pose(j,q)
 for h,angle in [(7,-7),(10,-3),(13,9)]:
  pivot=j[13] if h==13 else np.array([-68,-13,1])
  rot=Rotation.from_rotvec(k*np.deg2rad(angle)*np.array([1.,0,0])).as_matrix()
  f[h:h+3,:3,:3]=rot@f[h:h+3,:3,:3]
  f[h:h+3,:3,3]=(f[h:h+3,:3,3]-pivot)@rot.T+pivot
 return f
def contact_fit(j,w,mode):
 ang,side,thumb=target(mode)
 base=np.c_[ang,side].ravel()
 grip=mode=='grip'
 limits=np.tile([8,10,8,.07,.07,.07],4)
 palm=cKDTree(V[L==0])
 def res(z):
  a=z.reshape(4,6)
  x=skin(cup(j,ta.vec(a[:,:3],a[:,3:],thumb),1),V,w)
  err=list((z-base)/limits)
  for n,h in enumerate(order[:4]):
   y=x[L==h+2]
   if grip:
    rad=norm((x-center)[:,[0,2]])-17.5
    err.extend([min(0,rad[(L>=h)&(L<=h+2)].min()-.55)*4,rad[L==h+2].min()-.85])
   else:
    # Prefer the outside of the palm even if a point is near its back.
    d,i=palm.query(y)
    err.extend([(d.min()-2)*.9,min(0,(y-V[L==0][i])[:,2].min()+1)])
   if n:
    prev=x[L==order[n-1]+2]
    err.extend([cKDTree(prev).query(y)[0].min()-1.7,(prev[:,1].mean()-y[:,1].mean()-19)*.45])
  return err
 a=least_squares(res,base,bounds=(np.tile([10,12,4,-.46,-.46,-.46],4),np.tile([89,102,77,.46,.46,.46],4)),max_nfev=18).x.reshape(4,6)
 return a[:,:3],a[:,3:],thumb
def simulate(tag):
 j,w=config(tag)
 flat=(ta.flat[0]*.35,axis[:12,1].reshape(4,3)*.65,axis[12:])
 relaxed=mix(flat,ta.rel,.47)
 relaxed=(np.maximum(relaxed[0],[7,10,5]),relaxed[1],safe(.75*axis[12:]+.25*ta.rel[2]))
 fist=target('fist');grip=target('grip')
 forward=lambda v,k:pose(j,v)
 if tag=='R2':
  forward=lambda v,k:cup(j,v,k)
  fist=contact_fit(j,w,'fist');grip=contact_fit(j,w,'grip')
  # Keep the approach lane clear before closure.
  relaxed=(*relaxed[:2],safe(axis[12:]+[[-.15,0,0],[-.2,0,0],[-.1,0,0]]))
 opened=skin(forward(ta.vec(*flat),0),V,w)
 for mode in modes:
  seq=[];vectors=[]
  for u in np.linspace(0,1,81):
   k=smooth(u);bend=0
   if mode=='open':v=ta.make(flat,relaxed,k)
   elif mode in ('release','fist','grip'):
    start=flat if mode=='release' else relaxed
    end=grip if mode=='grip' else fist
    bend=smooth(np.clip((u-.24)/.64,0,1)) if mode=='grip' else 1-k if mode=='release' else k
    v=ta.make(start,end,bend)
    v[12:]=ta.make(start,end,bend*bend)[12:]
   else:
    v=ta.vec(*flat)
    h=order[min(4,modes.index(mode)-4)]-1
    v[h:h+3]=ta.make(flat,fist,k)[h:h+3]
    if mode=='thumb':
     v[12:]=safe(axis[12:]+k*np.array([[0,0,0],[.12,-.16,.13],[.16,-.6,.18]]))
    if mode=='oppose':bend=k
   seq.append(forward(v,bend));vectors.append(v)
  yield mode,dict(rest=V,centers=j,weights=w,labels=w.argmax(1),faces=I,matrices=np.array(seq),positions=np.array([skin(b,V,w) for b in seq]),opened=opened,directions=np.array(vectors))
if __name__=='__main__' and sys.argv[3] in ('R1','R2'):
 tag=sys.argv[3]
 for mode,dct in simulate(tag):np.savez(t/(tag+mode+'.npz'),**dct)
if __name__=='__main__' and sys.argv[3].startswith('score'):
 tag=sys.argv[3][-2:]
 for mode in modes:save(t/(tag+mode+'.json'),metrics(tag+mode))



def ablate():
 # Subtract factors from R2 using stored phases. No fitting or selection here.
 for name in ['noCup','priorWeights','priorCenters','priorPath']:
  dct=data('R2fist');base=data('R1fist')
  key=dict(priorWeights='weights',priorCenters='centers',priorPath='directions').get(name)
  if key:dct[key]=base[key]
  j=dct['centers']
  seq=np.array([pose(j,q) if name=='noCup' else cup(j,q,smooth(i/80)) for i,q in enumerate(dct['directions'])])
  dct.update(matrices=seq,positions=np.array([skin(b,V,dct['weights']) for b in seq]))
  np.savez(t/(name+'fist.npz'),**dct)
if __name__=='__main__' and sys.argv[3]=='subtract':ablate()

def report():
 geo=read(prior.parent/'manual_review/geometry_checks.json')
 geo={k:v for k,v in geo.items() if not k.startswith(('E1','E2'))}
 motions={};tests={};diag=read(dest/'anatomy_checks.json')
 neg=controls()
 assert all(neg.values())
 for tag in ['R1','R2']:
  for mode,built in simulate(tag):
   key=tag+mode
   original=data(key);stats=read(t/(key+'.json'))
   frames=stats.pop('frames');acc=stats.pop('acceleration')
   geo[key]=stats;f=original['matrices'];a=f[:,:,:3,:3]
   dirs_actual=np.einsum('nkij,kj->nki',a[:,1:],axis)
   motion=dict(frames=frames,second_difference_mm=acc,
    lateral_deg=np.rad2deg(np.arcsin(np.clip(dirs_actual[:,:,1],-1,1))),
    rotation_from_bind_deg=np.rad2deg(Rotation.from_matrix(a.reshape(-1,3,3)).magnitude().reshape(-1,16)))
   motions[key]=motion
   tests[key]=dict(repeat=all(np.array_equal(original[k],v) for k,v in built.items()),
    rigid=np.max(abs(a.transpose(0,1,3,2)@a-np.eye(3)))<1e-8 and np.min(np.linalg.det(a))>.999999 and stats['summary']['bone_error']<1e-7,
    finite=all(np.isfinite(v).all() for v in built.values()),weights=stats['weight_error']<1e-7 and built['weights'].min()>=0 and stats['influences']<=4,
    topology=np.array_equal(original['faces'],I) and np.array_equal(original['rest'],V),
    volume=all(abs(x['volume_delta_pct'][0])<=5 and max(abs(y) for y in x['volume_delta_pct'][1:])<=10 for x in frames),
    stretch=all(x['stretch']<=3 for x in frames),angle=all(x['angles_ok'] for x in frames),
    no_cross=all(x['intersection_pairs']==0 for x in frames),smooth=max(acc)<=1.5)
   if mode=='fist':
    diag[tag]=dict(centers=built['centers'],weights_changed=(abs(built['weights']-W).max(1)>1e-5).sum(),
      joint_positions=f[:,:,:3,3]+(a@built['centers'][None,:,:,None])[:,:,:,0])
    tests[key].update(gaps=stats['summary']['gap_max_mm']<=3,opposition=stats['summary']['thumb_end'])
   if mode=='grip':
    tests[key].update(rod=all(x['rod_pairs_depth_mm']==[0,0] for x in frames),hold=np.array_equal(f[-1],f[-8]))
    motion['release_indices']=list(range(80,-1,-1))
    motion['rod_offsets_mm']=np.load(t/'rod.npz')['offset']
 for key in ['noCup','priorWeights','priorCenters','priorPath']:
  diag[key]=metrics(key+'fist')['summary']
 paths=read(t/'sources.json')
 assert paths==inputs()
 save(dest/'references.json',dict(inputs_sha256=paths,snow='Snow Rig (CC) Blender Foundation | studio.blender.org https://studio.blender.org/characters/snow/v5/ CC BY 4.0 https://creativecommons.org/licenses/by/4.0/',changes='Flat and Relaxed adapted in palm coordinates, A5 fitted closure mixed with A3. No Snow mesh or rig.',body='Local MPFB B, right only',historical='A5 geometry_checks.json. old, A and X have different approach paths.'))
 save(dest/'geometry_checks.json',geo);save(dest/'motion_checks.json',motions);save(dest/'anatomy_checks.json',diag)
 flat=[v for case in tests.values() for v in case.values()]
 save(dest/'checks.json',dict(tests=tests,passed=sum(flat),failed=len(flat)-sum(flat),negative=neg,source_unchanged=True,game=(t/'game.log').read_text(encoding='utf8',errors='replace').splitlines()[-9:]))
 save(dest/'decision.json',dict(scope='B right only',R1='reject: self contact, cylinder, volume, gaps',R2='diagnostic lead only, reject: self contact, cylinder, volume',R3='insufficient evidence for mesh replacement',blocked=['transfer','GPU','performance','A6','B'],art='pending',correction_bytes=0))
 print(len(flat),sum(flat),[k for k,v in tests.items() if not v['repeat']])
if __name__=='__main__' and sys.argv[3]=='report':report()
