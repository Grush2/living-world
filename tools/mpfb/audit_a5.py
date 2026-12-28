from transfer_a5 import *
from metrics_a2 import metrics,controls,read,serialize
import trimesh
from trimesh.proximity import closest_point_naive
def save(n,d):
 (dest/(n+'.json')).write_text(json.dumps(d,default=serialize,ensure_ascii=False,allow_nan=False),encoding='utf8')
geo={};motion={}
for tag in ['old','A','X','C','E1','E2','E3']:
 for mode in ['fist','grip','open','release']:
  k=tag+mode
  if not (t/(k+'.npz')).exists():continue
  q=dict(np.load(t/(k+'.npz')))
  result=metrics(k)
  frames=result.pop('frames');acc=result.pop('acceleration')
  x=q['positions'];b=q['matrices']
  speed=np.degrees(Rotation.from_matrix((b[1:,:,:3,:3]@b[:-1,:,:3,:3].transpose(0,1,3,2)).reshape(-1,3,3)).magnitude())
  result['topology_original']=np.array_equal(q['faces'],I)
  result['weights_nonnegative']=bool((q['weights']>=0).all())
  result['pose_sha256']=sha(x.tobytes())
  result['cross_regions']={n:sum(any((a!=b if n=='digit_digit' else True) and (('palm' not in key) if n=='digit_digit' else ('palm' in key and a!=b)) for key in y['regions'] for a,b in [key.split('/')]) for y in frames) for n in ['digit_digit','digit_palm']}
  result['peak_step_deg']=speed.max()
  result['angular_step_change_deg']=abs(np.diff(speed.reshape(-1,16),axis=0)).max()
  if tag in ('C','E1','E2','E3'):
   assert np.array_equal(q['weights'],w) and np.array_equal(q['matrices'],np.load(t/('C'+mode+'.npz'))['matrices'])
   result['same_palette_and_weights_as_C']=True
  result['summary']['volume_fail_all']=sum(abs(y['volume_delta_pct'][0])>5 or max(abs(y['volume_delta_pct'][1:]))>10 for y in frames)
  if 'coeff' in q:
   result['coeff_step_max']=abs(np.diff(q['coeff'],axis=0)).max()
   result['delta_max_mm']=norm(x-np.load(t/('C'+mode+'.npz'))['positions']).max()
  if mode=='grip':
   result['peak_depth_mm']=max(y['rod_pairs_depth_mm'][1] for y in frames)
   result['end_clearance_mm']=[float(closest_point_naive(rodmesh,x[-1,q['labels']==h])[1].min()) for h in [0,3,6,12,9,15]] if (rodmesh:=trimesh.Trimesh(rv,rf,process=False)) is not None else []
   result['end_pairs']=frames[-1]['rod_pairs_depth_mm'][0]
   result['hold_cross_samples']=sum(y['rod_pairs_depth_mm'][0]>0 for y in (frames[71:] if len(frames)==81 else frames[35:]))
  geo[k]=result
  motion[k]=dict(frames=frames,acceleration41=acc,thumb=x[:,q['labels']==15].mean(1),coeff=q.get('coeff'))
save('geometry_checks',geo)
save('motion_checks',dict(data=motion,release_object='Grip reversed: same surface and finite cylinder at samples 80..0. release tag is fist to open.',baseline='old and A fixed rod, X earlier approach, C and E same 64-sided closed moving 35 x 150 mm mesh. Depth samples from vertices against nearest face. Strict BVH excludes shared corners after weld. AABB pair count alone not a depth.',volume='absolute signed tetrahedra, wrist and digit boundaries capped to their own mean. Open sections and self-overlap bias estimates. 5% hand, 10% digits.'))
checks=controls()
from hands0461 import frames
mount=np.array(read(Path(sys.argv[2])/'technical/profiles.json')['poses']['r35']['mount'])
def errors(offset):
 vals=[]
 for key in frames:
  if key.startswith(('walk_','run_','idle_')):
   wrist=mat(key,'hand_r');obj=wrist@mount@offset
   vals.append([norm(obj[:3,3]-(wrist@np.linalg.inv(M)@np.r_[center/1000,1])[:3])*1000,norm(obj[:3,1]-(wrist@mount)[:3,1])])
 return np.array(vals)
shift=np.eye(4);shift[0,3]=.023
mount_ok=errors(np.eye(4))
checks['mount_translation']=bool(errors(shift)[:,0].min()>22)
checks['mount_reversed']=bool(errors(np.diag([1,-1,-1,1]))[:,1].min()>1.9)
checks['omitted_shape']=bool(geo['E3fist']['delta_max_mm']>1)
checks['NaN']=not np.isfinite(np.array([1,np.nan])).all()
save('checks',dict(repeat=read(t/'repeat.json'),negative=checks,attachment_samples=len(mount_ok),max_attachment_mm=mount_ok[:,0].max(),scope='B right only',blocked=['15,25,45,55 mm','A/C and left','production benchmark 0461'],criteria='edge >1 mm <=3x, MCP/PIP/DIP 95/110/85 deg, second difference <=1.5 mm on 41 samples, no strict crossings'))
save('references',read(t/'snow.json'))
