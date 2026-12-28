"""MRTK static joint directions -> palm space -> target-local bind transforms (mm)."""
from anatomy_a2 import *
import shutil
base=out.parent/'stage_a2'
src=out/'archive'
data=dict(np.load(src/'Afist.npz'))
p,j,w,f=[data[k] for k in ('rest','centers','weights','faces')]
ids=np.array([[8,9,10,11],[13,14,15,16],[23,24,25,26],[18,19,20,21],[3,4,5,6]])
def source(tag):
 raw=json.loads((out/'archive'/(tag+'.json')).read_text())['items']
 q=np.array([[item['pose']['position'][a] for a in 'xyz'] for item in raw])*1000
 y=unit(q[8]-q[23]);z=unit(np.cross(q[13]-q[1],y))
 return (q-q[13])@np.array([unit(np.cross(y,z)),y,z]).T,[x['joint'] for x in raw]
flat,names=source('Flat')
grab,_=source('Grab')
directions=lambda q:safe(np.diff(q[ids],axis=1))
def pitch(v):return np.degrees(np.arctan2(v[...,2],v[...,0]))
def aim(phi,y):
 u=np.radians(phi);a=np.sqrt(1-y*y)
 return np.stack([np.cos(u)*a,y,np.sin(u)*a],-1)
def local(v):
 # Reproject the palm transverse vector instead of inheriting the source's bone roll.
 side=safe(np.array([0,1,0])-v*v[:,1,None])
 return np.stack([v,side,np.cross(v,side)],2)
def align(x,y):
 v=np.cross(x,y);q=np.c_[v,1+(x*y).sum(1)]
 return Rotation.from_quat(q).as_matrix()
def bind(j):
 thumb=safe(np.diff(j[13:],axis=0))
 return np.vstack([dirs(j),thumb,thumb[-1]])
def ref(tag,u,grip):
 raw=directions(grab)
 curl=smooth(u)
 stage=smooth(np.clip((u-.09)/.91,0.,1.))
 relaxed=np.array([[16,15,8],[21,18,9],[31,24,12],[26,21,11]])
 preferred=raw[:4,:,1]
 fan=directions(flat)[:4,:,1]*.62
 flex=np.diff(np.c_[np.zeros(4),np.unwrap(pitch(raw[:4]),axis=1,period=360)],axis=1)
 if grip:
  flex=.35*flex+.65*np.array([[51,66,34],[54,70,37],[59,73,40],[56,71,39]])
  preferred*=.52
  if tag!='T':
   # Grip calibration from the target hand's 35-mm contact study, in palm coordinates.
   flex=.18*flex+.82*np.array([[26,49,32],[25,64,39],[37,33,23],[33,54,30]])
   preferred=.2*preferred+.8*np.array([[-.16,.12,.19],[-.04,.07,.07],[.13,.05,-.08],[.09,0,-.08]])
 elif tag!='T':
  # The source grab is not a tight fist. Increase knuckle flexion and keep
  # distal axes approximately parallel instead of crossing the next digit.
  flex=.32*flex+.68*np.array([[77,88,48],[78,88,49],[78,86,48],[78,87,49]])
  preferred=.17*preferred+.83*np.array([[-.16,-.05,-.055],[.045,.012,.008],[.24,.14,.08],[.14,.095,.028]])
 if tag=='X':
  # Alternative manually reconstructed arc. Hahn 1995 ratio for index only.
  flex=np.array([[68,76,76*.76],[70,78,52],[68,76,48],[70,79,51]]) if not grip else np.array([[26,49,32],[30,67,44],[39,28,17],[37,53,33]])
  preferred=np.array([[-.103,-.042,-.015],[.027,.023,.02],[.2,.12,.06],[.093,.025,.022]]) if not grip else np.array([[-.16,.11,.21],[-.045,.14,.18],[.12,.025,-.09],[.04,-.045,-.1]])
 alpha=np.array([stage,curl,smooth(u**1.06)])
 if tag=='X':alpha=np.array([smooth(u**1.18),smooth(u**.93),smooth(u**.93)])
 q=aim((relaxed+(flex-relaxed)*alpha).cumsum(1),fan+(preferred-fan)*curl)
 thumb=raw[4]
 start=safe(.65*bind(j)[12:]+.35*directions(flat)[4])
 if tag!='T':
  thumb=safe(.4*thumb+.6*safe(np.array([[.25,.65,.76],[.71,.12,.69],[.63,-.74,.22]])))
 if grip:thumb=safe(.45*thumb+.55*safe(np.array([[.24,.65,.75],[.79,.27,.54],[.9,-.35,.2]])))
 if tag!='T':
  thumb=safe(np.array([[.23,.47,.86],[.67,.27,.68],[.82,-.06,.53]]) if grip else np.array([[.19,.47,.88],[.67,.18,.72],[.72,-.55,.31]]))
 if tag=='X':
  thumb=safe(np.array([[.26,.46,.85],[.74,.27,.62],[.81,.06,.59]]) if grip else np.array([[.14,.42,.9],[.6,.19,.78],[.83,-.5,.32]]))
 a=smooth(u**1.45)
 thumb=safe((1-a)*start+a*thumb+np.sin(np.pi*u)**2*np.array([-.13,0,.14]))
 return np.vstack([q.reshape(12,3),thumb])
def palette(v,centers):
 rest=bind(centers)
 return chain(centers,np.concatenate([local(v[:12])@local(rest[:12]).transpose(0,2,1),align(rest[12:],v[12:])]))
def motion(tag,u,grip):
 return ref(tag,smooth(min(1,u/.92)) if grip else u,grip)
def rod_offset(u):
 return np.array([0.,0.,60*(1-smooth(min(1.,u/.57)))])
def create(tag):
 weights=w.copy()
 if tag!='T':
  # Wider falloff on volar side of PIP folds, no extra influences.
  for h in range(1,13):
   parent=h-1 if h%3!=1 else 0
   u=bind(j)[h-1]
   dist=(p-j[h])@u
   mass=w[:,h]+w[:,parent]
   region=(mass>.94)&(w[:,h]>.0001)&(w[:,parent]>.0001)&(norm(p-j[h])<16)
   width=19+np.clip((p-j[h])[:,2],0,9)
   share=smooth(np.clip(.5+dist/width,0,1))
   pair=weights[:,h]+weights[:,parent]
   weights[region,h]=pair[region]*share[region]
   weights[region,parent]=pair[region]-weights[region,h]
  weights[p[:,0]<-86]=np.eye(16)[0]
 for mode in ['fist','grip']:
  grip=mode=='grip'
  us=np.linspace(0,1,81)
  vs=np.array([motion(tag,u,grip) for u in us])
  seq=np.array([palette(v,j) for v in vs])
  pos=np.array([skin(b,p,weights) for b in seq])
  opened=skin(palette(directions(flat).reshape(15,3),j),p,weights)
  arrays=dict(rest=p,faces=f,labels=weights.argmax(1),weights=weights,centers=j,positions=pos,matrices=seq,opened=opened,directions=vs)
  path=t/(tag+mode+'.npz')
  if sys.argv[3]=='repeat':
   prevdata=np.load(path)
   assert all(np.array_equal(prevdata[k],v) for k,v in arrays.items())
  else:np.savez(path,**arrays)
  print(tag,mode,'tips',np.array([pos[-1,ix].mean(0) for ix in pad]).round(1).tolist(),'gaps',gaps(pos[-1]).round(1))
if __name__=='__main__':
 for tag in sys.argv[5:]:create(tag)
 if sys.argv[3]!='repeat':np.savez(t/'rod.npz',v=rv,f=rf,offset=np.array([rod_offset(u) for u in np.linspace(0,1,81)]))
