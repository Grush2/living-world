"""Replay exactly the same calibration and three locked bases in a disposable directory."""
from transfer_a5 import *
import transfer_a5 as mod
from tempfile import TemporaryDirectory
with TemporaryDirectory(dir=out/'intermediate') as folder:
 mod.t=Path(folder)
 shutil.copyfile(t/'snow.json',mod.t/'snow.json')
 mod.closedfit=fit(False);mod.gripfit=fit(True);control()
 mod.anchors=[np.load(mod.t/('C'+m+'.npz'))['directions'][i] for m,i in [('open',-1),('fist',-1),('grip',-1)]]
 apply('E1',generate('E1'))
 for k in ['E2','E3']:adapt(k)
 checks={}
 for file in mod.t.glob('*.npz'):
  with np.load(file) as a,np.load(t/file.name) as b:
   checks[file.name]=a.files==b.files and all(np.array_equal(a[k],b[k]) for k in a.files)
 (t/'repeat.json').write_text(json.dumps(checks))
 assert all(checks.values()) and len(checks)==23
 print('Repeat',len(checks))
