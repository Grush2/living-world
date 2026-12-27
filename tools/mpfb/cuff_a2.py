"""Temporary transition strip for the full-body B preview, separate from the hand tests."""
import numpy as np
def ring(p,f):
 ids,inv=np.unique(p.round(4),axis=0,return_inverse=True)
 inv=inv.ravel();idx=np.unique(inv,return_index=True)[1]
 ff=inv[f];e=np.concatenate([ff[:,[0,1]],ff[:,[1,2]],ff[:,[2,0]]])
 e,count=np.unique(np.sort(e,axis=1),axis=0,return_counts=True)
 e=e[count==1]
 loop=[int(e[0,0])]
 while len(loop)<len(e):
  k=loop[-1]
  loop.append(next(int(i) for i in e[(e==k).any(1)].ravel() if i not in loop))
 q=idx[loop]
 v=p[q][:,1:]-p[q,1:].mean(0)
 if (v[:,0]*np.roll(v[:,1],-1)-v[:,1]*np.roll(v[:,0],-1)).sum()<0:q=q[::-1]
 return q
def bridge(V,I,p,f):
 a=ring(V,I)
 keep=f[(p[f,0]>-80).all(1)]
 b=ring(p,keep)
 b=np.roll(b,-np.argmin(np.linalg.norm(p[b,1:]-V[a[0],1:],axis=1)))+len(V)
 def arc(q):
  length=np.linalg.norm(q-np.roll(q,-1,axis=0),axis=1)
  return np.r_[length.cumsum()/length.sum(),2]
 u=arc(V[a]);v=arc(p[b-len(V)])
 i=j=0;faces=[]
 while i<len(a) or j<len(b):
  x=a[i%len(a)];y=b[j%len(b)]
  if u[i]<v[j]:
   i+=1;faces.append([x,a[i%len(a)],y])
  else:
   j+=1;faces.append([x,b[j%len(b)],y])
 return keep,np.array(faces)
