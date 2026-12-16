"""Листы сравнения и проверка декодирования всех кадров."""
from pathlib import Path
import json,sys,subprocess
from PIL import Image,ImageDraw,ImageFont,ImageChops
r,base,ff=map(Path,sys.argv[1:])
out=r/'review'
out.mkdir(exist_ok=True)
def read(p):
    return json.loads(p.read_text(encoding='utf8'))
def pic(name):
    return Image.open(r/'frames'/(name+'.png')).convert('RGB')
def label(im,x,y,s,size=20):
    ImageDraw.Draw(im).text((x,y),s,font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',size),fill='#f2f5fc')
def board(title,items,cols,w):
    im=Image.new('RGB',(cols*(w+4),60+((len(items)+cols-1)//cols)*(w+42)),'#182539')
    label(im,14,10,title,26)
    for i,(tag,img) in enumerate(items):
        x,y=i%cols*(w+4),60+i//cols*(w+42)
        im.paste(img.resize((w,w),Image.Resampling.LANCZOS),(x,y))
        label(im,x+8,y+w+6,tag,18)
    return im
def sheet(name,*args):
    board(*args).save(out/(name+'.png'))
cats=dict(fitted='Облегающий верх',loose='Повязка',tunic='Туника',skirt='Юбка',cloak='Плащ',hat='Шапка')
poses=dict(reference='Покой',raise120='Рука 120°',elbow='Локти',turn5='Поворот',head='Голова',
           rise06='Приседание',knee_up5='Колено',walk00='Шаг',rise06side='Приседание сбоку')
sheet('01_categories','Профиль B   /   диагностические комплекты в покое',[(v,pic('B'+k+'_reference')) for k,v in cats.items()],3,390)
sheet('02_profiles','Перенос посадки   /   в покое',[(p+' · '+v,pic(p+k+'_reference')) for k,v in cats.items() for p in 'ABC'],3,296)
for i,(k,v) in enumerate(list(cats.items())[:-1],3):
    sheet('%02d_'%i+k,'Профиль B   /   '+v,[(tag,pic('B'+k+'_'+key)) for key,tag in poses.items()],3,350)
sheet('08_headwear','Профиль B   /   контроль причёсок',[(t+' · '+u+' · '+v,pic('B'+k+'_'+a+b))
    for k,t in [('hat','Пряди'),('crop','Короткая')] for a,u in [('reference','Покой'),('head','Поворот')]
    for b,v in [('short','Часть'),('hide','Скрыты'),('off','Снято')]],3,345)
sheet('09_poses','Подол и плечи   /   контроль переноса',[(p+' · '+cats[k]+' · '+poses[key],pic(p+k+'_'+key))
    for k,key in [('tunic','knee_up5'),('skirt','rise06'),('cloak','turn5')] for p in 'ABC']+
    [('C · '+cats[k]+' · '+poses[key],pic('C'+k+'_'+key+'detail'))
     for k,key in [('fitted','rise06'),('skirt','turn5'),('cloak','turn5')]],3,350)
sheet('10_regression','Контроль 003.1   /   принятая повязка в приседании',[(p+' · '+t,Image.open(base/'frames'/('cloth_drop'+p+'baserise06.png')).convert('RGB') if not i else pic(p+'loose_rise06match')) for i,t in enumerate(['Эталон 003.1 · вид 112°','003.2 · вид 112°']) for p in 'ABC'],3,330)
sheet('11_godot','Godot Compatibility   /   B   /   покой   /   45° и 35°',
      [(v,pic('B'+k+'_referenceiso')) for k,v in cats.items()],3,375)
def card(k,h):
    im=pic('B'+k+'_reference')
    bg=im.getpixel((0,0))
    box=ImageChops.difference(im,Image.new('RGB',im.size,bg)).convert('L').point(lambda a:255 if a>9 else 0).getbbox()
    im=im.crop(box)
    im=im.resize((round(h*im.width/im.height),h),Image.Resampling.LANCZOS)
    tile=Image.new('RGB',(275,275),bg)
    tile.paste(im,((275-im.width)//2,(275-h)//2))
    return tile
sheet('12_scale','Профиль B   /   покой   /   смотреть в 100%',[(v+' · '+str(h)+' px',card(k,h))
    for k,v in cats.items() for h in (64,128,256)],3,275)
order=[('Шаг','walk%02d'%i) for i in range(16)]+[('Приседание','rise%02d'%i) for i in range(1,13)]
order+=[('Подъём колена','knee_up'+str(i)) for i in [1,2,3,4,5,4,3,2,1]]+[('Покой','reference')]
for i,(title,key) in enumerate(order):
    board('Профиль B   /   '+title,[(v,pic('B'+k+'_'+key)) for k,v in cats.items()],3,440).save(r/'frames'/('motion%02d.png'%i))
video=out/'13_motion.mp4'
subprocess.run([ff,'-v','error','-y','-stream_loop','1','-framerate','8','-i',str(r/'frames/motion%02d.png'),
    '-frames:v','76','-pix_fmt','yuv420p','-c:v','libx264','-movflags','+faststart','-crf','15',str(video)],check=True)
raw=subprocess.check_output([ff,'-v','error','-xerror','-i',str(video),'-f','framemd5','-'])
count=sum(not line.startswith(b'#') for line in raw.splitlines())

tests={'decode':count==76}
stats={}
imports=read(r/'import.json')
for i in range(1,13):
    with Image.open(next(out.glob('%02d_*.png'%i))) as im:
        im.load()
        tests['sheet '+str(i)]=im.format=='PNG' and len(im.getcolors(256) or range(257))>256
for n in ('view','import'):
    tests[n+' log']='ERROR' not in (r/(n+'.log')).read_text(errors='replace').replace('\x00','')
for p in 'BAC':
    report=read(r/(p+'.json'))
    tests.update(report['checks'])
    for name,row in report['models'].items():
        tests[name+' import']=row['bones']==53 and set(imports[name])==set(row['mesh']) and all(
            imports[name][part][1]==v[1] for part,v in row['mesh'].items())
        tests[name+' unchanged rig']=row['bones']==len(read(r/'contract.json')['bones'])
        if name.endswith(('hat','crop')):
            for k in ('reference','head'):
                tag=name+'_'+k
                tests[tag+' original']=pic(tag+'start').tobytes()==pic(tag+'off').tobytes()
                tests[tag+' restore']=pic(tag+'again').tobytes()==pic(tag+'short').tobytes()
                tests[tag+' visibility']=len({pic(tag+t).tobytes() for t in ('short','hide','off')})==3
        if p=='B':
            tests[name+' walk']=len({pic(name+'_walk%02d'%j).tobytes() for j in range(16)})==16
        if name.endswith('loose'):
            tests[name+' pixels']=pic(name+'_rise06match').tobytes()==Image.open(base/'frames'/('cloth_drop'+p+'baserise06.png')).convert('RGB').tobytes()
            tests[name+' RearDrop']=(r/'godot'/(name+'.glb')).read_bytes()==(base/'loose'/('drop'+p+'base.glb')).read_bytes()
        stats[name]=dict(vertices=sum(v[0] for v in row['mesh'].values()),triangles=sum(v[1] for v in row['mesh'].values()),
            meshes=len(row['mesh']),materials=row['materials'],keys=sum(map(len,row['keys'].values())),bytes=row['bytes'],
            seconds=row['seconds'],peak=max(max(v['peak'].values()) for v in row['frames'].values()),
            contact=sum(any(v['hits'].values()) for v in row['frames'].values()),
            stretch=sum(max(v['peak'].values())>3 for v in row['frames'].values()))
summary=dict(passed=sum(tests.values()),failed=len(tests)-sum(tests.values()),total=len(tests),decoded=count)
print(summary)
print([k for k,v in tests.items() if not v and 'contact' not in k and 'stretch' not in k])
(r/'summary.json').write_text(json.dumps(dict(**summary,stats=stats,checks=tests),indent=2))
