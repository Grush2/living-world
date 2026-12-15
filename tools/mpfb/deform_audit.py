"""Run with Blender's Python (NumPy) after both outfit series and Godot."""
import csv, hashlib, json, sys
from pathlib import Path
import numpy as np

root=Path(sys.argv[1])
base=root/'builds'
dest=root/'manifests'
dest.mkdir(exist_ok=True)
def load(p):
    return json.loads(p.read_text(encoding='utf-8'))
def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()
def save(name,data):
    (dest/name).write_text(json.dumps(data,indent=2),encoding='utf-8')
checks={}
def test(name,result):
    assert name not in checks
    checks[name]='PASS' if result else 'FAIL'

# Surface envelope test in the joint's transverse plane, not a medical landmark test.
joints={}
for id in 'ABC':
    body=np.load(base/'samples01'/id/'coords.npz')['FullFour']
    bones=load(base/'final'/id/'metrics.json')['bones']
    for side in 'lr':
        for name in ['upperarm','lowerarm','hand','thigh','calf']:
            key=name+'_'+side
            parent,a,b=bones[key]
            axis=np.subtract(b,a)
            axis/=np.linalg.norm(axis)
            u=np.cross(axis,[0,1,0])
            u/=np.linalg.norm(u)
            v=np.cross(axis,u)
            offset=body-a
            near=offset[(abs(offset@axis)<.024)&(np.linalg.norm(offset,axis=1)<.17)]
            widths=[[(near@d).min(),(near@d).max()] for d in [u,v]]
            joints[id+' '+key]=widths
            test(id+' joint '+key,all(lo<0<hi for lo,hi in widths))
save('joint-envelope.json',joints)
godot=load(root/'godot/deform.json')
rows=[]
for series,tag in [('final',''),('second','04')]:
    folder=base/series
    test(series+' repeat',all(sha(folder/'B'/f)==sha(folder/'Brepeat'/f) for f in
        ('character.glb','plan.json','metrics.json','diagnosis.json')))
    for id in 'ABC':
        label=id+tag
        path=folder/id
        metrics=load(path/'metrics.json')
        info=load(path/'diagnosis.json')
        frames=info['samples']
        test(label+' shared weights',sha(path/'plan.json')==sha(folder/'B/plan.json'))
        test(label+' Godot source',sha(path/'character.glb')==sha(root/'godot'/(label+'.glb')))
        test(label+' side influence',not info['opposite'])
        if tag:
            test(label+' no intersections',all(p['pairs']==0 for p in metrics['poses'].values()))
            test(label+' weights',all(m['error']<1e-5 and m['zero']==0 and m['max_after']<=4 for m in metrics['meshes'].values()))
        for deg in (30,60,90,120):
            test(label+' angle '+str(deg),all(abs(frames[str(deg)+'_'+s]['angle']-deg)<.01 for s in ['fixed','split']))
        for pose in ['30','60','90','120','stride','squat','elbow','knee']:
            errors=godot[label][pose]
            test(label+' Godot '+pose,max(errors['Body'],errors['Suit'])<.001)
        for pose,row in frames.items():
            for kind in ('Full','FullFour','FullDQ','Fixed','Native','NativeDQ','Four','Suit','Body'):
                item=row[kind]
                rows.append([series,id,pose,kind]+[item[k] for k in ('max','mm','max_mm','p95','count')])
            if not tag:
                test(label+' full '+pose,row['Fixed']['max']<=3)
            if tag or pose.endswith(('fixed','split')):
                test(label+' suit '+pose,row['Suit']['max']<=3)
with (dest/'edges.csv').open('w',newline='') as f:
    w=csv.writer(f)
    w.writerow(['series','profile','pose','mesh','peak_ratio','delta_at_peak_mm','largest_delta_mm','P95_ratio','over_3'])
    w.writerows(rows)
save('extra.json',checks)
save('production.json',{str(p.relative_to(root)):sha(p) for part in ('builds/final','builds/second','plates','godot')
    for p in (root/part).rglob('*') if p.is_file() and '.godot' not in p.parts})
save('asset04.json',dict(url=load(root/'source/ranges.json')['url'],version='system assets CC0',
    license='CC0, commercial use, no attribution required',catalog='https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html',
    files={p.name:sha(p) for p in (root/'source/clothes/male_casualsuit04').iterdir()}))
print(len(checks),list(checks.values()).count('PASS'),[k for k in checks if checks[k]=='FAIL'])
sys.exit(int('FAIL' in checks.values()))
