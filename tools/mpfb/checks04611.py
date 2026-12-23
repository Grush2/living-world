"""Stage A probes. Use 'prepare' before Blender, 'check' after running BVH on negative.npz."""
from reference04611 import *
from trimesh.triangles import closest_point
def model():
 rest=get(a['attributes']['POSITION']).astype(float)
 pts=1000*(rest@M[:3,:3].T+M[:3,3])
 weights=get(a['attributes']['WEIGHTS_0'])
 joints=get(a['attributes']['JOINTS_0'])
 arm=keep|((pts[:,0]>-210)&(((joints==26)*weights).sum(1)>.45))
 triangles=get(a['indices']).reshape(-1,3)
 faces=(arm.cumsum()-1)[triangles[arm[triangles].all(1)]]
 np.savez(t/'model.npz',coords=pts[arm],faces=faces,hand=keep[arm],rest=rest,M=M,keep=keep)

def load(k):return np.load(t/f'v{k}.npz')
def read(k):return json.loads((t/(k+'_bvh.json')).read_text())
def stretch(P):return float((norm(P[E[:,1]]-P[E[:,0]])[D>1]/D[D>1]).max())
def rim(face):
 _,ids,ix=np.unique(V.round(4),axis=0,return_index=True,return_inverse=True)
 f=ix.reshape(-1)[face]
 e=np.concatenate([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]])
 pairs,counts=np.unique(np.sort(e,axis=1),axis=0,return_counts=True)
 border,m=np.unique(pairs[counts==1],return_counts=True)
 assert (m==2).all()
 return ids[border]
def volume(P,section):
 face,boundary=section
 # Signed volume with boundary fan to the local mean, including the wrist opening.
 A,B,C=(P[face]-P[boundary].mean(0)).transpose(1,0,2)
 return abs(float(np.sum(np.cross(A,B)*C)/6))
def flex(F):
 v=(F[1:13,:3,:3]@axes[:,:,None])[:,:,0].reshape(4,3,3)
 base=np.tile([1.,0,0],(4,1,1))
 directions=np.concatenate([base,v],1)
 return np.rad2deg(np.arccos(np.clip((directions[:,1:]*directions[:,:-1]).sum(2),-1,1)))
def angle_ok(q):return bool(((q>=0)&(q<=[95,110,85])).all())
def opposition(P):
 thumb=P[pad[-1]].mean(0)
 return bool(thumb[2]>max(P[x,2].mean() for x in pad[:2]) and P[pad[1],1].mean()-6<thumb[1]<P[pad[0],1].mean()+9)
def prepare():
 model()
 P=load(3)['positions'][0].copy()
 P[groups[0],1]-=27
 np.savez(t/'negative.npz',positions=[P],faces=I,rest=V,labels=L)
def region_dist(P,j,k):
 # Bidirectional nearest vertex to triangles entirely on the distal section.
 pair=[]
 for h,l in [(j,k),(k,j)]:
  f=I[(L[I]==l+2).all(1)]
  u=I[(L[I]==h+2).all(1)]
  tri=P[f];v=P[np.unique(u)]
  x=np.tile(tri,(len(v),1,1));y=np.repeat(v,len(tri),0)
  pt=closest_point(x,y)
  ds=norm(pt-y);i=ds.argmin()
  pair.append((float(ds[i]),[y[i].tolist(),pt[i].tolist()]))
 return min(pair,key=lambda a:a[0])
def audit():
 outdir=out/'manual_review'
 old=read('v0')
 info={'scope':'B right only. 41 states forward, reverse uses same states. Distances mm; angles degrees.',
 'criteria':{'stretch':'ratio <= 3 where rest edge >1mm','volume':'whole wrist-capped absolute delta <=5%, per digit <=10% from bind as a screening proxy',
 'spacing':'distal vertex distance <=3mm closed; vertex to face estimates separately. No triangle crossing allowed.',
 'angles':'3D unsigned directions vs +X and previous segment. MCP/PIP/DIP <=95/110/85 deg; no medical assessment.',
 'motion':'flag second differences >1.5mm/sample^2, ~1/10 smallest distal width. Diagnostic only.',
 'reference':'004.6.1 relax and fist, same normalized interpolation; UV splits welded at 0.0001 mm in BVH. Signed volume fan caps are approximate.'}}
 info['geometry']={'positions':len(V),'triangles':len(I),'bones':N,'joints_mm':J.tolist(),'bind_axes':(M[:3,:3]@R[:,:3,:3]).tolist(),'joint_slices':[]}
 for b in range(1,16):
  axis=M[:3,:3]@R[b,:3,1]
  q=V[(abs((V-J[b])@axis)<3)&(norm(V-J[b])<18)]-J[b]
  info['geometry']['joint_slices'].append([N[b],len(q),((q.min(0)+q.max(0))/2).tolist(),float(norm(J[b+1]-J[b])) if b%3 else float(((V[L==b]-J[b])@axis).max())])
 raw=(r/'godot/Bfitted.glb').read_bytes()
 off=28+struct.unpack_from('<I',raw,12)[0]
 corr={}
 for name,entry in zip(g['meshes'][3]['extras']['targetNames'],a['targets']):
  sp=g['accessors'][entry['POSITION']]['sparse'];idx=sp['indices']
  rows=np.frombuffer(raw,'<u2',sp['count'],off+g['bufferViews'][idx['bufferView']]['byteOffset']+idx.get('byteOffset',0))
  corr[name]=int(keep[rows].sum())
 info['geometry']['morph_vertices']=corr
 info['independent_blender_skeletal_only']=json.loads((t/'skeletal.json').read_text())
 info['v3_skeletal_note']='Surface correction excluded from independent skeletal replay. Nearest distances show why bone matrices alone do not reproduce v3.'
 info['main_regression']=(t/'game.log').read_text(encoding='utf8',errors='replace')[-350:]
 info['welded_cap_note']='Boundary vertex mean per region. Section order: whole hand, index, middle, ring, little, thumb.'
 info['input_sha256']=sha(raw)
 weights=get(a['attributes']['WEIGHTS_0'])[keep]
 info['weights_error']=float(abs(weights.sum(1)-1).max())
 info['max_influences']=int((weights>0).sum(1).max())
 info['replay']=sha((t/'v3.npz').read_bytes())==sha((out/'archive/replay/technical/v3.npz').read_bytes())
 info['variants']=[]
 sections=[I]+[I[((L[I]>=j)&(L[I]<=j+2)).all(1)] for j in order]
 sections=[(f,rim(f)) for f in sections]
 vol0=np.array([volume(V,f) for f in sections])
 wrist=np.where(V[:,0]<-102)[0]
 for k in range(4):
  data=load(k);pts=data['positions'];bvh=read(f'v{k}')
  m=data['matrices']
  act=np.array([joints(F) for F in m])
  bones=norm(np.diff(act[:,1:].reshape(-1,5,3,3),axis=2))
  bone_error=float(abs(bones-norm(np.diff(J[1:].reshape(5,3,3),axis=1))).max())
  row={'id':k,'finite':bool(np.isfinite(m).all() and np.isfinite(pts).all()),'bone_length_error_mm':bone_error,
       'fixed_indices':bool(np.array_equal(I,data['faces'])),'cut_motion_mm':float(norm(pts[:,sections[0][1]]-V[sections[0][1]]).max()),'wrist_max_mm':float(norm(pts[:,wrist]-V[wrist]).max()),'frames':[]}
  for i,(F,P,x) in enumerate(zip(m,pts,bvh)):
   q=flex(F)
   diff=np.array([volume(P,f) for f in sections])/vol0-1
   acc=norm(pts[i+1]-2*P+pts[i-1]) if 0<i<40 else np.zeros(len(P))
   row['frames'].append(dict(i=i,vertex_gaps=gaps(P).tolist(),angles=q.tolist(),angles_ok=angle_ok(q),
       stretch=stretch(P),volume_delta=diff.tolist(),volume_ok=bool(abs(diff[0])<=.05 and max(abs(diff[1:]))<=.1),
       cross=x['total'],regions=x['regions'],new_pairs=len(set(map(tuple,x['pairs']))-set(map(tuple,old[i]['pairs']))),
       second_difference_mm=float(acc.max()),peak_label=N[L[acc.argmax()]],thumb_pad=P[pad[-1]].mean(0).tolist()))
   if i in (0,20,40):
    row['frames'][-1]['surface']=[region_dist(P,j,l) for j,l in zip(order,order[1:4])]
  seq=row['frames']
  row['passes']={key:sum(map(bool,[fn(f) for f in seq])) for key,fn in {
   'no_cross':lambda f:not f['cross'],'no_new':lambda f:not f['new_pairs'],'stretch':lambda f:f['stretch']<=3,
   'angles':lambda f:f['angles_ok'],'volume':lambda f:f['volume_ok']}.items()}
  row['jumps']=[f['i'] for f in seq if f['second_difference_mm']>1.5]
  row['end_thumb']=opposition(pts[-1])
  row['end_spacing']=bool(max(gaps(pts[-1]))<=3)
  info['variants'].append(row)
  print(k,row['passes'],row['jumps'],row['end_thumb'],row['wrist_max_mm'],np.round(seq[-1]['volume_delta'],3),np.round([x[0] for x in seq[-1]['surface']],3))
 P=pts[-1];far=P.copy();far[pad[0],1]+=30
 bent=m[-1].copy();bent[2,:3,:3]=bent[1,:3,:3]@rot([0,-145,0])
 inverted=P.copy();inverted[pad[-1],2]-=70
 pulled=P.copy();pulled[E[10,0],0]+=130
 info['controls_detected']=dict(spread=bool(max(gaps(far))>3),cross=read('negative')[0]['total']>0,bend=not angle_ok(flex(bent)),thumb=not opposition(inverted),stretch=stretch(pulled)>3)
 info['full_cycle']={'ticks':81,'unique':41,'max_step_mm':float(norm(np.diff(pts,axis=0)).max()),'duration_s':80/60,'slow_s':80/20}
 print(info['controls_detected'],info['geometry']['morph_vertices'],info['replay'])
 write(outdir/'checks.json',info)
if __name__=='__main__':
 if sys.argv[3]=='prepare':prepare()
 else:audit()
