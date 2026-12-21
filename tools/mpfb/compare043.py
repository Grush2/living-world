"""Aggregate immutable strict rows without counting new successes as recoveries."""
import sys,json,collections,statistics,math
from pathlib import Path
r=Path(sys.argv[-1])
old=r.parent.parent/'ART-PIPE-004.2/verified'
def read(d,k):
    return json.loads((d/(k+'.json')).read_text())
def delta(a,b):
    assert set(a)<=set(b)
    return dict(control=[sum(a.values()),len(a)],common=[sum(b[k] for k in a),len(a)],
        added=[sum(b[k] for k in b.keys()-a.keys()),len(b)-len(a)],
        recovered=sorted(k for k in a if not a[k] and b[k]),lost=sorted(k for k in a if a[k] and not b[k]))
out={'models':{},'independent':{},'grips':{},'bench':{},'transitions':{}}
for p in 'ABC':
    a,b=(read(d,p) for d in [old,r])
    for name in b['models']:
        def select(item):return {k:v for k,v in item['checks'].items() if k.startswith(name+' ')}
        out['models'][name]=delta(select(a),select(b))
    for label in ('cross08','armsR12','swing03','raise120','elbow','walk_6','run_2','pickup_16','demo_fist0'):
        out['independent'][p+label]=[x['models'][p+'loose']['body'][label]['peak'] for x in (a,b)]
    for name,row in b['models'].items():
        if 'samples' not in row:continue
        from struct import iter_unpack
        raw=(r/(name+'.bin')).read_bytes()
        def points(k):
            i=row['samples'][k]*25600
            return list(iter_unpack('<eee10x',raw[i:i+25600]))
        def error(x,y):return max(map(math.dist,points(x),points(y)))
        out['transitions'][name]={u+v:[error(u+'_'+str(n-8),u+'To'+v+'0'),error(u+'To'+v+'8',v+'_0')]
            for u,v,n in [('walk','run',24),('run','walk',16),('walk','idle',24),('idle','walk',60)]}
for mode in ('solid','solid_mid'):
    data=read(r,mode)
    for k in ('demo_thin','demo_medium','demo_thick','demo_check32','demo_check42','demo_box','demo_orb','mixed','under','bar','pickup','use','carry'):
        selected=[v for name,v in data.items() if name[1:].startswith(k)]
        if selected:out['grips'][mode+k]=[len(selected),sum(v['depth']==0 for v in selected),max(v['depth'] for v in selected)]
for name,record in read(r,'cost').items():
    wall,cpu_submit,cpu,gpu=zip(*record['samples'])
    def percentile(t):return sorted(wall)[math.ceil(len(wall)*t)-1]
    out['bench'][name]=[round(v,3) for v in (statistics.mean(wall),statistics.median(wall),percentile(.95),percentile(.99),statistics.mean(cpu_submit),statistics.mean(cpu),statistics.mean(gpu),record['static']/2**20,record['gpu']/2**20,record['calls'])]
out['audit']={k:[sum(v.values()),len(v)] for k,v in read(r,'stability')['checks'].items()}
out['sizes']={d.parent.name:[sum(f.stat().st_size for f in (d/'godot').glob('*.glb')),(d/'godot/Library.glb').stat().st_size,sum(f.stat().st_size for f in d.glob('*.bin'))] for d in (old,r)}
(r/'comparison043.json').write_text(json.dumps(out,indent=2))
