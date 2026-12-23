"""Stage A. Shared rest mesh, B/right only. Usage: python reference04611.py <004.5> <004.6.1> <iteration> <stage_a>."""
import sys, json, hashlib, struct
from pathlib import Path
import numpy as np
from scipy.spatial import cKDTree, ConvexHull
from scipy.spatial.transform import Rotation
from scipy.optimize import least_squares
from hands0461 import hands, glb, skin, bank, fk, mat, write, unit, r
out=Path(sys.argv[4])
t=out/'technical'
M,J,V,W,N,R,keep=hands['r']
g,get=glb('B')
a=g['meshes'][3]['primitives'][0]
I=get(a['indices']).reshape(-1,3)
I=(keep.cumsum()-1)[I[keep[I].all(1)]]
E=np.unique(np.sort(np.concatenate([I[:,[0,1]],I[:,[1,2]],I[:,[2,0]]]),axis=1),axis=0)
norm=lambda x:np.linalg.norm(x,axis=-1)
D=norm(V[E[:,1]]-V[E[:,0]])
L=W.argmax(1)
order=[1,4,10,7,13]
groups=[np.where((L>=j)&(L<=j+2))[0] for j in order]
pad=[np.where(L==i+2)[0] for i in order]
sha=lambda b:hashlib.sha256(b).hexdigest()
def rot(a):return Rotation.from_rotvec(np.deg2rad(a)).as_matrix()
def old(u):
 return fk(np.array(bank['fist']['angles'])*u)
def smooth(u):return u*u*(3-2*u)
def parameters(u):
 # Additional flexion relative to the already bent bind pose. MCP starts later.
 m,p,d=smooth(u**1.18),smooth(u**.86),smooth(u**.99)
 f=np.array([[4+44*m,11+65*p,6+41*d],[5+45*m,13+63*p,7+39*d],
 [8+43*m,15+58*p,8+38*d],[7+44*m,14+62*p,8+38*d]])
 return np.r_[f.ravel(),[-17-11*m,-5+4*m,8+10*m,4+4*m],np.array([6,1,-4,1,1,-4,1,1,-6])+smooth(u**1.4)*np.array([23,6,6,0,3,-12,1,0,-15])]
def pose(z):
 B=rot(np.stack([z[:12]*0,-z[:12],z[:12]*0],1)).reshape(4,3,3,3)
 # The yaw correction acts before curl; it is not the Z coordinate of a compound rotation.
 B[:,0]=B[:,0]@Rotation.from_euler('z',z[12:16,None],degrees=True).as_matrix()
 B=np.concatenate((B,rot(z[16:25].reshape(3,3))[None]))
 j=J[1:].reshape(5,3,3)
 T=np.tile(np.eye(4),(5,3,1,1))
 T[:,:,:3,:3]=B
 T[:,:,:3,3]=j-(B@j[:,:,:,None])[...,0]
 for i in [1,2]:T[:,i]=T[:,i-1]@T[:,i]
 return np.vstack([np.eye(4)[None],T.reshape(15,4,4)])
def joints(F):return (F[:,:3,:3]@J[:,:,None])[:,:,0]+F[:,:3,3]
def gaps(P):
 return np.array([cKDTree(P[b]).query(P[a])[0].min() for a,b in zip(pad,pad[1:4])])
def info(F):
 P=skin(F,V,W)
 print('pads',np.array([P[x].mean(0) for x in pad]).round().astype(int).tolist(),'gaps',gaps(P).round(1),'stretch',(norm(P[E[:,1]]-P[E[:,0]])[D>1]/D[D>1]).max().round(2))

def generate(which):
 us=np.linspace(0,1,41)
 seq=np.array([old(u) if which==0 else pose(parameters(u)) if which==1 else advanced(u,which) for u in us])
 return seq
def save(which):
 seq=generate(which)
 P=np.array([skin(f,V,W) for f in seq])
 np.savez(t/f'v{which}.npz',positions=P,matrices=seq,rest=V,labels=L,faces=I)
 for i in [0,20,40]:info(seq[i])

# Resolve each phalanx in its own flexion plane. Preserve all bone lengths.
def framebasis(u):
 lateral=np.cross(np.array([0.,0.,1.]),u)
 lateral/=norm(lateral)[:,None]
 return np.stack((u,lateral,np.cross(u,lateral)),2)
axes=(M[:3,:3]@R[1:13,:3,1].T).T
anatomical=framebasis(axes)
def angles(u):
 m,p,b=smooth(u**1.16),smooth(u**.84),smooth(u**.98)
 return np.array([[23+49*m,22+60*p,10+38*b],[26+47*m,24+58*p,12+36*b],[32+43*m,30+48*p,15+33*b],[29+46*m,27+54*p,13+35*b]])
def advanced(u,which):
 # Absolute segment directions in the palm plane. The lateral component is
 # independent of flexion; applying a single global bend leaves the rest fan intact.
 phi=np.deg2rad(angles(u).cumsum(1).ravel())
 near=np.array([[-.10,-.035,-.03],[.06,.02,.02],[.13,.08,.04],[.08,.04,.01]])
 if which==3:
  near=np.array([[-.16,-.05,-.055],[.045,.012,.008],[.24,.14,.08],[.14,.095,.028]])
 spread=np.array([[.09,.04,.04],[.02,.01,.01],[-.045,-.02,-.02],[-.015,-.01,-.01]])
 y=(near*smooth(u)+spread*(1-smooth(u))).ravel()
 length=np.sqrt(1-y*y)
 aim=np.stack((np.cos(phi)*length,y,np.sin(phi)*length),1)
 side=np.stack((-y*np.cos(phi),length,-y*np.sin(phi)),1)
 A=np.stack((aim,side,np.cross(aim,side)),2)@anatomical.transpose(0,2,1)
 B=np.tile(np.eye(4),(16,1,1))
 for i in range(1,13):
  parent=B[i-1] if i%3!=1 else B[0]
  B[i,:3,:3]=A[i-1]
  B[i,:3,3]=(parent[:3,:3]-A[i-1])@J[i]+parent[:3,3]
 a=parameters(u)
 a[16:]=np.array([6,0,-6,2,0,-7,0,1,-5])+smooth(u**1.35)*np.array([31,0,5,0,0,-6,0,0,-10])
 if which==3:
  # Carry the thumb out around the knuckles before adduction.
  a[16:]=np.array([6,0,-6,2,0,-7,0,1,-5])+smooth(u**1.65)*np.array([22,0,10,3,-7,-13,0,5,-36])
  a[16]+=7*np.sin(np.pi*u)**2
 B[13:]=pose(a)[13:]
 return B

if __name__=='__main__':save(int(sys.argv[3]))
