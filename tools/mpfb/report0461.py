"""Run with <source> <stage> report after Godot and Blender."""
from hands0461 import *
import csv,io
from PIL import Image
review=d/'manual_review'
def read(name):return json.loads((t/name).read_text(encoding='utf8'))
def savecsv(file,rows):
 with (review/file).open('w',newline='',encoding='utf8') as fp:
  w=csv.DictWriter(fp,fieldnames=rows[0]);w.writeheader();w.writerows(rows)
def contacts():
 rows=[];bad=[]
 for p in 'ABC':
  g,get=glb(p)
  faces=get(g['meshes'][3]['primitives'][0]['indices']).reshape(-1,3)
  for s in 'rl':
   M,J,V,W,N,R,keep=canonical(p,s)
   idx=(keep.cumsum()-1)[faces[keep[faces].all(1)]]
   for key,item in bank.items():
    if 'diameter' not in item:continue
    P=skin(np.array(item['matrix']),V,W)
    # Triangle interiors, edges and all vertices. Analytic rod (infinite), box or ball.
    tri=P[idx];points=np.vstack((P,tri.mean(1),((tri+np.roll(tri,1,1))/2).reshape(-1,3)))
    c=np.array(item['center']);radius=item['diameter']/2
    dist=sdf(points,c,radius,item['shape'])
    minpad=[float(dist[:len(V)][W.argmax(1)==i].min()) for i in [0,3,6,9,12,15]]
    rows.append(dict(profile=p,side=s,pose=key,diameter=2*radius,section=item['shape'],sample_count=len(points),min_mm=float(dist.min()),inside=int((dist<0).sum()),pads_mm=minpad))
    if key=='35':
     for defect,v in [('shift',P+[.0,0,45]),('rotation',(P-c)@Rotation.from_euler('x',70,degrees=True).as_matrix()+c)]:
      depth=sdf(v,c,radius,'round')
      bad.append([p,s,defect,bool(depth.min()<-5 or depth.min()>5)])
 return rows,bad
def levels():
 results=[]
 for p in 'ABC':
  for level in range(4):
   raw=(t/(p+str(level)+'.surface')).read_bytes()
   n=struct.unpack_from('<I',raw)[0]
   v=np.frombuffer(raw,'<f4',n*11,4)
   pos=v[:3*n].reshape(-1,3)
   ids=v[3*n:7*n].reshape(-1,4).astype(int)
   w=v[7*n:].reshape(-1,4)
   faces=np.frombuffer(raw,'<i4',offset=4+44*n).reshape(-1,3)
   for s,j in [('r',27),('l',8)]:
    M=hands[s][0]
    W=np.zeros((n,53))
    np.add.at(W,(np.arange(n)[:,None],ids),w)
    W=W[:,j:j+16]
    keep=W.sum(1)>.5
    sub=W[keep]
    sub[:,0]+=1-sub.sum(1)
    P=(pos[keep]@M[:3,:3].T+M[:3,3])*1000
    idx=(keep.cumsum()-1)[faces[keep[faces].all(1)]]
    gaps={}
    for k in ['29','35','45','32']:
     z=bank[k]
     verts=skin(np.array(z['matrix']),P,sub)
     if not len(idx):
      gaps[k]=None;continue
     tri=verts[idx]
     q=np.vstack((verts,tri.mean(1),((tri+np.roll(tri,1,1))/2).reshape(-1,3)))
     gaps[k]=float(sdf(q,np.array(z['center']),z['diameter']/2,z['shape']).min())
    results.append(dict(p=p,lod=level,side=s,hand=int(keep.sum()),digits=int((sub[:,1:].sum(1)>.5).sum()),triangles=len(idx),min_mm=gaps,weight_error=float(abs(w.sum(1)-1).max())))
 return results
def checks():
 shots=read('shots.json')
 report=read('finalreport.json')
 raw=report['tests']
 rerun=read('verifyreport.json')['tests']
 diagnostics=dict(raw,**rerun)
 print('failures',[(k,v) for k,v in diagnostics.items() if v[1]])
 motion=report['states'];byid={str(x):[] for x in shots['shots']}
 for item in motion:byid[item[0]].append(item)
 def owns(id,items):return [(x[1],x[2]) for x in items]==[('rl'[j],k) for j,k in enumerate(shots['shots'][id]['kinds']) if k]
 ownership=all(owns(k,v) for k,v in byid.items() if shots['shots'][k]['mode']!='crowd')
 pick=[byid[x[0]][0][4:7] for x in shots['movies']['16'][:49]]
 err=np.linalg.norm(np.diff(np.array(pick),axis=0),axis=1)*1000
 z=np.array(bank['100']['center'])
 expected=[(mat('pickup_'+str(max(16,i)),'hand_r')@buildpose('r','100')[1])[:3,3] for i in range(49)]
 diff=np.linalg.norm(np.array(pick)-expected,axis=1)*1000
 rows,bad=contacts()
 first=next(k for k,v in byid.items() if len(v)==1)
 damaged=[byid[first][0].copy()];damaged[0][1]='l' if damaged[0][1]=='r' else 'r'
 bad.append(['B','owner','wrong_side',not owns(first,damaged)])
 dual=bar('mixed_12','staff','l')
 point=dual['mount']@np.array([0,-dual['span']/2,0,1])
 point[0]+=.01
 bad.append(['B','support','10 mm',bool(np.linalg.norm((np.linalg.inv(dual['mount'])@point)[:3]-[0,-dual['span']/2,0])>.0002)])
 loops={}
 for c,clip in json.loads((r/'registry.json').read_text())['clips'].items():
  if not clip['loop'] or c.startswith('demo'):continue
  loops[c]=[float(np.linalg.norm(((mat(clip['keys'][0],'hand_'+s)-mat(clip['keys'][-1],'hand_'+s))@buildpose(s,'35')[1])[:3,3])*1000) for s in 'rl']
 print('loops',loops,'negative',sum(x[-1] for x in bad),'pickup',max(diff),max(err))
 comparisons=[]
 for group in np.array(shots['pages']['10'][1]).reshape(-1,3):
  old,ref,new=[np.asarray(Image.open(d/'intermediate'/(k+'.png')).convert('RGB')).astype(float) for k in group]
  comparisons.append(dict(ids=group.tolist(),mae=float(abs(new-ref).mean()),old_mae=float(abs(old-ref).mean())))
 print('comparisons',comparisons)
 blender=read('blender.json')
 bars=read('profiles.json')['bar']
 lod=levels()
 write(review/'grip_contacts.json',dict(units='mm; sampled LBS without shape keys, infinite analytic handle; pinch targets index/thumb only',pads=['palm','index','middle','pinky','ring','thumb'],samples=rows,godot_lod=lod,blender=blender,duo_span_mm={k:1000*v['span'] for k,v in bars.items()},alignment=diagnostics,profiles=bank))
 print('surface',[(k,round(min(x['min_mm'] for x in rows if x['pose']==k),3)) for k in bank if 'diameter' in bank[k]])
 write(review/'equipment_checks.json',dict(columns=['image','side','item','key','x','y','z','lod'],states=motion,checks=diagnostics,pickup=dict(sequence=pick,error_mm=diff.tolist(),step_mm=err.tolist(),contact=16),loops_mm=loops,negative=bad,comparisons=comparisons,ownership=ownership))
 cases={}
 def case(k,v):
  v=list(v);cases[k]=dict(tested=len(v),passed=sum(map(bool,v)),failed=len(v)-sum(map(bool,v)),skipped=0)
 case('Godot assertion families (not frames)',[v[1]==0 for v in diagnostics.values()])
 case('Blender simultaneous hand poses: no cross-digit triangle pairs',[not sum(v['overlap'].values()) for v in blender])
 case('Blender stretch <= 3x above 1mm',[v['bad_edges']==0 for v in blender])
 case('negative controls detected',[x[-1] for x in bad])
 case('equipment sequence and pickup',[ownership,max(diff)<=.2,max(err[:16])<=.2])
 case('repeated pose generation',[hashlib.sha256((t/'bank.json').read_bytes()).hexdigest()==(t/'replay.sha').read_text().strip().lower()])
 case('weights and rest',[np.allclose(canonical(p,s)[3].sum(1),1) and np.allclose(canonical(p,s)[5],hands[s][5]) for s in 'rl' for p in 'ABC'])
 case('valid profiles',[np.isfinite(item['matrix']).all() and np.allclose(np.linalg.det(np.array(item['matrix'])[:,:3,:3]),1) for item in bank.values()])
 case('diameter',[bank[str(i)]['diameter']==i for i in range(15,56,10)])
 case('imported hand samples, finite distances and normalized weights',[x['digits']>0 and x['weight_error']<.0001 and all(v is not None and np.isfinite(v) for v in x['min_mm'].values()) for x in lod])
 print(cases)
 write(review/'checks.json',dict(cases=cases,original_capture=raw,verified=rerun,reason='bar spear now checked against both hands and shaft midpoint; original 150 position and 150 orientation mismatches preserved',prior=read('oldchecks.json'),main_log_tail=(t/'game.log').read_text(encoding='utf8',errors='replace')[-350:],exclusions=['direct shader vertex readback','human art approval','arbitrary clip blends','unseen hand rigs']))
def performance():
 results=[];resources=[]
 for folder in [d/'archive'/'timing1',t]:
  for mode in ['before','after']:
   data=json.loads((folder/(mode+'cost.json')).read_text())
   ram=np.loadtxt(folder/(mode+'.ram'),delimiter=',')
   for line in (folder/(mode+'.jsonl')).read_text().splitlines():
    a=json.loads(line);v=np.fromfile(folder/a['trace']).reshape(-1,10)
    times=v[:,0]
    live=ram[(ram[:,0]>=a['begin']*1000)&(ram[:,0]<=(a['begin']+a['seconds'])*1000)]
    ident=dict(series=folder.name,mode=mode,n=a['n'],rep=a['rep'],lod=a['case'])
    results.append(dict(**ident,frames=len(v),fps=1000/times.mean(),p50=np.percentile(times,50),p95=np.percentile(times,95),p99=np.percentile(times,99),max_ms=max(times),cpu_ms=v[:,1].mean(),gpu_ms=v[:,2].mean(),ram_peak_bytes=live[:,1].max() if len(live) else '',video_counter_bytes=max(v[:,5]),calls=np.median(v[:,4]),grip_refresh_us=np.median(data['microseconds'][0]),swap_us=np.median(data['microseconds'][1])))
    resources.append(dict(**ident,**a['final'],bat=data['bat'],mounts=data['items'],hands=data['extra'],additional_shapes=0,pose_json=(t/'bank.json').stat().st_size if data['extra'] else 0,recipe_json=(t/'profiles.json').stat().st_size if data['extra'] else 0))
 savecsv('summary.csv',results);savecsv('resources.csv',resources)
 for n in (1,100,500,1000,2000,10000):
  print(n,[(mode, np.mean([[v['fps'],v['gpu_ms'],v['cpu_ms'],v['p95']] for v in results if v['n']==n and v['series']=='technical' and v['mode']==mode],0).round(3)) for mode in ['before','after']])
if __name__=='__main__':
 checks()
 if sys.argv[3]=='report':performance()
