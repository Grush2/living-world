"""Final offline gate. Compare by check name, preserve all failures."""
from pathlib import Path
import math,json,sys,collections
from mathutils import Matrix,Vector
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
from contacts041 import read,interpolate

r=Path(sys.argv[-1])
old=r.parent.parent/'ART-PIPE-004.1/full'
base=r.parent.parent/'MPFB-004/v3'
reg=read(r/'registry.json')['clips']
bones=read(r/'contract.json')['bones']
motion=read(r/'motion.json')['frames']
rows={}
def group(name,k,ok):
    assert k not in rows.setdefault(name,{})
    rows[name][k]=bool(ok)
def checks(root):
    return {k:v for p in 'ABC' for k,v in read(root/(p+'.json'))['checks'].items()}
a,b,c=map(checks,(base,old,r))
common={x:sum(table[k] for k in a) for x,table in zip(['004','041','042'],[a,b,c])}
delta={k:('lost' if b[k] else 'recovered') for k in b if c[k]!=b[k]}
prior={k:c[k] for k in a if a[k] and not b[k]}
assert len(prior)==300
def xyz(n):
    x,y,z=Matrix(bones[n]['rest']).translation
    return Vector((x,z,-y))
angles={}
for clip,spec in reg.items():
    for i,k in enumerate(spec['keys']):
        f=motion[k]['transforms']
        samples={k:f}
        if i+1<len(spec['keys']):
            samples[k+'+']=interpolate(f,motion[spec['keys'][i+1]]['transforms'],bones)
        for label,t in samples.items():
            for s in 'rl':
                hand='hand_'+s
                arm='lowerarm_'+s
                rel=Matrix(t[arm]).transposed().to_3x3().inverted()@Matrix(t[hand]).transposed().to_3x3()
                d=(xyz('middle_01_'+s)-xyz(hand)).normalized()
                n=d.cross(xyz('index_01_'+s)-xyz('pinky_01_'+s)).normalized()
                v=rel@d
                w=[round(math.degrees(x),2) for x in (math.atan2(v.dot(n),v.dot(d)),math.asin(max(-1,min(1,v.dot(n.cross(d))))),rel.to_quaternion().angle)]
                angles[label+s]=w
                group('wrist_screen',label+s,abs(w[0])<=60 and abs(w[1])<=30 and w[2]<=80)
layers={}
for p in 'ABC':
    for half in [False,True]:
        extra=read(r/(p+('.half_extra.json' if half else '.extra.json')))
        contacts=read(r/(p+('.mid.json' if half else '.contacts.json')))['rows']
        for k,v in extra.items():
            code=p+k+('+' if half else '')
            group('hand',code,not contacts[k])
            group('digits',code,not v['digits'])
            for layer,n in v['layers'].items():
                group(layer,code,n==0)
                layers.setdefault(layer,{})[code]=n
    data=read(r/(p+'.json'))
    for name,m in data['models'].items():
        if 'samples' not in m:continue
        samples=m['samples']
        group('vat',name,len(set(samples.values()))==len(samples) and set(samples)==set(motion) and (r/(name+'.bin')).stat().st_size==25600*len(samples))
        src=(old/(name+'.bin')).read_bytes()
        dst=(r/(name+'.bin')).read_bytes()
        previous=read(old/(p+'.json'))['models'][name]['samples']
        for key in m.get('reused',[]):
            i,j=previous[key]*25600,samples[key]*25600
            group('reuse',name+key,src[i:i+25600]==dst[j:j+25600])
for mid in [False,True]:
    solids=read(r/('solid_mid.json' if mid else 'solid.json'))
    for k,v in solids.items():
        key=k+('+' if mid else '')
        group('solid_half' if mid else 'solid',key,v['depth']==0)
        if 'pickup' in k:
            j=int(k.split('_')[1][:-1])+.5*mid
            group('floor',key,v['floor']>=0)
            if j<21:continue
        gaps=v['mm']
        tips=v['distal']
        group('tip_gap',key,tips['thumb']<=3 and sum(tips[n]<=3 for n in ('index','middle','ring','pinky'))>=2)
        group('gap',key,gaps['thumb']<=3 and sum(gaps[n]<=3 for n in ('index','middle','ring','pinky'))>=2)
solid=read(r/'solid.json')
for p in 'ABC':
    grab=[solid[p+'pickup_'+str(j)+'r'] for j in range(49)]
    for j in range(22):
        group('still',p+str(j),math.dist(grab[16]['center'],grab[j]['center'])<.001)
    for j in (16,32):
        group('old_ground',p+str(j),abs(grab[j]['center'][1]+.009-.032)<.001)
    group('touch',p,abs(grab[16]['mm']['hand'])<1)
    for j in range(21,48):
        group('lift',p+str(j),grab[j+1]['center'][1]>=grab[j]['center'][1]-.0001)
for j in range(49):
    f=motion['pickup_'+str(j)]['transforms']
    group('root',str(j),f['Root']==motion['pickup_0']['transforms']['Root'])
    if j>16:group('pelvis',str(j),f['pelvis'][3][1]>=motion['pickup_'+str(j-1)]['transforms']['pelvis'][3][1]-.00001)
for s in 'lr':
    seen=set()
    for tag in ('relaxed','fist','power_grip','precision_grip','open_palm','spherical_grip'):
        t=motion['demo_'+tag+'0']['transforms']
        digits=[v for n,v in t.items() if n.startswith(('index','middle','ring','pinky','thumb')) and n.endswith('_'+s)]
        group('distinct',s+tag,len(digits)==15 and json.dumps(digits) not in seen)
        seen.add(json.dumps(digits))
for p in 'ABC':
    weights=read(r/(p+'.contacts.json'))['weights']
    group('weights',p,len(weights)==32 and min(weights.values())>0)
out=dict(common=common,total=len(a),delta=delta,prior=prior,angles=angles,checks=rows,layers=layers)
(r/'stability.json').write_text(json.dumps(out,indent=1))
print(common,collections.Counter(delta.values()),sum(prior.values()))
for k,v in rows.items():print(k,sum(v.values()),len(v))
