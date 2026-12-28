from poses_a3 import *
from metrics_a2 import metrics,serialize,controls,table,read,cv2
from hands0461 import frames
import checks04611 as c
from cuff_a2 import ring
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

def save(name,value):
 (dest/name).write_text(json.dumps(value,default=serialize,ensure_ascii=False,allow_nan=False),encoding='utf8')
def inspect(tag):
 z=dict(np.load(t/(tag+'.npz')))
 l=z['labels'];f=z['faces'];x=z['positions'];b=z['matrices']
 result=metrics(tag)
 series=result['frames']
 for count,step in [(41,2),(81,1)]:
  q=series[::step]
  acc=norm(np.diff(x[::step],2,axis=0)).max(1)
  peak=max(q,key=lambda a:a['intersection_pairs'])
  result[str(count)]=dict(cross=sum(a['intersection_pairs']>0 for a in q),worst=peak['frame'],regions=peak['regions'],volume_fail=sum(abs(a['volume_delta_pct'][0])>5 or max(abs(a['volume_delta_pct'][1:]))>10 for a in q),peak_acceleration=max(acc),jump_samples=sum(acc>1.5),max_stretch=max(a['stretch'] for a in q),normal_change_deg=max(a['normal_step_deg'] for a in q),angle_fail=sum(not a['angles_ok'] for a in q))
  if tag.endswith('grip'):
   result[str(count)]['rod_cross']=sum(a['rod_pairs_depth_mm'][0]>0 for a in q)
   result[str(count)]['rod_depth_max_mm']=max(a['rod_pairs_depth_mm'][1] for a in q)
 result['depths_mm']={}
 for h in order:
  face=f[((l[f]>=h)&(l[f]<=h+2)).all(1)]
  border=c.rim(face);loop=ring(p,face)
  cap=np.array([[a,b,len(p)] for a,b in zip(loop,np.roll(loop,1))])
  ix=np.where((l>0)&((l<h)|(l>h+2)))[0]
  depths=[]
  for y in x:
   near=ix[cKDTree(y[np.unique(face)]).query(y[ix])[0]<14]
   depths.append(measure(np.vstack([y,y[border].mean(0)]),np.vstack([face,cap]),near) if len(near) else 0.)
  result['depths_mm'][str(h)]=depths
 result['summary']['peak_digit_depth']=max(max(v) for v in result['depths_mm'].values())
 result['summary']['peak_digit_site']=max(result['depths_mm'],key=lambda h:max(result['depths_mm'][h]))
 if tag.endswith('grip'):
  mesh=trimesh.Trimesh(rv,rf,process=False)
  for i,q in enumerate(series):
   q['rod_offset_mm']=rod_offset(i/80)
   q['phase']='approach' if i<46 else ('closing' if i<74 else 'hold')
   q['clearance_mm']=[float(closest_point_naive(mesh,x[i,l==h]-q['rod_offset_mm'])[1].min()) for h in (0,3,6,12,9,15)] if i in (0,40,60,74,80) else None
  result['first_rod_intersection']=next((a['frame'] for a in series if a['rod_pairs_depth_mm'][0]),None)
 result['tip_trace']=x[:,l==15].mean(1)
 result['mapping_error']=abs((b[:,1:,:3,:3]@bind(j)[None,:,:,None])[...,0]-z['directions']).max()
 result['sha256_positions']=sha(x.tobytes())
 # Isolate mesh weighting at the same end pose, with no change to bone transforms.
 result['weights_only_displacement_mm']=norm(skin(b[-1],p,w)-x[-1]).max()
 result['axes_control_deg']=np.degrees(np.arccos(np.clip(np.sum(bind(j)*bind(J),axis=1),-1,1)))
 return result
def validate():
 z=np.load(t/'Xfist.npz');b=z['matrices'][-1].copy();expected=z['directions'][-1]
 def err(matrix):return norm((matrix[1:,:3,:3]@bind(j)[:,:,None])[:,:,0]-expected).max()
 assert err(b)<1e-6
 a=b.copy();a[1,:3,:3]=a[1,:3,:3]@rot([0,0,90])
 wrong=b.copy();wrong[[1,8]]=b[[8,1]]
 # Known synthetic shared offset, omitted by a deliberately faulty decoder.
 patch=np.zeros_like(p);patch[pad[0],2]=4
 corrupted=skin(b,p,z['weights'])
 expected_surface=skin(b,p+patch,z['weights'])
 tests=controls()
 tests.update(local_axis=err(a)>.1,bone_order=err(wrong)>.1,correction=norm(expected_surface-corrupted).max()>1)
 return tests
def compare():
 traces={}
 for k in ['X','G']:
  values=[]
  for i in range(0,81,2):
   img=cv2.imread(str(out/'intermediate'/(k+str(i)+'.png')))
   a,b=np.split(img.astype(float),2,1);u=a[:,:,2]>60;v=b[:,:,2]>60
   assert min(u.sum(),v.sum())>20000
   values.append(dict(xor=(u!=v).sum(),iou=(u&v).sum()/(u|v).sum(),mae=abs(a-b).mean()))
  im=cv2.imread(str(out/'intermediate'/('phase'+k+'.png')))
  pair=np.hstack([cv2.imread(str(out/'intermediate'/(k+str(i)+'.png')))[:,640:] for i in [0,40]])
  a=im[:,:,2]>60;b=pair[:,:,2]>60
  traces[k]=dict(frames=values,independent_phase_iou=(a&b).sum()/(a|b).sum(),distinct=(a[:,:640]!=a[:,640:]).sum())
 return traces
def cost():
 samples=np.loadtxt(t/'fullsamples.csv',delimiter=',')
 rows=read(t/'fullgpu.json')
 for row in rows:
  start=row['time']-120/row['fps']
  q=samples[(samples[:,0]>=1000*start)&(samples[:,0]<=1000*row['time'])]
  path=t/('full'+row['tag']+'.bin')
  n,m=struct.unpack('<II',path.read_bytes()[:8])
  row.update(geometry_bytes=path.stat().st_size-62208-8,bat_bytes=62208,correction_bytes=0,phase_custom_bytes=16,ram_peak_MiB=q[:,1].max()/1048576,cpu_process_cores=np.ptp(q[:,2])*1000/np.ptp(q[:,0]),gpu_device_pct=q[:,3].mean(),vram_device_MiB=q[:,4].max(),sample_count=len(q),vertices=n,triangles=m//3)
  if row['gpu_ms']==0:row['gpu_ms']=None
 table('resources',rows)
def audit():
 result=[inspect(k+m) for k in 'TUX' for m in ['fist','grip']]
 for k in result:
  k['summary']['rod_cross_41']=k['41'].get('rod_cross')
  k['summary']['volume_fail_81']=k['81']['volume_fail']
  k['summary']['rod_peak']=k['81'].get('rod_depth_max_mm')
 hist=read(base/'manual_review/checks.json')
 previous=[item['summary'] for item in hist['results'] if item['summary']['tag'] in ['oldfist','oldgrip','v3fist','v3grip','Afist','Agrip']]
 table('summary',[k['summary'] for k in result]+previous)
 mount=np.array(read(Path(sys.argv[2])/'technical/profiles.json')['poses']['r35']['mount'])
 delta=[]
 for key in frames:
  if key.startswith(('walk_','run_','idle_')):
   wrist=mat(key,'hand_r')
   delta.append(norm((wrist@mount)[:3,3]-(wrist@np.linalg.inv(M)@np.r_[center/1000,1])[:3])*1000)
 save('retargeting.json',dict(names=N,mapping=[[names[h] for h in row] for row in ids],flat=flat,grab=grab,target_centers_mm=j,source_lengths=norm(np.diff(flat[ids],axis=1)),target_lengths=norm(np.diff(j[1:].reshape(5,3,3),axis=1)),bind_axes=bind(j),mounted_frames=len(delta),mount_error_mm=max(delta),motion='Reconstructed, not mocap. Palm-local phalanx directions. Digits index, middle, little, ring, thumb. MCP bases follow palm. Final links use preceding bind axes. Reverse replays same samples.',directions={tag:np.load(t/(tag+'.npz'))['directions'][::20] for tag in ['Xfist','Xgrip']}))
 data=dict(results=result,negative=validate(),criteria=hist['criteria'],source_sha256=sha((r/'godot/Bfitted.glb').read_bytes()),historical=previous,notes='41 uniform + 40 half steps. Finger depth sampled inside capped sections, excludes palm. Cylinder BVH strict, distances below 0.01 mm alone inconclusive. Reconstruction, not clinical or mocap. No surface correction. Nonzero GPU coverage mismatch is retained.',controls=read(t/'controls.json'))
 if sys.argv[3]=='check':
  data.update(blender=read(t/'blender.json'),gpu=compare())
  cost()
 save('checks.json',data)
if __name__=='__main__':audit()
