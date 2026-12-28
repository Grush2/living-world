"""One fixed transfer from A5-R. Snow Rig (CC) Blender Foundation | studio.blender.org."""
from hand_a5r import *
import hand_a5r as lab
base=out.parent/'stage_a5_r'/'technical'
source=out.parent/'stage_a4/archive/snow.blend'
assert sha(source.read_bytes())=='65fa84021fce4dff4d149a6b1c4a6e133f2c3c3dd3dfdcf37c54a1a745b05701'
def getclip(tag,m):
 return dict(np.load((base if tag=='R2' else t)/(tag+m+'.npz')))
def experiment():
 z=np.load(t/'bind.npz')
 p,w,f,j,end=[z[k] for k in ('p','w','f','j','end')]
 x=unit(j[4]-j[0]);y=unit(j[1]-j[7]);zz=unit(np.cross(x,y))
 if zz@(j[15]-j[4])<0:zz=-zz
 T=np.array([x,unit(y-x*(x@y)),zz]).T
 # One isotropic calibration by wrist, middle joints and fingertip.
 def span(b,v):
  return norm(np.diff(b[[0,4,5,6]],axis=0)).sum()+norm(v-b[6],).max()
 scale=span(J,V[L==6])/span(j,p[w.argmax(1)==6])
 lab.axis=safe((end[1:]-j[1:])@T)
 p=(p-j[4])@T*scale;j=(j-j[4])@T*scale
 if np.linalg.det(T)<0:f=f[:,::-1]
 w[np.arange(len(w))[:,None],np.argsort(-w)[:,4:]]=0
 w/=w.sum(1,keepdims=True)
 print('scale',scale,'bounds',p.min(0),p.max(0),'wrist',j[0])
 for mode in modes:
  v=getclip('R2',mode)['directions']
  def phase(u):
   if mode=='grip':return smooth(np.clip((u-.24)/.64,0,1))
   if mode=='release':return 1-smooth(u)
   return smooth(u) if mode in ('fist','oppose') else 0
  seq=np.array([cup(j,q,phase(i/80)) for i,q in enumerate(v)])
  y=np.array([skin(b,p,w) for b in seq])
  assert np.isfinite(y).all() and np.max(abs(w.sum(1)-1))<1e-8 and (w>0).sum(1).max()<=4
  assert abs(np.linalg.det(seq[:,:,:3,:3])-1).max()<1e-7
  yield mode,dict(rest=p,centers=j,weights=w,labels=w.argmax(1),faces=f,matrices=seq,positions=y,directions=v,opened=skin(cup(j,getclip('R2','open')['directions'][0],0),p,w),scale=scale)
if sys.argv[3]=='prepare':
 for mode,arrays in experiment():np.savez(t/('R3'+mode+'.npz'),**arrays)
if sys.argv[3]=='evaluate':
 report={}
 for mode,arrays in experiment():
  assert all(np.array_equal(v,getclip('R3',mode)[k]) for k,v in arrays.items())
  result=metrics('R3'+mode)
  save(t/('R3'+mode+'.json'),result)
  for tag,row in [('R2',read(base/('R2'+mode+'.json'))),('R3',result)]:
   info=row['summary'].copy()
   info['volume_fail_81']=sum(abs(u['volume_delta_pct'][0])>5 or max(abs(a) for a in u['volume_delta_pct'][1:])>10 for u in row['frames'])
   info['peak_normal_step']=max(u['normal_step_deg'] for u in row['frames'])
   if mode=='grip':info['peak_depth']=max(u['rod_pairs_depth_mm'][1] for u in row['frames'])
   report[tag+mode]=info
 save(dest/'comparison.json',dict(clips=report,repeat_arrays=10,source_sha256=sha(source.read_bytes()),credit='Snow Rig (CC) Blender Foundation | studio.blender.org https://studio.blender.org/characters/snow/v5/ CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ Right bind geometry extracted, scaled, weight groups reduced, driven by R2 directions.',scale_mm_per_unit=arrays['scale']))


def put(file,p,f):
 a,b,c=p[f].transpose(1,0,2)
 normal=np.zeros_like(p)
 np.add.at(normal,f.ravel(),np.repeat(np.cross(b-a,c-a),3,axis=0))
 for x in [np.array([len(p),f.size],'<i4'),p.astype('<f4'),safe(normal).astype('<f4'),f.astype('<i4')]:file.write(x.tobytes())

if sys.argv[3]=='render':
 with open(t/'scene.bin','wb') as file:
  put(file,rv,rf)
  for tag in ['R2','R3']:
   z=getclip(tag,'fist')
   put(file,z['opened'],z['faces'])
   for mode in modes[:4]:
    for y in getclip(tag,mode)['positions'][::2]:put(file,y,z['faces'])
