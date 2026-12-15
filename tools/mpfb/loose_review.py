"""Сравнения из реальных кадров Godot и проверка декодирования ролика."""
import sys,json,struct,subprocess
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageChops
sys.dont_write_bytecode=True
from outfit_parts import resolve

r=Path(sys.argv[1])
ff=Path(sys.argv[2])
out=r/'review'/'outfits'
out.mkdir(exist_ok=True)
def read(p):
    return json.loads((r/p).read_text())
d=read('loose/report.json')
imp=read('loose/import.json')
tests=d['checks']
previous=r.parent/'MPFB-002.5.3'
for path in (r/'recipes').glob('*.json'):
    glb='build/'+path.stem+'.glb'
    tests[path.stem+' archive']=(r/glb).read_bytes()==(previous/glb).read_bytes()
tests['contract']=(r/'manifests/contract.json').read_bytes()==(previous/'manifests/contract.json').read_bytes()
recipe=read('recipes/Bbase.json')
for mode,expected in [('show','Hair'),('hide',None),('short','Short')]:
    # Только проверка правил, без создания ресурсов.
    cat=read('loose/report.json')['catalog']
    cat['sets']['base'].update(headgear='Cap',hair=mode,short_mesh='Short')
    enabled=resolve(cat,recipe)
    tests[mode+' cap']=set(enabled)==(set(resolve(d['catalog'],recipe))-{'Hair'})|{'Cap'}|({expected} if expected else set())
    tests[mode+' off']=resolve(cat,recipe,False)==resolve(d['catalog'],recipe)
stats={}
for k in 'ABC':
    name=k+'base'
    tests[name+' import']=imp[name]==imp['drop'+name]
    for prefix,path in [('before',r/'build'/(name+'.glb')),('drop',r/'loose'/('drop'+name+'.glb'))]:
        buf=path.read_bytes()
        doc=json.loads(buf[20:20+struct.unpack_from('<I',buf,12)[0]])
        stats[prefix+name]=dict(bytes=len(buf),meshes=len(doc['meshes']),materials=len(doc['materials']),
            bones=len(doc['skins'][0]['joints']),vertices=sum(i[0] for i in imp[name if prefix=='before' else prefix+name].values()),
            triangles=sum(i[1] for i in imp[name if prefix=='before' else prefix+name].values()))
def pic(n):
    return Image.open(r/'frames'/(n+'.png')).convert('RGB')
def view(key,id='dropBbase'):
    return pic('cloth_'+id+key)
def label(im,x,y,s,size=21):
    ImageDraw.Draw(im).text((x,y),s,font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',size),fill='#eef5ff')
def sheet(title,items,cols,w=380):
    im=Image.new('RGB',(cols*(w+4),60+((len(items)+cols-1)//cols)*(w+42)),'#182539')
    label(im,14,11,title,25)
    for i,(tag,img) in enumerate(items):
        x,y=(i%cols)*(w+4),60+i//cols*(w+42)
        im.paste(img.resize((w,w),Image.Resampling.LANCZOS),(x,y))
        label(im,x+8,y+w+5,tag,18)
    return im
def save(name,*args):
    sheet(*args).save(out/(name+'.png'))
variants=[('Исходная','Bbase'),('Только таз','rigidBbase'),('Форма RearDrop','dropBbase')]
save('01_method','Глубокое приседание   /   наклон нижней части от вертикали',
    [(t+'   '+str(d['results'][p+'Bbase']['frames']['rise06']['angle'])+'°',view('rise0690',id))
     for (t,id),p in zip(variants,['before','rigid','drop'])],3,460)
save('02_views','Приседание   /   профиль B',[(t+' · '+angle,view('rise06'+n,id))
    for t,id in variants[::2] for angle,n in [('Спереди','0'),('Сбоку','90'),('Сзади','180')]],3)
save('03_profiles','Профили   /   Godot Compatibility',[(t+' · '+k,view('rise06',p+k+'base'))
    for t,p in [('До',''),('После','drop')] for k in 'ABC'],3)
save('04_walk','Диагностический шаг   /   без коррекции приседания',
    [(str(i),view('walk%02d'%i)) for i in range(16)],4,275)
save('05_regression','Контрольные комплекты   /   01 и 04',[(k+' · '+s+' · '+t,pic(k+s+n))
    for s in ['01','04'] for k,t,n in [('A','рука 120°','raise120'),('B','шаг','stride'),('C','приседание','rise06')]],3)
save('06_godot','Godot Compatibility   /   поворот, локти, подъём, шаг и камера 45°/35°',
    [(t,view(n)) for t,n in [('Корпус','turn5'),('Локти','elbow'),('Плечо','raise120'),('Шаг','stride'),
    ('Покой 45°/35°','referenceiso'),('Приседание 45°/35°','rise06iso')]],3)
save('07_knee','Одно колено   /   причина разделения форм',[(t,view('knee_up5',id))
    for t,id in [('До','Bbase'),('Общая форма Bend65','looseBbase'),('Отдельная форма','dropBbase')]],3)
def scaled(id,h):
    im=view('rise06',id)
    box=ImageChops.difference(im,Image.new('RGB',im.size,im.getpixel((0,0)))).convert('L').point(lambda a:255 if a>9 else 0).getbbox()
    im=im.crop(box)
    im=im.resize((round(h*im.width/im.height),h),Image.Resampling.LANCZOS)
    card=Image.new('RGB',(300,300),im.getpixel((0,0)))
    card.paste(im,((300-im.width)//2,(300-h)//2))
    return card
save('08_scale','Условная высота   /   смотреть при 100%',[(t+' · '+str(h)+' px',scaled(id,h))
    for t,id in variants[::2] for h in (64,128,256)],3,300)
order=['rise%02d'%i for i in range(1,13)]+['walk%02d'%i for i in range(16)]+['referenceturn'+str(i) for i in range(0,360,15)]
for i,key in enumerate(order):
    sheet('Приседание   /   шаг   /   поворот',[(t,view(key,id)) for t,id in variants[::2]],2,520).save(r/'frames'/('pair%02d.png'%i))
video=out/'09_motion.mp4'
subprocess.run([ff,'-v','error','-y','-stream_loop','1','-framerate','8','-i',str(r/'frames/pair%02d.png'),
    '-frames:v','104','-pix_fmt','yuv420p','-c:v','libx264','-crf','15',str(video)],check=True)
raw=subprocess.check_output([ff,'-v','error','-xerror','-i',str(video),'-f','framemd5','-'])
count=sum(not line.startswith(b'#') for line in raw.splitlines())
tests['decode']=count==104
for path in out.glob('*.png'):
    with Image.open(path) as im:
        im.load()
        tests[path.name]=im.format=='PNG' and len(im.getcolors(256) or range(257))>256
for k in 'ABC':
    tests[k+' visible change']=view('rise0690',k+'base').tobytes()!=view('rise0690','drop'+k+'base').tobytes()
for log in ('cloth_import','cloth_view'):
    tests[log]='ERROR:' not in (r/'logs'/(log+'.log')).read_text(errors='replace').replace('\x00','')
summary=dict(total=len(tests),passed=sum(tests.values()),failed=len(tests)-sum(tests.values()),decoded=count)
print(summary,stats)
print([k for k,v in tests.items() if not v and 'contact' not in k][:15])
(r/'loose/results.json').write_text(json.dumps(dict(**summary,stats=stats,checks=tests),indent=2))
