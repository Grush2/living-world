from anatomy_a2 import *
for tag in ['old','A','B','C']:
 z=np.load(t/(tag+'fist.npz'))
 w=z['weights'];ids=np.argsort(-w)[:,:4]
 seq=z['matrices']
 if len(seq)==41:
  seq=np.array([seq[i//2] if i%2==0 else old(i/80) for i in range(81)])
 raw=b''.join(x.astype(dtype).tobytes() for x,dtype in [(np.array([len(w),z['faces'].size]),'<i4'),(z['rest'],'<f4'),(z['faces'],'<i4'),(ids,'<i4'),(np.take_along_axis(w,ids,axis=1),'<f4'),(seq[:,:,:3],'<f4')])
 path=t/(tag+'.bin')
 if sys.argv[3]=='repeat':assert raw==path.read_bytes()
 else:path.write_bytes(raw)
