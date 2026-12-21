"""Independent checks on persisted results, no rebuild or test threshold changes."""
import json,sys,math,hashlib,collections,statistics
from pathlib import Path
root=Path(sys.argv[1])
def read(k):
    return json.loads((root/(k+'.json')).read_text())
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
frames=read('motion')['frames']
reg=read('registry')
checks={}
details={}
def test(k,ok):
    assert k not in checks
    checks[k]=bool(ok)
def diff(a,b):
    return max(abs(x-y) for n in a for u,v in zip(a[n],b[n]) for x,y in zip(u,v))
def pose(k):
    return frames[k]['transforms']
bones=read('contract')['bones']
test('binding',reg['skeleton']==hashlib.sha256(json.dumps(bones,sort_keys=True).encode()).hexdigest())
clips=reg['clips']
test('ids',len({v['id'] for v in clips.values()})==len(clips))
for k,v in clips.items():
    keys=v['keys']
    test(k+' duration',abs(v['duration']*reg['fps']+1-len(keys))<1e-6)
    test(k+' contract',all(set(pose(key))==set(bones) and all(math.isfinite(x) for m in pose(key).values() for row in m for x in row) for key in keys))
    test(k+' events',all(0<=i<len(keys) for i,event in v['events']))
    if v['loop']:
        test(k+' loop',diff(pose(keys[0]),pose(keys[-1]))<1e-5)
    for dst in v['exits']:
        bridge=clips.get(k+'To'+dst)
        if bridge:
            test(k+' depart '+dst,diff(pose(keys[-9]),pose(bridge['keys'][0]))<1e-5)
        else:
            test(k+' arrive '+dst,diff(pose(keys[-1]),pose(clips[dst]['keys'][0]))<1e-5)
for p in 'ABC':
    data=read(p)
    old=json.loads((root.parent.parent/'MPFB-003.5-universal-continuous'/(p+'.json')).read_text())
    failures=collections.Counter(k.split()[1] for k,v in data['checks'].items() if not v)
    details[p]=dict(total=len(data['checks']),failed=failures,passed=sum(data['checks'].values()))
    feet=data['models'][p+'loose']['body']
    for k in ['walk','run']:
        v=clips[k]
        drift=[]
        ground=[]
        for i,key in enumerate(v['keys']):
            for j,s in enumerate('lr'):
                phase=(i/(len(v['keys'])-1)+j*.5)%1
                if phase>(.375 if k=='run' else .54):
                    continue
                foot=pose(key)['foot_'+s][3]
                ground.append(abs(feet[key]['ground'][j]))
                drift.append(abs(foot[2]+phase*v['stride']-(.265 if k=='run' else .225)))
        details[p][k]=dict(ground_m=max(ground),slip_m=max(drift))
        test(p+k+' ground',max(ground)<.001)
        test(p+k+' slip',max(drift)<.001)
    test(p+' bridge ground',min(min(m['ground']) for key,m in feet.items() if 'To' in key)>=-.001)
    for id_,row in data['models'].items():
        prior=old['models'][id_]
        test(id_+' unchanged',prior['sha']==row['sha'])
        overlap=set(prior['frames'])&set(row['frames'])
        test(id_+' historical',len(overlap)>=16 and all(prior['frames'][key]==row['frames'][key] for key in overlap))
        test(id_+' mesh',sha(root/'godot'/(id_+'.glb'))==row['sha'] and row['bones']==53)
        if 'samples' in row:
            test(id_+' vat',all(key in row['samples'] for clip in clips.values() for key in clip['keys']) and (root/(id_+'.bin')).stat().st_size==25600*len(row['samples']))
for f in list((root/'repeat/godot').glob('*.glb'))+list((root/'repeat').glob('*.bin'))+[root/'repeat/registry.json',root/'repeat/motion.json']:
    test('repeat '+f.name,sha(f)==sha(root/f.relative_to(root/'repeat')))
test('repeat diagnostics',read('B')['checks']==read('repeat/B')['checks'])
play=read('play')
test('hand aux',play['secondary_m']<.001)
test('Godot',play['max_m']<.001 and play['max_angle']<.002 and play['bones']==53*15*sum(len(c['keys']) for c in clips.values()))
for rate,n in read('sync').items():
    test('speed '+rate,n==48)
for k,v in read('videos').items():
    test(k,len(v['order'])==v['frames'] and v['frames']>1)
cost={}
for k,v in read('cost').items():
    wall,submit,cpu,gpu=map(statistics.mean,zip(*v['samples']))
    cost[k]=[round(x,2) for x in (1000/wall,wall,submit,cpu,gpu,v['static']/2**20,v['gpu']/2**20)]
out=dict(details=details,checks=checks,cost=cost)
(root/'verification.json').write_text(json.dumps(out,indent=2))
print(details,len(checks),sum(checks.values()),[k for k,v in checks.items() if not v])
print(len(cost),{k:v for k,v in cost.items() if k.startswith('phase')})
