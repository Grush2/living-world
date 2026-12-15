"""Audit new frames independently of the two historical check lists."""
import collections, hashlib, json, sys
from pathlib import Path
from statistics import median

root=Path(sys.argv[1])
prior=root.parent/'MPFB-002.3'
def load(p):
    return json.loads(p.read_text(encoding='utf-8'))
def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()
def same(a,b,files):
    return all(sha(a/f)==sha(b/f) for f in files)
tests={}
report={}
def check(name,value):
    assert name not in tests
    tests[name]=bool(value)
def classify(p):
    i,j,rim,depth,hits,center=p
    if rim:
        return 'rim'
    if depth<=.5:
        return 'shallow'
    if not hits:
        return 'occluded_sample'
    return 'review'
def distribution(values):
    v=sorted(values)
    return [median(v),v[(95*len(v)-1)//100],v[-1]]
files=['metrics.json','plan.json','diagnosis.json','character.glb','frames.json']
sleeves='--sleeves' in sys.argv
runs=[('verify','extended')] if sleeves else [('repeat','test'),('repeat','fit'),('candidate','check')]
for folder,run in runs:
    base=root/folder
    god=load(base/('godot-'+run)/'comparison.json')
    for suit,series in [('01','final'),('04','second')]:
        for profile in 'ABC':
            key=profile+suit
            tag=run+' '+key+' '
            path=base/'builds'/(run+suit)/profile
            data=load(path/'study.json')
            frames=data['frames']
            info=report[tag.strip()]={}
            if run=='test':
                check(tag+'prior',same(prior/'builds'/series/profile,path,files))
            rerun=root/'weights' if run=='fit' else base
            check(tag+'repeat',same(rerun/'builds'/series/profile,path,files))
            check(tag+'motion',data['motion_sha']==sha(Path(__file__).with_name('motions.py')))
            weights=data['weights']
            check(tag+'weights',all(w['error']<1e-6 and w['influences']<=4 for w in weights.values()))
            check(tag+'gradient',all(weights[a]['abrupt']<=weights[b]['abrupt'] for a,b in [('Fixed','FullFour'),('Suit','Four')]))
            info['weights']=weights
            info['volume']=distribution(x for f in frames.values() for x in f['volume'].values())
            info['volume_min']=min(x for f in frames.values() for x in f['volume'].values())
            for group,count in [('primary',45),('control',33),('reference',1)]:
                rows={n:v for n,v in frames.items() if v['group']==group}
                assert len(rows)==count
                item=info[group]={}
                for part in ('Fixed','Body','Suit','Four','FullFour'):
                    peaks=[v[part]['max'] for v in rows.values()]
                    item[part]=dict(peak=distribution(peaks),failed=sum(x>3 for x in peaks),
                                    worst=max(rows,key=lambda n:rows[n][part]['max']),
                                    p95_edge=max(v[part]['p95'] for v in rows.values()))
                    if part in ('Fixed','Body','Suit'):
                        check(tag+group+' '+part,max(peaks)<=3)
                item['pairs']=collections.Counter(classify(p) for v in rows.values() for p in v['pairs'])
                check(tag+group+' strict',not item['pairs'])
            if sleeves:
                prefix='fresh '+key+' '
                new={k:v for k,v in frames.items() if v['group'] in ('fresh','extra')}
                check(prefix+'poses',len(new)==52 and data['control_sha']==sha(Path(__file__).with_name('sleeve_control.py')))
                info['control52']=collections.Counter(classify(p) for v in new.values() for p in v['pairs'])
                for part in ('Fixed','Body','Suit'):
                    check(prefix+part,max(v[part]['max'] for v in new.values())<=3)
                check(prefix+'strict',not any(v['pairs'] for v in new.values()))
                baseline=root.parent/'MPFB-002.4/repeat/builds'/('fit'+suit)/profile
                old=load(baseline/'metrics.json')
                current=load(path/'metrics.json')
                check(prefix+'skeleton',old['bones']==current['bones'])
                check(prefix+'body',old['meshes']['Body']==current['meshes']['Body'])
                check(prefix+'rest',all(old['meshes']['Suit'][k]==current['meshes']['Suit'][k] for k in ('coords','topology','uv')))
                if suit=='04':
                    faces=set(data['sleeve_faces'])
                    info['contacts']={k:sum(p[1] in faces for p in v['pairs']) for k,v in frames.items()}
                    check(prefix+'sleeve',bool(faces) and not any(info['contacts'].values()))
                else:
                    check(prefix+'unchanged',same(baseline,path,files))
            if god:
                label=profile+('04' if suit=='04' else '')
                g=god[label]
                check(tag+'import',g['bones']==53 and g['weights']<.0001 and
                      sha(path/'character.glb')==sha(base/('godot-'+run)/(label+'.glb')))
                assert set(frames)==set(g['frames'])
                info['mm']=1000*max(max(v.values()) for v in g['frames'].values())
                check(tag+'points',info['mm']<1)
out=root/'audit.json'
if sleeves:
    report['disposition']='additional review' if not all(tests.values()) else 'manual acceptance pending'
    methods={'trial1':[],'trial2':['--relax'],'local':['--relax','--local'],
             'loop':['--relax','--local','--loop']}
    history={'trigger':'reach5 irregular hem and rise06 armpit exposure',
             'region':'upper arm boundary loops and eight garment bands',
             'baseline':'MPFB-002.4/repeat/builds/fit04',
             'solver':'sleeve_fit.py','variants':{}}
    for mode,flags in methods.items():
        cases={}
        for profile in 'ABC':
            attempt=load(root/mode/(profile+'.json'))
            previous=load(root.parent/'MPFB-002.4/repeat/builds/fit04'/profile/'study.json')['frames']
            zone=set(load(root/'verify/builds/extended04'/profile/'study.json')['sleeve_faces'])
            peak=max(v['stretch'] for v in attempt['frames'].values())
            contacts=sum(v['sleeve'] for v in attempt['frames'].values())
            reason=[]
            if peak>3:
                reason.append('overstretch')
            if contacts:
                reason.append('unresolved garment contacts')
            cases[profile]=dict(changed=len(attempt['patch']),patch=mode+'/'+profile+'.json',
                old_peak=max(v['Suit']['max'] for v in previous.values()),peak=peak,
                before=sum(x[1] in zone for v in previous.values() for x in v['pairs']),
                after=contacts,reasons=reason,decision=attempt['decision'])
        history['variants'][mode]=dict(flags=flags,profiles=cases)
    passing=[k for k,v in history['variants'].items() if all(not item['reasons'] for item in v['profiles'].values())]
    history['screened']=passing[0] if passing else 'baseline'
    history['release']=report['disposition']
    (root/'selection.json').write_text(json.dumps(history,indent=2))
    for profile in 'ABC':
        previous=load(root/'baseline52'/('fit04'+profile+'.json'))
        item=report['extended '+profile+'04']
        item['comparison']={'previous_contacts':sum(x['local'] for x in previous.values()),
                            'current_contacts':sum(item['contacts'][k] for k in previous),
                            'previous_peak':max(x['Suit']['max'] for x in previous.values())}
out.write_text(json.dumps(dict(tests=tests,report=report),indent=2))
for run in (['extended','fresh'] if sleeves else ['test','fit','check']):
    flags=[k for k in tests if k.startswith(run)]
    print(run,len(flags),sum(tests[k] for k in flags),[k for k in flags if not tests[k] and not k.endswith('strict')])
    for key,v in report.items():
        if key.startswith(run):
            print(key,*[round(max(v[g][p]['peak'][2] for g in ['primary','control']),3) for p in ['Fixed','Suit']],round(v.get('mm',0),4),v['reference']['pairs'])
print('historical manifest',collections.Counter(sha(prior/k)==v for k,v in load(prior/'manifests/production.json').items()))
manifest={str(p.relative_to(root)):sha(p) for p in root.rglob('*') if p.is_file()
          and not {'profile','.godot','source'}.intersection(p.parts) and p.name!='manifest.json'}
(root/'manifest.json').write_text(json.dumps(manifest,indent=2))
sys.exit(int(not all(tests.values())))
