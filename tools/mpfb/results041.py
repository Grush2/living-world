"""Aggregate immutable reference and candidate rows. Keep strict failures separately."""
from pathlib import Path
import collections,json,sys

def read(f):
    return json.loads(f.read_text())

root=Path(sys.argv[1])
old=root.parent/'MPFB-004/v3'
new=root/'v3'
base=read(old/'registry.json')['clips']
sets={'loose':{'Wrap','Cord'},'fitted':{'Wrap','Cord','Vest'},'cloak':{'Wrap','Cord','cloak'},
      'skirt':{'skirt'},'tunic':{'Vest','tunic'}}
summary={}
checks={}

def record(k,v):
    assert k not in checks
    checks[k]=bool(v)

def stats(rows):
    return dict(n=len(rows),hits=sum(bool(r) for r in rows),pairs=sum(m[0] for r in rows for m in r.values()),
                peak=max((m[1] for r in rows for m in r.values()),default=0))

for tag,folder in [('before',root/'baseline'),('after',new)]:
    by=collections.defaultdict(list)
    for p in 'ABC':
        full=read(folder/(p+'.contacts.json'))
        mid=read(folder/(p+'.mid.json'))['rows']
        record(tag+p+' digit weights',len(full['weights'])==32 and min(full['weights'].values())>0)
        for k,spec in base.items():
            for i,key in enumerate(spec['keys']):
                row=full['rows'][key]
                by['all'].append(row)
                by[p].append(row)
                by[k].append(row)
                if tag=='after':
                    record(p+' '+key+' triangles',not row)
                for outfit,names in sets.items():
                    by['set_'+outfit].append({n:m for n,m in row.items() if n.split('/')[1] in names|{'legs','torso'}})
                if i<len(spec['keys'])-1:
                    by['mid'].append(mid[key])
                    by['duration_'+k].extend([row,mid[key]])
                    if tag=='after':
                        record(p+' '+key+' half',not mid[key])
    summary[tag]={k:stats(rows) for k,rows in by.items()}
    solid=read(folder/'solid.json')
    for action in ['use','pickup','bar','demo_thin','demo_thick','demo_box','demo_orb']:
        rows={k:v for k,v in solid.items() if k[1:].startswith(action)}
        if not rows:continue
        summary[tag]['object_'+action]=dict(n=len(rows),peak=max(v['depth'] for v in rows.values()),
            strict=sum(v['depth']>0 for v in rows.values()),over1=sum(v['depth']>1 for v in rows.values()))
        if tag=='after':
            for key,v in rows.items():
                record('solid '+key,v['depth']==0)
    if tag=='after':
        for p in 'ABC':
            for i in [16,32]:
                record('ground '+p+str(i),abs(solid[p+'pickup_'+str(i)+'r']['center'][1]+.009-.032)<.001)
            record('floor '+p,min(v['floor'] for k,v in solid.items() if k.startswith(p+'pickup'))>=0)
before={};after={}
for p in 'ABC':
    a=read(old/(p+'.json'))
    b=read(new/(p+'.json'))
    before.update(a['checks'])
    after.update(b['checks'])
    for n,m in b['models'].items():
        if 'samples' not in m:continue
        src=(old/(n+'.bin')).read_bytes()
        dst=(new/(n+'.bin')).read_bytes()
        for key in m['reused']:
            start=a['models'][n]['samples'][key]*25600
            end=m['samples'][key]*25600
            record('reuse '+n+key,src[start:start+25600]==dst[end:end+25600])
reg=read(new/'registry.json')['clips']
frames=read(new/'motion.json')['frames']
for side in 'lr':
    seen=set()
    for name in ['relaxed','fist','power_grip','precision_grip','open_palm','spherical_grip']:
        t=frames[reg['demo_'+name]['keys'][0]]['transforms']
        digits=[v for n,v in t.items() if n.startswith(('index','middle','ring','pinky','thumb')) and n.endswith('_'+side)]
        record(side+name,len(digits)==15 and json.dumps(digits) not in seen)
        seen.add(json.dumps(digits))
summary.update(regressions=[k for k in before if before[k] and not after[k]],
               retained=[k for k in before if not before[k] and not after[k]],
               recovered=[k for k in before if not before[k] and after[k]],
               new_failures=[k for k in after if k not in before and not after[k]],checks=checks)
(new/'comparison.json').write_text(json.dumps(summary,indent=2))
print('checks',sum(checks.values()),len(checks))
for key in ('retained','recovered','regressions','new_failures'):
    print(key,len(summary[key]),collections.Counter(k.split()[1] for k in summary[key]))
for name in ['before','after']:
    print(name,summary[name]['all'],summary[name]['mid'])
