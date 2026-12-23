"""Offline third candidate. Optimize one welded shell in mm; preserve the wrist cut."""
from reference04611 import *
from scipy.optimize import minimize
from scipy.sparse import csr_matrix
from trimesh.triangles import closest_point
_,ids,ix=np.unique(V.round(4),axis=0,return_index=True,return_inverse=True)
ix=ix.flatten()
X=V[ids];T=ix[I];n=len(X)
edge,num=np.unique(np.sort(np.vstack([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]),axis=1),axis=0,return_counts=True)
i,j=edge.T
a,b,c=T.T
fixed=np.unique(edge[num==1])
links=csr_matrix((np.ones(len(i)),(i,j)),shape=(n,n))
links=links+links.T+csr_matrix(np.eye(n))
near=(links@links).toarray()>0
def dot(x,y):return np.einsum('ij,ij->i',x,y)
def normals(P):return np.cross(P[b]-P[a],P[c]-P[a])
def vol(P):return dot(normals(P),P[a]).sum()/6
N0=normals(X);area=norm(N0);v0=vol(X)
length=norm(X[i]-X[j])
def scatter(indices,x):
 return np.stack([np.bincount(indices,weights=u,minlength=n) for u in x.T],1)
def constraints(P):
 # Project non-adjacent point-to-face and edge-to-edge pairs onto local separating planes.
 cen=P[T].mean(1)
 ds=cKDTree(cen).sparse_distance_matrix(cKDTree(P),11,output_type='ndarray')
 l,h=ds['i'],ds['j']
 ok=~near[h[:,None],T[l]].any(1)
 h=h[ok];face=T[l[ok]]
 tri=P[face];p=P[h]
 v=closest_point(tri,p)
 u=tri[:,1]-tri[:,0];w=tri[:,2]-tri[:,0];cross=np.cross(u,w)
 coeff=cross/np.maximum(dot(cross,cross)[:,None],1.e-12)
 c1=dot(np.cross(v-tri[:,0],w),coeff);c2=dot(np.cross(u,v-tri[:,0]),coeff)
 targets=np.column_stack([h,face])
 weights=np.column_stack([np.ones(len(h)),c1+c2-1,-c1,-c2])
 em=P[edge].mean(1)
 l,h=cKDTree(em).query_pairs(10,output_type='ndarray').T
 ok=~(near[i[l],i[h]]|near[i[l],j[h]]|near[j[l],i[h]]|near[j[l],j[h]])
 l,h=l[ok],h[ok]
 u=P[j[l]]-P[i[l]];w=P[j[h]]-P[i[h]];v=P[i[h]]-P[i[l]]
 cross=np.cross(u,w);coeff=cross/np.maximum(dot(cross,cross)[:,None],1.e-12)
 t1=dot(np.cross(v,w),coeff);t2=dot(np.cross(v,u),coeff)
 ok=(t1>0)&(t1<1)&(t2>0)&(t2<1)
 targets=np.vstack([targets,np.column_stack([edge[l],edge[h]])[ok]])
 weights=np.vstack([weights,np.column_stack([1-t1,t1,t2-1,-t2])[ok]])
 delta=(P[targets]*weights[:,:,None]).sum(1)
 d=norm(delta)
 select=(d<5)&(d>1.e-7)
 return targets[select],weights[select],delta[select]/d[select,None]
def solve(prev,F,u):
 goal=skin(F,X,W[ids])
 # Bring distal surfaces together, accommodating the shorter fifth finger.
 for index,y in zip(order[:4],[21.,2.,-16.,-32.5]):
  mask=W[ids,index+1:index+3].sum(1)
  goal[:,1]+=(y-goal[L[ids]==index+2,1].mean())*mask*smooth(u)
 goal[:,2]-=W[ids,15]*7*smooth(u)
 goal[:,0]+=W[ids,15]*6*smooth(u)
 goal[:,1]-=W[ids,15]*6*smooth(u)
 goal[fixed]=X[fixed]
 Q=W[ids]@F[:,:3,:3].reshape(16,9)
 Q=Q[T].mean(1).reshape(-1,3,3)
 guide=(Q@N0[:,:,None])[:,:,0]
 guide/=norm(guide)[:,None]
 scale=np.maximum(1,area)
 model=prev.copy()
 # Re-linearize the moving contact manifold within this solve.
 for step in range(3):
  target,w,axis=constraints(model)
  def loss(y):
   P=y.reshape(-1,3)
   g=P-goal
   energy=(g*g).sum()*.5
   vec=P[i]-P[j]
   le=norm(vec)+1.e-9
   change=le-length
   # Smooth quadratic outside comfort range.
   excess=np.maximum(0,le-length*1.65)+np.minimum(0,le-length*.64)
   energy+=.8*change@change+6*excess@excess
   dg=vec*((1.6*change+12*excess)/le)[:,None]
   g+=scatter(i,dg)-scatter(j,dg)
   cross=normals(P)
   proj=dot(cross,guide)
   flip=np.minimum(0,proj-.37*area)
   energy+=(4*flip**2/scale).sum()
   delta=cross-guide*area[:,None]
   energy+=.11*(dot(delta,delta)/scale).sum()
   h=(guide*(8*flip)[:,None]+.22*delta)/scale[:,None]
   dv=vol(P)-v0
   energy+=.000028*dv**2
   # For free vertices dV = sum of incident oriented normals / 6.
   g+=(scatter(a,cross)+scatter(b,cross)+scatter(c,cross))*(.000056*dv/6)
   gb=np.cross(P[c]-P[a],h);gc=np.cross(h,P[b]-P[a])
   g+=scatter(a,-gb-gc)+scatter(b,gb)+scatter(c,gc)
   dist=dot((P[target]*w[:,:,None]).sum(1),axis)
   violation=np.minimum(0,dist-.57)
   energy+=32*(violation@violation)
   g+=scatter(target.ravel(),((64*violation[:,None]*axis)[:,None,:]*w[:,:,None]).reshape(-1,3))
   g[fixed]=0
   return energy,g.ravel()
  model=minimize(loss,model.ravel(),jac=True,method='L-BFGS-B',options=dict(maxiter=45,ftol=1.e-10)).x.reshape(-1,3)
 return model
def run():
 matrices=generate(3);P=X.copy();seq=[]
 for i,F in enumerate(matrices):
  P=solve(P,F,i/40)
  seq.append(P[ix])
  if i%10==0:print(i,vol(P)/v0,gaps(P[ix]),flush=True)
 np.savez(t/'v3.npz',positions=seq,matrices=matrices,rest=V,labels=L,faces=I)
if __name__=='__main__':run()
