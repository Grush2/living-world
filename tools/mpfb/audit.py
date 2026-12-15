"""Audit the isolated builds and record provenance. No Blender imports required."""
import hashlib, json, sys, math
from pathlib import Path

root = Path(sys.argv[1])
builds = root/'builds/final'
source = root/'source'
plugin = root/'profile/extensions/user_default/mpfb'
def read(p):
    return json.loads(p.read_text(encoding='utf-8'))
def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()
def save(p,obj):
    p.parent.mkdir(parents=True,exist_ok=True)
    p.write_text(json.dumps(obj,indent=2,ensure_ascii=False),encoding='utf-8')
system = read(source/'ranges.json')
archive = source/'mpfb.zip'
assets = []
def record(p,base,kind,origin,version,license,terms):
    assets.append(dict(path=p.relative_to(base).as_posix(),kind=kind,bytes=p.stat().st_size,
        url=origin,version=version,sha256=sha(p),license=license,commercial=True,terms=terms))
extension = 'https://extensions.blender.org/download/sha256:c075b3e9b94b8e5556a5f03f4653602d02ea306de08126e8f55ed6dee28a2dad/add-on-mpfb-v2.0.18.zip'
terms = 'CC0: commercial reuse, modification and redistribution permitted, no credit required.'
record(archive,source,'extension',extension,'2.0.18','GPL-3.0-or-later code, separate data',
       'Build tool only. Retain notices and comply with GPL source obligations on redistribution.')
for p in sorted(source.rglob('*')):
    if p.is_file() and p.suffix in ('.obj','.mhclo','.proxy','.png'):
        record(p,source,p.relative_to(source).parts[0],system['url'],'CC0 system pack, ZIP CRC checked, see ranges','CC0',terms)
for name,kind in [('3dobjs/base.obj','mesh'),('rigs/standard/rig.game_engine.json','skeleton'),
                  ('rigs/standard/weights.game_engine.json','weights')]:
    record(plugin/'data'/name,plugin,kind,extension,'2.0.18 core','CC0',terms)
for p in sorted((plugin/'data/targets/macrodetails').rglob('*')):
    if p.is_file():
        record(p,plugin,'macro library (superset)',extension,'2.0.18 core','CC0',terms)
save(root/'licenses/sources.json',dict(assets=assets,download=system,license_sources=[
    'https://static.makehumancommunity.org/about/license.html',
    'https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html',
    'https://github.com/makehumancommunity/mpfb2/blob/master/src/mpfb/blender_manifest.toml'],
    local='Procedural solid materials and cylinders in build.py. v02 is a comparison reference only.'))
checks={}
def check(label,ok):
    checks[label]='PASS' if ok else 'FAIL'
check('extension digest',sha(archive)=='c075b3e9b94b8e5556a5f03f4653602d02ea306de08126e8f55ed6dee28a2dad')
g=read(root/'godot/results.json')
runs={i:read(builds/i/'metrics.json') for i in ('A','B','C','Brepeat')}
b=runs['B']
for i in 'ABC':
    m=runs[i]
    check(i+' source topology',m['base']==b['base'] and m['bare_topology']==b['bare_topology'])
    check(i+' skeleton',len(m['bones'])==53 and m['bones']==b['bones'] and m['bones']['Root'][0]=='')
    check(i+' full body weighted',m['bare_zero']==0)
    check(i+' mask',0<m['masked']<m['full'])
    check(i+' undress/redress',m['removed'] and m['refit'])
    for k,v in m['meshes'].items():
        check(i+' '+k+' weights',v['zero']==0 and v['max_after']<=4 and v['error']<1e-5 and v['armature'])
        check(i+' '+k+' compatibility',all(v[f]==b['meshes'][k][f] for f in ('topology','weights','uv')))
    for name,p in m['poses'].items():
        label=i+' '+name
        check(label+' pose',p['counts']==[m['masked'],m['meshes']['Suit']['verts']] and
              (p['motion']['Body']>.01 if name!='neutral' else p['motion']['Body']<1e-5))
        check(label+' grip',p['hand_error']<1e-5)
        check(label+' edge ratio <=3',p['stretch']<=3)
    check(i+' no skin/cloth intersections',all(p['pairs']==0 for p in m['poses'].values()))
    check(i+' independent hand rods',g[i]['independent'] and all(g[i]['attachments']['Rod_'+s][0]=='hand_'+s and
            g[i]['attachments']['Rod_'+s][1]>.01 for s in 'lr'))
for i in ['A','B','C','low']:
    v=g[i]
    meshes=v['meshes']
    skin=meshes['Proxy' if i=='low' else 'Body']
    check(i+' Godot scale and floor',1.65<skin['height']<1.85 and abs(skin['floor'])<.001)
    check(i+' Godot eyes forward',meshes['EyeMesh']['z']>0)
    check(i+' Godot bones',v['bones']==53 and len(v['mapping'])==23)
    check(i+' Godot materials',meshes['EyeMesh']['texture'] and meshes['Suit']['material']=='Cloth' and skin['material'] in ('Skin','ProxySkin'))
    check(i+' Godot skin',all(o['binds']==53 and o['weight_error']<.0001 for o in [skin,meshes['Suit'],meshes['EyeMesh']]))
    path=builds/('B/low.glb' if i=='low' else i+'/character.glb')
    check(i+' imported same file',sha(path)==sha(root/'godot'/(i+'.glb')))
for k in ('Body','Suit'):
    check('distinct '+k,len({runs[i]['meshes'][k]['coords'] for i in 'ABC'})==3)
check('repeat metrics',b==runs['Brepeat'])
for name in ['character.glb','low.glb']:
    check('repeat '+name,sha(builds/'B'/name)==sha(builds/'Brepeat'/name))
check('proxy lighter',b['meshes']['Proxy']['tri']<b['meshes']['Body']['tri'])
check('Godot screenshots',sha(root/'godot/stand.png')!=sha(root/'godot/flex.png'))
save(root/'manifests/checks.json',checks)
save(root/'manifests/build.json',dict(blender='5.3.1',mpfb='2.0.18',godot='4.7.2',
    builds=runs,godot_results=g,files={str(p.relative_to(root)):sha(p) for p in builds.rglob('*') if p.is_file()},
    scripts={p.name:sha(p) for p in Path(__file__).parent.iterdir() if p.is_file()}))
print(len(checks),list(checks.values()).count('PASS'),[k for k in checks if checks[k]=='FAIL'])
print('max grip error, body stretch',max(p['hand_error'] for m in runs.values() for p in m['poses'].values()),
      max(p['body_stretch'] for m in runs.values() for p in m['poses'].values()))
sys.exit(int('FAIL' in checks.values()))

