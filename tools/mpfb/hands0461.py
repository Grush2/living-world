import sys,json,hashlib
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation
from scipy.optimize import least_squares
r=Path(sys.argv[1]); d=Path(sys.argv[2]); t=d/'technical'
import struct

def glb(p):
 raw=(r/'godot'/(p+'fitted.glb')).read_bytes()
 size=struct.unpack_from('<I',raw,12)[0]
 g=json.loads(raw[20:20+size])
 def get(i):
  a=g['accessors'][i];v=g['bufferViews'][a['bufferView']]
  return np.frombuffer(raw,{5126:'<f4',5123:'<u2',5121:'u1',5125:'<u4'}[a['componentType']],a['count']*{'VEC3':3,'VEC4':4,'SCALAR':1,'MAT4':16}[a['type']],28+size+v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(a['count'],-1)
 return g,get

def unit(x):return x/np.linalg.norm(x)
def hand(p,side):
 g,get=glb(p);s=g['skins'][0];a=g['meshes'][3]['primitives'][0]['attributes']
 names=[g['nodes'][j]['name'] for j in s['joints']]
 rest=np.linalg.inv(get(s['inverseBindMatrices']).astype(float).reshape(-1,4,4).transpose(0,2,1))
 j=names.index('hand_'+side)
 joints=rest[j:j+16,:3,3]*1000
 y=unit(joints[1]-joints[7]);z=unit(np.cross(joints[4]-joints[0],y))
 if z@(joints[14]-joints[4])<0:z=-z
 x=unit(np.cross(y,z))
 M=np.eye(4); M[:3,:3]=np.array([x,y,z]);M[:3,3]=-M[:3,:3]@joints[4]/1000
 w=np.zeros((len(get(a['POSITION'])),len(names)))
 np.add.at(w,(np.arange(len(w))[:,None],get(a['JOINTS_0'])),get(a['WEIGHTS_0']))
 keep=w[:,j:j+16].sum(1)>.5
 V=get(a['POSITION'])[keep]@M[:3,:3].T*1000+M[:3,3]*1000
 W=w[keep,j:j+16];W[:,0]+=1-W.sum(1)
 return M,joints@M[:3,:3].T+M[:3,3]*1000,V,W,names[j:j+16],rest[j:j+16],keep

def write(path,a):
 path.write_text(json.dumps(a,ensure_ascii=False,indent=1,allow_nan=False),encoding='utf8')

frames=json.loads((r/'motion.json').read_text())['frames']
def mat(key,n):return np.array(frames[key]['transforms'][n]).T
def audit():
 out={}
 for p in 'ABC':
  for s in 'rl':
   M,J,V,W,N,R,k=hand(p,s)
   groups={}
   for clip in ['walk','run','idle','bar','pickup','use','down','up']:
    poses=np.array([np.linalg.inv(mat(key,N[0]))@np.array([mat(key,n) for n in N[1:]]) for key in frames if key.startswith(clip+'_')])
    groups[clip]=[len(poses),float(abs(poses[:,:,:3,:3]-poses[0,:,:3,:3]).max())]
   out[p+s]=dict(vertices=len(V),bones=N,local_mm=J.tolist(),rest=R.tolist(),span_mm=float(np.linalg.norm(J[1]-J[7])),finger_motion=groups,
     lengths=np.linalg.norm(np.diff(J[1:].reshape(5,3,3),axis=1),axis=2).tolist(),weights=int((W>0).sum(1).max()),input=hashlib.sha256((r/'godot'/(p+'fitted.glb')).read_bytes()).hexdigest())
 write(d/'archive'/'baseline.json',out)
 print(out['Br']['finger_motion'])
if sys.argv[3]=='audit':
 audit();sys.exit()


# Millimetres in a palm frame, +X distal, +Y radial, +Z volar.
def canonical(p,s):
 M,J,V,W,N,R,k=hand(p,s)
 if s=='r':M[0]*=-1;V[:,0]*=-1;J[:,0]*=-1
 return M,J,V,W,N,R,k
M,J,V,W,N,R,_=canonical('B','l')
label=W.argmax(1)
def fk(a):
 # Relative flexion about the palm width, then limited MCP abduction.
 rot=np.zeros((15,3))
 rot[:12,1]=-a[:12]
 rot[::3][:4,2]=a[12:16]
 rot[12:]=a[16:25].reshape(3,3)
 B=Rotation.from_rotvec(np.deg2rad(rot)).as_matrix().reshape(5,3,3,3)
 T=np.tile(np.eye(4),(5,3,1,1))
 j=J[1:].reshape(5,3,3)
 T[:,:,:3,:3]=B
 T[:,:,:3,3]=j-(B@j[:,:,:,None])[...,0]
 for i in [1,2]:T[:,i]=T[:,i-1]@T[:,i]
 return np.vstack([np.eye(4)[None],T.reshape(15,4,4)])
def skin(F,V,W):
 return ((W@F[:,:3].reshape(16,12)).reshape(-1,3,4)@np.column_stack([V,np.ones(len(V))])[:,:,None])[:,:,0]
def sdf(P,c,radius,shape):
 v=P-c
 if shape=='orb':return np.linalg.norm(v,axis=1)-radius
 q=v[:,[0,2]]
 if shape=='box':
  a=abs(q)-[radius*.68,radius]
  return np.linalg.norm(np.maximum(a,0),axis=1)+np.minimum(0,a.max(1))
 return np.linalg.norm(q,axis=1)-radius
def start(radius,shape):
 f=np.clip((radius-7.5)/20,0,1.3)
 a=np.array([40-33*f,73-38*f,40-13*f]*4+[-14,-3,6,2]+[31,0,-13, 8,0,-32, 4,0,-23, -10+10*f,22+radius],float)
 if shape=='orb':a[:12]=[5,20,13]*4;a[12:16]=[-5,0,0,0];a[16:]=[6,0,-5,0,0,-10,0,0,-4,12,70]
 return a
def center(a):return np.array([a[25],-5,a[26]])
def solve(radius,shape):
 a=start(radius,shape)
 ids=[np.where(label==i)[0] for i in range(16)]
 palm=ids[0];ids[0]=palm[V[palm,0]>-30]
 def residual(z):
  P=skin(fk(z),V,W)
  ds=sdf(P,center(z),radius,shape)
  nearest=np.array([ds[u].min() for u in ids])
  # Contact targets: palm, distal pads, proximal support, opposing thumb.
  return np.r_[np.minimum(ds+.45,0)*1.3,nearest[[0,3,6,9,12,15]]*2,
   min(0,P[label==15,1].mean()-P[label==6,1].mean()-21),
   nearest[[1,4,7,10,2,5,8,11]]*.7,
   (z-a)/([10,14,12]*4+[5]*4+[13]*9+[5,4]),
   (P[label==15].mean(0)-center(z)-[0,37,radius+8])/[9,5,8],
   (np.array([P[label==i].mean(0)[1] for i in [3,6,9,12]])-[28,3,-42,-20])/3]
 x=least_squares(residual,a,bounds=([-14,-6,-5]*4+[-24]*4+[-15,-30,-44,-20,-35,-58,-20,-25,-47,-26,20],
 [77,96,72]*4+[23]*4+[66,44,28,40,32,14,35,25,11,26,85]),max_nfev=38,diff_step=.0002)
 return x.x
def profile(z):
 F=fk(z)
 return dict(angles=z.tolist(),center=center(z).tolist(),matrix=F.tolist())
def build():
 bank={}
 for diameter in [15,25,35,45,55,40,29,100,32]:
  shape={100:'orb',32:'box'}.get(diameter,'round')
  z=solve(diameter/2,shape)
  P=skin(fk(z),V,W);ds=sdf(P,center(z),diameter/2,shape)
  print(diameter, center(z).round(1),z[:3].round(),np.round([ds[label==i].min() for i in [0,3,6,9,12,15]],2),P[label==15].mean(0).round())
  bank[str(diameter)]=dict(profile(z),diameter=diameter,shape=shape)
 # Reserve an opposition corridor between the thumb pad and the curled fingers.
 a=np.array(bank['15']['angles'])
 a[16]+=6
 a[18]-=4
 # The third thumb adjustment increased BVH contacts at 15 mm. Retain the second fit.
 fist=a[:25].copy()
 fist[:12]+=[9,7,0,4,4,0,9,9,1,6,6,0]
 fist[16]+=5
 fist[18]-=2
 # Precision pinch: only the two pads target the small sphere.
 seed=np.r_[[12,29,25]+[8,14,9]*3,[-10,-2,4,2],[8,0,0,0,0,-5,0,0,-7],2,55]
 seed=seed.astype(float)
 def precision(z):
  P=skin(fk(z),V,W)
  c=np.array([z[25],45,z[26]])
  ds=sdf(P,c,12.5,'orb')
  return np.r_[np.minimum(ds+.4,0),ds[label==3].min()*3,ds[label==15].min()*3,
      (P[label==3].mean(0)-c-[21,0,0])/3,(P[label==15].mean(0)-c+[21,0,0])/3,
      (z-seed)/([10]*25+[7,6])]
 z=least_squares(precision,seed,max_nfev=25).x
 bank['pinch']=dict(profile(z),center=[z[25],45,z[26]],diameter=25,shape='orb')
 for name,angles in [('relax',[0]*25),('open',[-14,-5,-3]*4+[0]*4+[0]*9),('fist',fist)]:
  bank[name]=profile(np.r_[angles,0,0])
 write(t/'bank.json',bank)
if sys.argv[3]=='solve':build();sys.exit()


# Catalog entry = family, diameter/width in mm, length, offset along Y.
catalog={'baton':['45',280,80],'sword':['32',540,195],'axe':['40',400,130],
 'hammer':['40',360,110],'spear':['25',850,200],'staff':['29',780,0],
 'shield':['35',155,0],'orb':['100',100,0]}
gear=[['',''],['sword',''],['','shield'],['axe','shield'],['staff','staff'],['hammer','orb'],['baton',''],['','spear']]
bank=json.loads((t/'bank.json').read_text())
hands={s:canonical('B',s) for s in 'rl'}
def buildpose(s,name,mix=1,other='relax'):
 M=hands[s][0]
 z=bank[name]
 a=mix*np.array(z['angles'])+(1-mix)*np.array(bank[other]['angles'])
 F=fk(a);F[:,:3,3]*=.001
 mount=np.eye(4);mount[:3,3]=np.array(z['center'])*.001
 if s=='r':mount[2,2]=-1
 return np.linalg.inv(M)@F@M,np.linalg.inv(M)@mount
def align(a,b):
 v=np.cross(a,b)
 U=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]])
 return np.eye(3)+U+U@U/(1+a@b)
def bar(key,kind,lead):
 # Align handle axes while keeping both wrist pivots fixed.
 F=[];P=[];O=[]
 for s in 'rl':
  A=mat(key,'hand_'+s);rest=hands[s][5][0]
  P.append(A@buildpose(s,catalog[kind][0])[1])
  O.append((A@rest)[:3,3])
 axis=unit(P[1][:3,3]-P[0][:3,3])
 for _ in range(10):
  F=[]
  for i in range(2):
   B=np.eye(4);v=P[i][:3,1];B[:3,:3]=align(v,axis*np.sign(axis@v))
   B[:3,3]=O[i]-B[:3,:3]@O[i];F.append(B)
  a,b=[F[i]@P[i] for i in range(2)]
  axis=unit(b[:3,3]-a[:3,3])
 grip=a.copy() if lead=='r' else b.copy()
 grip[:3,3]=(a[:3,3]+b[:3,3])/2
 if grip[0,1]<0:grip[:3,:2]*=-1
 return dict(wrist=F,mount=grip,span=np.linalg.norm(a[:3,3]-b[:3,3]),error=np.linalg.norm(np.cross(grip[:3,1],a[:3,3]-b[:3,3]))*1000)
def pack():
 profiles={}
 for s in 'rl':
  for name in bank:
   F,L=buildpose(s,name)
   profiles[s+name]=dict(local=F.tolist(),mount=L.tolist())
 two={}
 for clip in ['bar','mixed','under']:
  for i in range(25):
   k=clip+'_'+str(i)
   for kind in ['staff','spear']:
    for side in 'rl':
     result=bar(k,kind,side)
     two[k+kind+side]={n:np.asarray(v).tolist() for n,v in result.items()}
 write(t/'profiles.json',dict(poses=profiles,bar=two,items=catalog,pairs=gear))
 print('span,error',min(x['span'] for x in two.values()),max(x['span'] for x in two.values()),max(x['error'] for x in two.values()))
if sys.argv[3]=='pack':pack()


def story():
 shots={}; pages={}; movies={}; blends={}
 def shot(title='',clip='idle',i=0,k='baton',l='',s='r',view=0,p='B',mode='gpu',pose='',two='',lod=0,zoom=.245,blend=None,diameter=0,yaw=0):
  if clip=='idle' and view<3:clip='bar'
  if two:
   if two=='l':l,k=k,''
   s=two
  elif s=='l' and not l:l,k=k,''
  ids=[catalog[item][0] if item else 'relax' for item in (k,l)]
  if two:ids=[catalog[k or l][0]]*2
  if pose:ids['rl'.index(s)]=pose
  if blend:
   a,b,w=blend;key=f'{a}_{b}_{w:.3f}'
   if key not in blends:
    blends[key]={side:buildpose(side,b,w,a)[0].tolist() for side in 'rl'}
   ids['rl'.index(s)]=key
  code=str(len(shots))
  shots[code]=dict(title=title,clip=clip,i=i,kinds=[k,l],side=s,view=view,p=p,mode=mode,poses=ids,two=two,lod=lod,zoom=zoom,diameter=diameter,yaw=yaw)
  return code
 def page(n,cols,items):pages[str(n)]=[cols,items]
 title=['ладонь','тыл','сбоку']
 page(1,3,[shot(('Исходный · ' if mode=='old' else 'Новый · ')+title[v],mode=mode,view=v) for mode in ['old','gpu'] for v in range(3)])
 page(2,4,[shot(p+' · '+('пр.' if s=='r' else 'лев.')+(' · до' if md=='old' else ' · после'),p=p,mode=md,s=s,view=2,k='hammer') for p in 'ABC' for s in 'rl' for md in ['old','gpu']])
 poses=['relax','open','fist','15','35','55','45','pinch','29','35','29','29']
 labels=['Покой','Открытая','Кулак','Тонкая','Средняя','Толстая','Силовой','Точный','Опора','Щит','Сверху','Снизу']
 page(3,6,[shot(labels[j]+' · '+s.upper(),s=s,k='' if j<3 else ('shield' if j==9 else ('orb' if j==7 else 'baton')),pose=z,diameter=(25 if j==7 else int(z)) if j>=3 else 0,clip='under' if j==11 else ('bar' if j==10 else 'idle'),view=2 if j>=3 else 0) for j,z in enumerate(poses) for s in 'rl'])
 page(4,5,[shot(str(z)+' мм · '+title[v],pose=str(z),diameter=z,view=v) for v in range(3) for z in range(15,56,10)])
 for n,tools in enumerate([[('baton','Дубина'),('sword','Меч'),('spear','Копьё'),('staff','Посох')],[('hammer','Молот'),('axe','Топор'),('shield','Щит'),('orb','Шар')]],5):
  page(n,4,[shot(label+' · '+s.upper(),k=kind,s=s,view=v,zoom=.32 if v==2 else 1.95) for v in [2,3] for s in 'rl' for kind,label in tools])
 page(7,4,[shot(label+' · '+('копьё' if k=='spear' else 'посох')+' · '+s.upper(),clip,12,k,two=s,view=4,zoom=.97) for clip,label in [('bar','Верх'),('under','Низ'),('mixed','Разный')] for k in ['staff','spear'] for s in 'rl'])
 pairs=[('',''),('sword',''),('','hammer'),('axe','axe'),('hammer','baton'),('sword','shield'),('staff',''),('spear','')]
 page(8,4,[shot(label,'bar' if j>=6 else 'walk',5,k,l,two='rl'[j-6] if j>=6 else '',view=3,zoom=2.1) for j,((k,l),label) in enumerate(zip(pairs,['Пусто','Правая','Левая','Два топора','Разные','Меч и щит','Посох · R','Копьё · L']))])
 page(9,4,[shot(c+' · '+str(i),c,i,'orb' if c=='pickup' else 'hammer',view=2,zoom=.38) for c,n in [('walk',24),('run',16),('down',18),('up',18),('pickup',48),('use',30)] for i in [0,n//3,2*n//3,n]])
 page(10,3,[shot(label+' · '+c,c,8,k,mode=mode,view=2) for c,k in [('walk','axe'),('use','sword'),('bar','staff')] for mode,label in [('old','До'),('ref','Скелет'),('gpu','GPU')]])
 page(11,4,[shot('LOD'+str(j),'bar',10,'staff',two='r',view=v,zoom=.26 if v==2 else 2.1,lod=j) for v in [2,3] for j in range(4)])
 movies['13']=[]
 prev='relax'
 for z in ['open','fist','relax','15','25','35','45','55','relax']:
  for i in range(12):
   w=.5-.5*np.cos(np.pi*min(1,i/8))
   rod=z.isdigit() and (i>=8 or prev.isdigit())
   dia=int(round((int(prev) if prev.isdigit() else int(z))*(1-w)+int(z)*w)) if rod else 0
   movies['13'].append([shot('Сгибание · '+z,'use',(len(movies['13'])%31),'baton' if rod else '',view=v,blend=(prev,z,w),pose=z,diameter=dia) for v in (0,2)])
  prev=z
 movies['14']=[[shot(label+' · '+s.upper(),c,i,k,s=s,view=2 if s=='r' else 3,zoom=.36 if s=='r' else 2.1) for s in 'rl'] for c,n,k,label in [('walk',25,'sword','Меч'),('run',17,'axe','Топор'),('use',31,'hammer','Молот'),('down',19,'baton','Дубина'),('up',19,'baton','Дубина')] for i in range(n)]
 movies['15']=[[shot(c+' · '+s.upper(),c,i,k,two=s,view=v,zoom=.95 if v==4 else .29,yaw=.4*np.sin(i*.25)) for v in [4,2]] for c,k,s in [('bar','staff','r'),('mixed','spear','l'),('under','staff','l'),('bar','spear','r')] for i in range(25)]
 movies['16']=[[shot('Подъём · '+str(i),'pickup',i,'orb',view=v,zoom=2.12 if v==3 else .42,blend=('open','100',np.clip((i-12)/4,0,1))) for v in (3,2)] for i in range(49)]
 for j in [0,1,5,6,7,2,0]:
  for i in range(12):
   k,l=pairs[j]
   movies['16'].append([shot('Смена · '+str(j),'bar' if j>=6 else 'walk',i+(12 if j in [1,7] else 0),k,l,two='rl'[j-6] if j>=6 else '',view=v,zoom=2.15 if v==3 else 1.3) for v in [3,4]])
 movies['17']=[[shot(md+' · LOD'+str(level),'walk',i%24,'sword','shield',mode=md,lod=level if md=='gpu' else 0,view=3,zoom=2.05) for md in ['ref','gpu','crowd']] for level in [0,1,2,3,2,1,0] for i in range(16)]
 write(t/'shots.json',dict(shots=shots,pages=pages,movies=movies,blends=blends))
 print(len(shots))
if sys.argv[3]=='story':story()
