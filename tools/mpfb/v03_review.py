"""Build the 14 review plates from the isolated Godot run. Python + Pillow, ffmpeg."""
import json, sys, hashlib, subprocess, struct
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,__version__

root=Path(sys.argv[1])
ffmpeg=sys.argv[2]
review=root/'review'
refs=root/'sources/human_male_reference_v03'
bg='#c6cfd7'
tests={}

def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

metadata=json.loads((refs/'manifest.json').read_text())
for item in metadata['files']:
    p=refs/item['file']
    with Image.open(p) as im:
        im.load()
        tests[p.name]=list(im.size)==item['size'] and im.mode==item['mode'] and sha(p)==item['sha256']

def render(name):
    return Image.open(root/'frames'/(name+'.png')).convert('RGB')

def ref(name,part=None):
    im=Image.open(refs/('human_male_'+name+'_v03.png')).convert('RGBA')
    if part is not None:
        w=im.width//3
        im=im.crop((part*w,0,(part+1)*w,im.height))
    return im.crop(im.getbbox())

def fit(im,w,h):
    canvas=Image.new('RGB',(w,h),bg)
    scale=min(w/im.width,h/im.height)
    pic=im.resize((round(im.width*scale),round(im.height*scale)),Image.Resampling.LANCZOS)
    canvas.paste(pic,((w-pic.width)//2,(h-pic.height)//2),pic if pic.mode=='RGBA' else None)
    return canvas

def board(title,items,cols,w,h):
    img=Image.new('RGB',(cols*w+4*(cols-1),70+(h+44)*((len(items)+cols-1)//cols)),'#192535')
    d=ImageDraw.Draw(img)
    def label(x,y,s,size=21):
        d.text((x,y),s,font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',size),fill='#eef4ff')
    label(16,14,'LW    /    v03     ·     '+title,27)
    for i,(tag,pic) in enumerate(items):
        x,y=(i%cols)*(w+4),70+(i//cols)*(h+44)
        img.paste(fit(pic,w,h),(x,y))
        label(x+12,y+h+6,tag)
    return img

def save(name,*args):
    board(*args).save(review/(name+'.webp'),quality=96,method=4)

def full(name):
    return render(name).crop((140,0,860,1000))

def aligned(name):
    tile=Image.new('RGB',(720,1000),bg)
    tile.paste(fit(ref(name),720,930),(0,35))
    return tile

save('01_reference_comparison','Эталон и кандидат',[
    ('v03   /   основной',aligned('base')),('3D   /   45°',full('Candidateangle')),
    ('v03   /   анфас',aligned('front')),('3D   /   анфас',full('Candidatefront'))],4,432,600)
save('02_full_body_views','Общие пропорции',[(s,full('Candidate'+n)) for s,n in
    [('Анфас','front'),('Профиль','side'),('Спина','back'),('Три четверти','angle')]],4,504,700)
save('03_face_comparison','Лицо   /   отдельные ракурсы',[(s,ref('head',i)) for i,s in enumerate(
    ['v03   /   анфас','v03   /   профиль','v03   /   три четверти'])]+[
    ('3D   /   '+s,render('Candidateface'+n)) for s,n in [('Анфас','front'),('Профиль','side'),('45°','angle')]],3,580,580)
save('04_hair_comparison','Волосы   /   силуэт и направление',[
    ('Эталон   /   анфас',ref('head',0)),('Эталон   /   профиль',ref('head',1)),
    ('Эталон   /   сзади',ref('hair',0)),('Эталон   /   сверху',ref('hair',2))]+[
    (s,render('Candidateface'+n)) for s,n in [('Анфас','front'),('Профиль','side'),('Затылок','back'),('Макушка','top')]],4,480,480)
save('05_base_outfit','Повязка, пояс и обувь',[(s,render(p+a)) for p in ['wrap','shoe']
    for s,a in [('Спереди','0'),('Поворот 65°','-65'),('Сзади','180')]],3,570,570)

audit=json.loads((root/'build/audit.json').read_text())
motion=json.loads((root/'build/motion.json').read_text())
wire=json.loads((root/'build/wire.json').read_text())
def project(p):
    return (500+p[0]*1000/1.91,500-(p[1]-.89)*1000/1.91)

grid=Image.new('RGB',(1000,1000),'#20344a')
draw=ImageDraw.Draw(grid)
for name,(points,edges) in wire.items():
    for a,b in edges:
        draw.line([project(points[a]),project(points[b])],fill='#7992a8' if name=='Fixed' else '#d3a66f')
skeleton=render('Candidatefront')
draw=ImageDraw.Draw(skeleton)
for name,(a,b) in motion['skeleton'].items():
    draw.line([project(a),project(b)],fill='#24315a',width=4)
    draw.circle(project(a),4,fill='#4086a8')
for anchor in audit['anchors'].values():
    draw.circle(project(anchor),14,outline='#e33c17',width=5)
save('06_geometry','Сетка и скелет   /   красный — точка хвата',[
    ('Все рёбра   /   проекция',grid.crop((140,0,860,1000))),
    ('53 кости   /   ориентиры кистей',skeleton.crop((140,0,860,1000))),
    ('Компоненты комплекта',render('kit'))],3,648,900)
save('07_deformation','Деформации',[(s,full(n)) for s,n in [
    ('Плечо 120°','raise120'),('Локти','elbow'),('Колено','knee'),('Поворот','turn5'),
    ('Широкий шаг','stride'),('Шаг сбоку','strideside'),('Приседание','rise06'),('Сбоку','rise06side')]],4,432,600)

for i in range(16):
    name='walk%02d'%i
    board('Диагностическая ходьба',[(s,full(name+ext)) for s,ext in
          [('Анфас','front'),('Три четверти',''),('Профиль','side')]],3,432,600).save(root/'frames'/(name+'plate.png'))
video=review/'08_walk.mp4'
subprocess.run([ffmpeg,'-loglevel','error','-y','-stream_loop','3','-framerate','12','-i',
    str(root/'frames/walk%02dplate.png'),'-frames:v','64','-pix_fmt','yuv420p','-c:v','libx264','-crf','15',str(video)],check=True)
decoded=subprocess.check_output([ffmpeg,'-loglevel','error','-xerror','-i',str(video),'-f','framemd5','-'])
tests['video']=len([l for l in decoded.splitlines() if not l.startswith(b'#')])==64
tests['walk distinct']=len({sha(root/'frames'/('walk%02dplate.png'%i)) for i in range(16)})==16
cells=[]
for size in [64,128,256]:
    for tag in ['front','side','angle','iso']:
        cell=Image.new('RGB',(316,316),bg)
        w=round(size*1.91/1.76)
        cell.paste(render('Candidate'+tag).resize((w,w),Image.Resampling.LANCZOS),((316-w)//2,300-(w+size)//2))
        cells.append((str(size)+' px',cell))
save('09_game_scale','Игровой масштаб   /   1:1, одна камера на ряд',cells,4,316,316)
save('10_camera','Ортографическая камера',[('Анфас',full('Candidatefront')),
    ('45°',full('Candidateangle')),('45° / 35°',full('Candidateiso'))],3,576,800)
save('11_godot','Godot 4.7.2   /   Compatibility',[('Стандартный материал',full('Candidateraw')),
    ('Игровой свет',full('Candidatefront')),('Поворот головы',full('head'))],3,576,800)
turn=[board('Оборот   /   %03d°'%(i*10),[('MPFB   ·   B   /   v03',full('turn%02d'%i))],1,504,700) for i in range(36)]
gif=review/'12_turntable.gif'
turn[0].save(gif,save_all=True,append_images=turn[1:],loop=0,duration=110,disposal=2)
with Image.open(gif) as im:
    for i in range(im.n_frames):
        im.seek(i)
        im.load()
    tests['gif']=im.n_frames==36 and len({sha(root/'frames'/('turn%02d.png'%i)) for i in range(36)})==36
save('13_modularity','Компоненты внешности',[('Голова без волос',render('barehead')),
    ('Причёска',render('hair')),('Базовый комплект',render('kit')),('Сборка',full('Candidatefront'))],2,560,560)
save('14_previous_comparison','Прежний B и новый кандидат',[(s,render(k+n)) for n in
    ['facefront','faceangle','front'] for k,s in [('Previous','B   /   002.5'),('Candidate','B   /   002.5.2')]],2,558,558)
imported=json.loads((root/'manifests/import.json').read_text())
for name,m in audit['components'].items():
    tests['Godot '+name]=imported['Candidate'][name][1]==m['triangles'] and imported['Candidate'][name][2]<.0001
tests['previous']=len(imported['Previous'])==4
for name in ['candidate.glb','face_delta.npy','motion.json']:
    tests['repeat '+name]=sha(root/'build'/name)==sha(root/'repeat'/name)
for p in review.glob('*.webp'):
    with Image.open(p) as im:
        im.load()
        tests[p.name]=im.format=='WEBP'
buf=(root/'build/candidate.glb').read_bytes()
doc=json.loads(buf[20:20+struct.unpack_from('<I',buf,12)[0]])
tests['skeleton']=len(doc['skins'][0]['joints'])==53
tests['neutral shapes']=all(not any(m.get('weights',[])) for m in doc['meshes'])
tests['materials']=len(doc['materials'])==7 and len(doc['images'])==1
tests['logs']=all('ERROR:' not in p.read_text(errors='replace') for p in (root/'logs').glob('*.log'))
tests.update(audit['checks'])
report=dict(pillow=__version__,python=sys.version,ffmpeg=subprocess.check_output([ffmpeg,'-version']).decode().splitlines()[0],
    sha256={str(p.relative_to(root)):sha(p) for d in ['sources','build','review'] for p in (root/d).rglob('*') if p.is_file()},
    image_bytes=doc['bufferViews'][doc['images'][0]['bufferView']]['byteLength'],
    total=len(tests),passed=sum(tests.values()),failed=len(tests)-sum(tests.values()),checks=tests)
(root/'manifests/results.json').write_text(json.dumps(report,indent=2))
print({k:v for k,v in report.items() if k not in ['sha256','checks']})
print([k for k,v in tests.items() if not v and not k.startswith('intersection ')][:18])
