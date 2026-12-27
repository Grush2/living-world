from anatomy_a2 import *
import checks04611 as c, csv, cv2
read=lambda path:json.loads(path.read_text(encoding='utf8'))
def serialize(x):
 if isinstance(x,np.ndarray):return x.tolist()
 return x.item()
def normal(p,f):
 a,b,d=p[f].transpose(1,0,2)
 return safe(np.cross(b-a,d-a))
def metrics(tag):
 z=dict(np.load(t/(tag+'.npz')))
 p,j,w,l,f,x,F=[z[k] for k in ['rest','centers','weights','labels','faces','positions','matrices']]
 c.V=p;c.L=l;c.I=f;c.pad=[np.where(l==h+2)[0] for h in order]
 c.axes=axes if tag.startswith(('old','v3')) else dirs(j)
 e=np.unique(np.sort(np.concatenate([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]),axis=1),axis=0)
 lengths=norm(p[e[:,0]]-p[e[:,1]])
 sections=[]
 for h in [0]+order:
  face=f if h==0 else f[((l[f]>=h)&(l[f]<=h+2)).all(1)]
  border=c.rim(face)
  sections.append((face,border if len(border) else np.unique(face)))
 def vol(y):return np.array([volume(y,s) for s in sections])
 base=vol(p)
 wrist=c.rim(f)
 if not len(wrist):wrist=np.where(p[:,0]<-90)[0]
 bv=read(t/(tag+'_bvh.json'));rod_data=read(t/(tag[:-4]+'rod.json')) if tag.endswith('grip') else None
 frames=[];prevn=None
 for i,(y,b) in enumerate(zip(x,F)):
  v=100*(vol(y)/base-1)
  n=normal(y,f)
  angles=flex(b)
  q=b[:,:3,3]+(b[:,:3,:3]@j[:,:,None])[:,:,0]
  bone=np.diff(q[1:].reshape(5,3,3),axis=1)
  delta=norm(bone)-norm(np.diff(j[1:].reshape(5,3,3),axis=1))
  lengths2=norm(y[e[:,0]]-y[e[:,1]])
  ratio=(lengths2[lengths>1]/lengths[lengths>1]).max()
  pairs=bv[i]['pairs']
  size=0
  if pairs:
   # Spatial extent of surface patches involved, not penetration depth.
   cloud=y[f[np.unique(pairs)]].reshape(-1,3)
   size=norm(np.ptp(cloud,axis=0))
  gap=[cKDTree(y[a]).query(y[h])[0].min() for a,h in zip(c.pad,c.pad[1:4])]
  palm=[cKDTree(y[l==0]).query(y[h])[0].min() for h in c.pad[:4]]
  frames.append(dict(frame=i,stretch=ratio,intersection_pairs=len(pairs),patch_diagonal_mm=size,regions=bv[i]['regions'],gap_mm=gap,pad_palm_vertex_mm=palm,volume_delta_pct=v,angles=angles,angles_ok=angle_ok(angles),bone_error_mm=abs(delta).max(),wrist_mm=norm(y[wrist]-p[wrist]).max(),normal_step_deg=0 if prevn is None else np.rad2deg(np.arccos(np.clip((n*prevn).sum(1),-1,1))).max(),rod_pairs_depth_mm=None if rod_data is None else rod_data[i]))
  prevn=n
 stride=(len(x)-1)//40
 primary=frames[::stride]
 def peak(field):return max(a[field] for a in primary)
 acc=norm(np.diff(x[::stride],2,axis=0)).max(1)
 touch=[region_dist(x[-1],i,k)[0] for i,k in zip(order,order[1:4])]
 summary=dict(tag=tag,vertices=len(p),triangles=len(f),no_cross_41=sum(not a['intersection_pairs'] for a in primary),cross_all=sum(a['intersection_pairs']>0 for a in frames),samples=len(x),volume_ok_41=sum(abs(a['volume_delta_pct'][0])<=5 and max(abs(a['volume_delta_pct'][1:]))<=10 for a in primary),stretch_ok_41=sum(a['stretch']<=3 for a in primary),angle_ok_41=sum(a['angles_ok'] for a in primary),max_stretch=peak('stretch'),max_accel=acc.max(),smooth_failures=sum(acc>1.5),gap_max_mm=max(touch),pad_palm_max_mm=max(primary[-1]['pad_palm_vertex_mm']),thumb_end=opposition(x[-1]),volume_end_pct=primary[-1]['volume_delta_pct'][0],worst_four_pct=max(abs(primary[-1]['volume_delta_pct'][1:5])),bone_error=peak('bone_error_mm'),wrist=peak('wrist_mm'),normal_max_deg=peak('normal_step_deg'),rod_end_depth=rod_data[-1][1] if rod_data else '',rod_cross_states=sum(v[0]>0 for v in rod_data) if rod_data else '')
 print(tag,*[round(float(summary[k]),2) for k in list(summary)[3:19]],flush=True)
 return dict(summary=summary,frames=frames,acceleration=acc,end_gaps=touch,weight_error=abs(w.sum(1)-1).max(),influences=(w>0).sum(1).max(),finite=np.isfinite(F).all() and np.isfinite(x).all(),fixed_indices=bool(f.min()>=0 and f.max()<len(p) and x.shape[1]==len(p)),degenerate_rest=sum(norm(normal(p,f))<.5),joint_shift=j-J,opened_finite=np.isfinite(z['opened']).all())
def controls():
 info=read(t/'controls.json')
 z=np.load(t/'Afist.npz');x=z['positions'][::2].copy()
 c.V=V;c.I=I;c.pad=pad;c.L=L;c.axes=axes
 y=x[-1].copy();y[pad[0],1]+=65
 b=z['matrices'][-1].copy();b[1,:3,:3]=rot(np.array([0,180,0]))
 u=x[-1].copy();u[pad[4],2]=-100
 x[12,123,0]+=35
 ii=I[((L[I]>=1)&(L[I]<=3)).all(1)];sec=(ii,c.rim(ii))
 return dict(spread=max(gaps(y))>3,adjacent=info['adjacent']>0,palm=info['palm']>0,object=info['rod'][0]>0 and info['rod'][1]>0,angle=not angle_ok(flex(b)),thumb=not opposition(u),stretch=stretch(y)>3,volume=volume(V*.75,sec)/volume(V,sec)<.9,jump=norm(np.diff(x,2,axis=0)).max()>1.5)
def table(name,rows):
 with open(dest/(name+'.csv'),'w',encoding='utf-8-sig',newline='') as h:
  writer=csv.DictWriter(h,fieldnames=rows[0]);writer.writeheader();writer.writerows(rows)
def gpu():
 samples=np.loadtxt(t/'samples.csv',delimiter=',')
 rows=read(t/'gpu.json')
 for row in rows:
  st=row['time']-120/row['fps']
  q=samples[(samples[:,0]>=1000*st)&(samples[:,0]<=1000*row['time'])]
  key=row['tag']
  z=np.load(t/(key+'fist.npz'))
  row.update(geometry_bytes=(t/(key+'.bin')).stat().st_size-62208-8,bat_bytes=62208,correction_bytes=0,ram_peak_MiB=q[:,1].max()/1048576,cpu_process_cores=np.ptp(q[:,2])*1000/np.ptp(q[:,0]),gpu_device_pct=q[:,3].mean(),vram_device_MiB=q[:,4].max(),sample_count=len(q),vertices=len(z['rest']),triangles=len(z['faces']))
 for row in rows:row['scenario']='hand'
 samples=np.loadtxt(t/'fullsamples.csv',delimiter=',')
 for row in read(t/'fullgpu.json'):
  st=row['time']-120/row['fps']
  q=samples[(samples[:,0]>=1000*st)&(samples[:,0]<=1000*row['time'])]
  path=t/('full'+row['tag']+'.bin')
  n,m=struct.unpack('<II',path.read_bytes()[:8])
  row.update(geometry_bytes=path.stat().st_size-62208-8,bat_bytes=62208,correction_bytes=0,ram_peak_MiB=q[:,1].max()/1048576,cpu_process_cores=np.ptp(q[:,2])*1000/np.ptp(q[:,0]),gpu_device_pct=q[:,3].mean(),vram_device_MiB=q[:,4].max(),sample_count=len(q),vertices=n,triangles=m//3,scenario='full_B_hand_motion_only')
  rows.append(row)
 table('resources',rows)
 result={}
 for key in ['A','B','C','old']:
  values=[]
  for k in range(0,81,2):
   img=cv2.imread(str(out/'intermediate'/(key+str(k)+'.png')))
   a,b=np.split(img.astype(float),2,1)
   ma=a[:,:,2]>60;mb=b[:,:,2]>60
   assert min(ma.sum(),mb.sum())>20000
   values.append([(ma!=mb).sum(),np.abs(a-b).mean(),(ma&mb).sum()/(ma|mb).sum()])
  result[key]=values
  print(key,np.min(values,0),np.max(values,0))
 return result
if __name__=='__main__':
 rows=[metrics(k+m) for k in ['old','v3','A','B','C'] for m in ['fist','grip']]
 table('summary',[a['summary'] for a in rows])
 data=dict(results=rows,negative=controls(),gpu_xor_mae_iou=gpu(),notes='41 uniform primary states + 40 half steps for A/B/C. Reverse replays same samples. Closed wrist B uses centroid. Thumb opposition is a fist criterion. v3 cylinder uses skeletal proxy only. Depth is sampled inside a capped 64-sided rod. Patch diagonal is not depth.',source_sha256=sha((r/'godot/Bfitted.glb').read_bytes()),repeat=(t/'repeat.txt').read_text().strip())
 print(data['negative'])
 (dest/'checks.json').write_text(json.dumps(data,default=serialize,allow_nan=False),encoding='utf8')
