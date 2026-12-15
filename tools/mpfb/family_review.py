"""PNG comparison sheets, verified H.264 reel and GLB storage measurements."""
import hashlib, json, struct, subprocess, sys
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont

root=Path(sys.argv[1])
ffmpeg=Path(sys.argv[2])
out=root/'review'
meta=root/'manifests'
bg='#c6cfd7'

def read(name):
    return json.loads((meta/(name+'.json')).read_text())

tests=read('checks')
def picture(name):
    with Image.open(root/'frames'/(name+'.png')) as im:
        return im.convert('RGB')

def full(name):
    return picture(name).crop((119,0,731,850))

def board(title,items,cols,w,h):
    im=Image.new('RGB',(cols*(w+4)-4,70+(h+44)*((len(items)+cols-1)//cols)),'#182539')
    draw=ImageDraw.Draw(im)
    def label(x,y,s,size=19):
        draw.text((x,y),s,font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',size),fill='#e8f2ff')
    label(16,14,'LW    /    002.5.3    ·    '+title,25)
    for i,(tag,pic) in enumerate(items):
        x,y=(i%cols)*(w+4),70+(i//cols)*(h+44)
        assert abs(pic.width/pic.height-w/h)<.001
        im.paste(pic.resize((w,h),Image.Resampling.LANCZOS),(x,y))
        label(x+12,y+h+7,tag)
    return im

def save(name,*args):
    board(*args).save(out/(name+'.png'))

bases=['Abase','Bbase','Cbase']
heads=['Bbase','Bface','Bhair','Bboth']
models=bases+['Bface','Bhair','Bboth']+[k+s for s in ['01','04'] for k in 'ABC']
save('01_face','Морф лица и поворот головы',[(s,picture(k+a)) for a in ('face','turned')
    for s,k in [('Исходное','Bbase'),('Изменённое','Bface')]],2,544,544)
save('02_hair','Причёска и отсечение   /   техническая проба',[(k,picture(k+'face')) for k in heads]+
    [(s,picture(k+a)) for k in ['Bbase','Bboth'] for s,a in [('Скрыто','hidden'),('Часть скрыта','partial')]],4,384,384)
save('03_profiles','Телосложение   /   базовый комплект',[(k,full(k)) for k in bases],3,504,700)
updated=['Abase','Bboth','C04']
save('04_materials','Цвет кожи, волос, ткани и обуви',[(k+'  /  '+s,full(t+k)) for t,s in [('','v1'),('new','v2')] for k in updated],3,432,600)
save('05_normals','Карта нормалей 256 × 256   /   один меш',[(s,picture('Bbase'+a)) for s,a in
    [('Выключена','flat'),('Включена','map')]],2,600,600)
save('06_outfits','Три профиля и три комплекта',[(k+s,full(k+s)) for s in ('base','01','04') for k in 'ABC'],3,342,475)
save('07_motion','Подъём, локти, приседание и шаг',[(k+'  /  '+s,full(k+n)) for k in ('Bboth','A01','C04')
    for n,s in [('raise120','120°'),('elbow','Локти'),('rise06','Приседание'),('stride','Шаг')]],4,306,425)
save('08_grips','Левая — зелёная, правая — красная. Длина планки постоянна',
    [(k+'  /  '+s,picture(k+'grip'+n)) for k in ('Abase','Bboth','C04') for n,s in
     [('reference','Покой'),('carry08','Перенос'),('raise120','Разрыв хвата')]],3,408,408)
save('09_matrix','12 сборок   /   профиль и вариант',[(k,full(k)) for k in models],3,324,450)
save('10_rollback','Общая палитра и возврат версии',[(k+'  /  '+s,full(t+k)) for k in updated
    for s,t in [('v1',''),('v2','new'),('возврат v1','old')]],3,342,475)
save('11_godot','Godot Compatibility   /   голова, корпус, колено',[(k+'   ·   '+s,full(k+n))
    for k in ('Bface','B01','B04') for n,s in [('head','Голова'),('turn5','Корпус'),('knee','Колено')]],3,342,475)
cells=[]
for size in (64,128,256):
    for k in ('Abase','Bboth','B01','C04'):
        tile=Image.new('RGB',(300,300),bg)
        w=round(size*1.91/1.76)
        tile.paste(picture(k).resize((w,w),Image.Resampling.LANCZOS),((300-w)//2,287-(size+w)//2))
        cells.append((k+'  /  ≈ '+str(size)+' px',tile))
save('12_scale','Условный масштаб   /   смотреть 1:1',cells,4,300,300)
save('13_camera','Ортографическая камера   /   45° и 35°',[(k,full(k+'iso')) for k in
    ['Abase','Bface','Cbase','A01','Bboth','C04']],3,432,600)
save('14_fit','Проверка посадки в приседании',[(k+s,full(k+s+'rise06')) for s in ('base','01','04') for k in 'ABC'],3,396,550)
for i in range(16):
    board('Общая ходьба',[(k,full(k+'walk%02d'%i)) for k in ['Abase','Bboth','C01','B04']],4,306,425).crop(
        (0,0,1236,538)).save(root/'frames'/('demo%02d.png'%i))
video=out/'15_walk.mp4'
subprocess.run([ffmpeg,'-loglevel','error','-y','-stream_loop','3','-framerate','12','-i',
    str(root/'frames/demo%02d.png'),'-frames:v','64','-pix_fmt','yuv420p','-c:v','libx264','-crf','15',str(video)],check=True)
decoded=subprocess.check_output([ffmpeg,'-loglevel','error','-xerror','-i',str(video),'-f','framemd5','-'])
probe=json.loads(subprocess.check_output([ffmpeg.with_name('ffprobe.exe'),'-v','error','-show_streams','-of','json',str(video)]))['streams'][0]
tests['video']=probe['codec_name']=='h264' and probe['pix_fmt']=='yuv420p' and abs(float(probe['duration'])-64/12)<.001 and len(
    [l for l in decoded.splitlines() if not l.startswith(b'#')])==64
tests['walk_unique']=len({picture('demo%02d'%i).tobytes() for i in range(16)})==16
for p in out.glob('*.png'):
    with Image.open(p) as im:
        im.load()
        tests[p.name]=im.format=='PNG' and len(im.getcolors(1024) or range(1025))>256
assert len(list(out.glob('*.png')))==14

stats={}
imports=read('import')
seen=set()
duplicates={'images':0,'buffers':0}
for id in models:
    d=read('model_'+id)
    buf=(root/'build'/(id+'.glb')).read_bytes()
    size=struct.unpack_from('<I',buf,12)[0]
    doc=json.loads(buf[20:20+size])
    images={i['bufferView'] for i in doc['images']}
    sums={'images':0,'buffers':0}
    for i,view in enumerate(doc['bufferViews']):
        pos=28+size+view.get('byteOffset',0)
        data=buf[pos:pos+view['byteLength']]
        tag='images' if i in images else 'buffers'
        key=tag,hashlib.sha256(data).digest()
        sums[tag]+=len(data)
        if key in seen:
            duplicates[tag]+=len(data)
        seen.add(key)
    stats[id]=dict(**sums,bytes=len(buf),build=d['build'],export=d['export'],
        vertices=sum(p['vertices'] for p in d['parts'].values()),
        triangles=sum(p['triangles'] for p in d['parts'].values()),materials=len(doc['materials']),
        bones=len(doc['skins'][0]['joints']))
    tests[id+' import']=len(imports[id])==len(d['parts']) and all(
        imports[id][k.replace('.','_')][1]==v['triangles'] for k,v in d['parts'].items())
    tests[id+' poses']=all((root/'frames'/(id+label+'.png')).exists() for label in d['frames'])
for id in updated:
    tests[id+' pixels restored']=picture(id).tobytes()==picture('old'+id).tobytes()
    tests[id+' palette applied']=picture(id).tobytes()!=picture('new'+id).tobytes()
tests['normal difference']=picture('Bbaseflat').tobytes()!=picture('Bbasemap').tobytes()
tests['Godot logs']=all('ERROR:' not in (root/'logs'/p).read_text(errors='replace') for p in ['view.log','import.log'])
summary={k:sum(v[k] for v in stats.values()) for k in next(iter(stats.values()))}
report=dict(checks=tests,total=len(tests),passed=sum(tests.values()),failed=len(tests)-sum(tests.values()),
    summary=summary,duplicates=duplicates,measurements=stats,
    video={k:probe[k] for k in ['codec_name','pix_fmt','duration','nb_frames','avg_frame_rate']})
(meta/'results.json').write_text(json.dumps(report,indent=2))
print({k:v for k,v in report.items() if k not in ['checks','measurements']})
print([k for k,v in tests.items() if not v and not any(s in k for s in ['stretch','contact','fixed span'])])
