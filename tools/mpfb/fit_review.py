"""Листы сравнения и проверка декодирования всех кадров."""
from pathlib import Path
import json,sys,subprocess
from PIL import Image,ImageDraw,ImageFont,ImageChops
hybrid='--hybrid' in sys.argv
layers='--layers' in sys.argv
cached='--cache' in sys.argv
r,base,ff=map(Path,sys.argv[1:4])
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
    im=board(*args)
    if hybrid and not layers:
        im.save(out/(name+'.webp'),lossless=True)
    im.save(out/(name+'.png'))
cats=dict(fitted='Облегающий верх',loose='Повязка',tunic='Туника',skirt='Юбка',cloak='Плащ',hat='Шапка')
poses=dict(reference='Покой',raise120='Рука 120°',elbow='Локти',turn5='Поворот',head='Голова',
           rise06='Приседание',knee_up5='Колено',walk00='Шаг',rise06side='Приседание сбоку')
def pair(k,key):
    return [(v+' · '+label,pic(pre+'B'+k+'_'+key+'pair')) for pre,v in [('old','До'),('','После')] for label in [poses[key]]]
if not cached:
    sheet('01_overview',('003.5' if layers else '003.4' if hybrid else '003.3')+'   /   Профиль B   /   покой',[(v,pic('B'+k+'_referencefull')) for k,v in cats.items()],3,390)
if cached:
    types=[('old','До'),('','После')]
    for i,k in enumerate(['skirt','tunic','cloak'],1):
        scale='zone180' if k=='cloak' else 'zone90'
        sheet('0%d_%s'%(i,k),cats[k]+' / B / слева прежний гибрид, справа кэш',[
            (v+' · Крепление',pic(pre+'B'+k+'_reference'+scale)) for pre,v in types]+sum(
            [pair(k,key) for key in ('reference','walk00','rise06','knee_up5')],[]),2,430)
    sheet('04_hair','Волосы / B / поворот головы',[(v+' · '+t+' · '+side,pic(pre+'B'+k+'_head'+suffix))
        for k,t in [('hat','Пряди'),('crop','Короткая')] for pre,v in types
        for suffix,side in [('short','Часть'),('hide','Скрыты'),('off','Снято')]],3,380)
    cats['flared']='Расклешённая'
    sheet('05_profiles','Крой и посадка / A, B, C',[(p+' · '+cats[k],pic(p+k+'_referencefull'))
        for k in ('skirt','flared','tunic','cloak','hat') for p in 'ABC'],3,345)
    sheet('06_control','Новые движения / B / внизу — проверка с нижними слоями',[
        (cats[k]+' · '+str(i),pic('B'+k+'_blind%03d'%i)) for i in [6,12,18,24,30]
        for k in ('tunic','skirt','flared','cloak')]+[(name,pic('Bcloak_rise06'+key)) for key,name in
        [('wrap','Повязка'),('tunic','Туника'),('skirt','Юбка')]],4,330)
elif layers:
    from layer_review import sheets
    sheets(sheet,pic,cats,poses,pair)
    types=[('old','003.4'),('','003.5')]
else:
    for k,n in [('fitted','02_fitted_before_after'),('tunic','03_tunic_before_after'),('skirt','04_skirt_before_after')]:
        items=[]
        if k!='skirt':
            items.extend((t+' · '+poses[key],pic(pre+'B'+k+'_'+key+'fit')) for key in ['reference','raise120'] for t,pre in [('До','old'),('После','')])
        if k!='fitted':
            for key in ('reference','walk00','rise06','knee_up5'):
                items+=pair(k,key)
        sheet(n,'B   /   '+cats[k],items,2,450)
    sheet('05_cloak_before_after','Плащ   /   плечи и нижний край',[(t+' · '+p+' · '+poses[key],pic(pre+p+'cloak_'+key+s))
        for p,key,s in [('B','reference','fit'),('C','turn5','fit'),('B','walk00','pair'),('B','rise06','pair')]
        for pre,t in [('old','До'),('','После')]],2,480)
    types=[('old','Каска'),('','Шапка')] if hybrid else [('old','До'),('','После')]
    sheet('06_headwear' if hybrid else '06_headwear_before_after','B   /   шапка и причёски   /   покой',[(t+' · '+h+' · '+u,pic(pre+'B'+k+'_reference'+mode))
        for k,h in [('hat','Пряди'),('crop','Короткая')] for pre,t in types
        for mode,u in [('short','Часть'),('hide','Скрыты'),('off','Снято')]],3,345)
    sheet('07_profiles','Посадка в покое',[(p+' · '+v,pic(p+k+'_referencefull')) for k,v in cats.items() for p in 'ABC'],3,315)
    sheet('08_asymmetric_poses','B   /   стороны относительно персонажа',[(cats[k]+' · '+v,pic('B'+k+'_'+key+'pair'))
        for k in ('tunic','skirt','cloak') for key,v in [('left5','Левое колено'),('knee_up5','Правое колено')]],2,400)
    sheet('09_squat','B   /   глубокое приседание',[(cats[k]+' · '+v,pic('B'+k+'_rise06at'+str(a)))
        for k in ('tunic','skirt','cloak') for a,v in [(0,'Спереди'),(90,'Сбоку'),(180,'Сзади')]],3,355)
def regression(p,k):
    tag='cloth_drop'+p+'baserise06' if k=='Повязка' else p+k+'rise06'
    return Image.open(base/'frames'/(tag+'.png')).convert('RGB')
sheet('07_regression' if cached else '12_regression' if layers else '10_regression','Контрольные модели   /   приседание',[(p+' · '+k,regression(p,k)) for k in ('Повязка','01','04') for p in 'ABC'],3,330)
sheet('08_godot' if cached else '13_godot' if layers else '11_godot','Godot Compatibility   /   B   /   покой   /   45° и 35°',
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
sheet('09_scale' if cached else '14_scale' if layers else '12_scale','Профиль B   /   покой   /   смотреть в 100%',[(v+' · '+str(h)+' px',card(k,h))
    for k,v in cats.items() for h in (64,128,256)],3,275)

tests={}
if layers:
    from layer_review import regression_checks
    regression_checks(r,base,tests)
if cached:
    first,again=[read(folder/'B.json') for folder in (r,r/'repeat')]
    tests['repeat checks']=first['checks']==again['checks']
    for n,m in first['models'].items():
        tests[n+' repeat GLB']=m['sha']==again['models'][n]['sha']
        if 'samples' in m:
            tests[n+' repeat cache']=(r/(n+'.bin')).read_bytes()==(r/'repeat'/(n+'.bin')).read_bytes()
    import numpy as np
    transitions={}
    for profile in 'ABC':
        for n,m in read(r/(profile+'.json'))['models'].items():
            if 'samples' not in m:
                continue
            samples=np.fromfile(r/(n+'.bin'),dtype='<f2').reshape(-1,1600,8).astype(float)
            tests[n+' finite']=bool(np.isfinite(samples).all())
            tests[n+' address']=sorted(m['samples'].values())==list(range(len(samples)))
            transitions[n]={}
            for clip in ('pace','sit','knees','blend','blind'):
                ids=[m['samples'][k] for k in sorted(m['samples']) if k.startswith(clip)]
                edge=samples[ids,-64:,:3]
                lengths=np.linalg.norm(np.diff(edge,axis=1),axis=2).sum(axis=1)
                step=np.linalg.norm(np.diff(edge,axis=0),axis=2)
                transitions[n][clip]=dict(max_step=float(step.max()),p95_step=float(np.percentile(step,95)),
                    min_length=float(lengths.min()),max_length=float(lengths.max()))
    (r/'edges.json').write_text(json.dumps(transitions,indent=2))
if hybrid and not layers:
    sheet('17_method_comparison','Юбка B   /   ходьба, кадр 24     •     Ниже — контроль гибрида',
          [('A · локальные формы',pic('localmethod')),('B · снимок Blender Cloth',pic('clothmethod')),
           ('C · сжатые формы',pic('Bskirtmethod'))]+[
           (cats[k]+' · '+title,pic('B'+k+'_'+key)) for key,title in
           [('holdTurn12','Присед и поворот'),('holdStep12','Колено и рука'),('holdReach12','Шаг и локти')]
           for k in ('tunic','skirt','cloak')],3,460)
count=0
videos={}
for seq,total,name,title in ([('pace',48,'10_walk','Шаг'),('sit',84,'11_squat','Приседание и поворот'),
                              ('knees',96,'12_knees','Колени и сочетания'),('look',72,'13_hair','Видимость')] if cached else [
                              ('pace',48,'15_walk','Шаг'),('sit',84,'16_squat','Приседание и поворот'),
                              ('knees',60,'17_knees','Колени'),('look',72,'18_headwear','Видимость'),
                              ('blend',72,'19_transitions','Переходы')] if layers else [
                              ('pace',48,'13_walk','Шаг'),('sit',48,'14_squat','Приседание'),
                              ('knees',60,'15_knees','Колени'),('look',72,'16_headwear','Повороты и видимость')]):
    parts=['hat','crop'] if seq=='look' else ['tunic','skirt','cloak']
    seen=set()
    for i in range(total):
        tag=seq+'%03d'%i
        if cached and seq=='knees' and i>=60:
            tag='blind%03d'%(i-60)
        if layers and seq=='sit' and i>=48:
            tag='blend%03d'%(i-48+24)
        items=[(side+' · '+('Короткая' if k=='crop' else 'Пряди' if k=='hat' else cats[k]),pic(pre+'B'+k+'_'+tag))
               for pre,side in types for k in parts] if not hybrid or seq=='look' else [
                   (cats[k]+' · '+side,pic('B'+k+'_'+tag+suffix))
                   for suffix,side in [('', 'Диагональ'),('alt','Сбоку')] for k in parts]
        seen.add(hash(items[-1][1].tobytes()))
        board('B    /    '+title,items,len(parts),440).save(r/'frames'/(seq+'%03d.png'%i))
    video=out/(name+'.mp4')
    subprocess.run([ff,'-v','error','-y','-framerate','24','-i',str(r/'frames'/(seq+'%03d.png')),
        '-frames:v',str(total),'-pix_fmt','yuv420p','-c:v','libx264','-movflags','+faststart','-crf','15',str(video)],check=True)
    raw=subprocess.check_output([ff,'-v','error','-xerror','-i',str(video),'-f','framemd5','-'])
    decoded=sum(not line.startswith(b'#') for line in raw.splitlines())
    count+=decoded
    stream=json.loads(subprocess.check_output([ff.with_name('ffprobe.exe'),'-v','error','-show_streams','-of','json',str(video)]))['streams'][0]
    videos[seq]=dict(frames=decoded,seconds=stream['duration'],fps=stream['avg_frame_rate'],distinct_sample=len(seen))
    tests[seq+' decode']=decoded==total and abs(float(stream['duration'])-total/24)<.001 and stream['avg_frame_rate']=='24/1'
    if layers:
        tests[seq+' motion']=len(seen)>total//2
(r/'videos.json').write_text(json.dumps(videos,indent=2))

stats={}
imports=read(r/'import.json')
for i in (range(1,10) if cached else range(1,15) if layers else list(range(1,13))+([17] if hybrid else [])):
    with Image.open(next(out.glob('%02d_*.png'%i))) as im:
        im.load()
        tests['sheet '+str(i)]=im.format=='PNG' and len(im.getcolors(256) or range(257))>256
        if hybrid and not layers:
            with Image.open(next(out.glob('%02d_*.webp'%i))) as duplicate:
                tests['webp '+str(i)]=duplicate.convert('RGB').tobytes()==im.tobytes()
for n in ('render' if hybrid and (r/'render.log').exists() else 'view','import'):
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
print([k for k,v in tests.items() if not v and 'contact' not in k and 'stretch' not in k and 'layer_' not in k and 'compression' not in k][:15])
(r/'summary.json').write_text(json.dumps(dict(**summary,stats=stats,checks=tests),indent=2))
