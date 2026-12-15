"""Assemble the contact sheets from actual renders and verify the rebuild."""
import hashlib
import json
import struct
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, __version__

root = Path(sys.argv[1])
out = root/'review'
bg = '#c6cfd7'
font = 'C:/Windows/Fonts/segoeui.ttf'
labels = ['A    Реализм', 'B    Полуреализм', 'C    Аниме']


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read(name):
    with Image.open(root/'frames'/(name+'.png')) as im:
        return im.convert('RGB')


def sheet(title, rows, width=384, height=384, heads=labels):
    im = Image.new('RGB',(width*len(heads),84+len(rows)*(height+32)),'#192535')
    draw = ImageDraw.Draw(im)
    def label(x,y,s,size=18):
        draw.text((x,y),s,font=ImageFont.truetype(font,size),fill='#ebf2ff')
    label(16,8,'LW   /   002.5     ·     '+title,22)
    for i, name in enumerate(heads):
        label(i*width+16,48,name)
    for j,(caption,images) in enumerate(rows):
        y = 84+j*(height+32)
        for i,pic in enumerate(images):
            im.paste(pic.resize((width,height),Image.Resampling.LANCZOS),(i*width,y))
        label(16,y+height+3,caption,16)
    return im


def trio(name):
    return [read(k+name) for k in 'ABC']


def body(pic):
    return pic.crop((63,0,837,900))


for tag,title in zip(['front','side','back','angle','iso'],['Спереди','Профиль','Сзади','Поворот 45°','Поворот 45°   /   наклон 35°']):
    sheet(title,[('Godot   /   ортографическая камера',[body(pic) for pic in trio(tag)])],516,600).save(out/(tag+'.png'))
for tag,title,rows in [
    ('face','Лицо',[('Анфас','facefront')]),
    ('profile','Профиль и три четверти',[('Профиль','faceside'),('45°','faceangle')]),
    ('hair','Силуэт волос',[('Сзади','faceback'),('Спереди','facefront')])]:
    sheet(title,[(s,trio(k)) for s,k in rows],480,480).save(out/(tag+'.png'))
sheet('Свет и материалы',[('Blender   /   Cycles',[read('blender'+k) for k in 'ABC']),
    ('Godot   /   стандартный материал с цветом вершин',trio('raw')),
    ('Godot   /   профиль освещения',trio('facefront'))],400,400).save(out/'engines.png')
sheet('Контрольные позы',[(s,trio(k)) for s,k in [('Подъём руки','lift5'),('Шаг','walk04'),('Приседание','rise06')]]).save(out/'poses.png')
ref = Image.open(root/'sources/master.png').convert('RGBA')
ref = ref.crop(ref.getbbox())
tile = Image.new('RGB',(900,900),bg)
ref = ref.resize((round(840*ref.width/ref.height),840),Image.Resampling.LANCZOS)
tile.paste(ref,((900-ref.width)//2,30),ref)
sheet('Эталон и профиль',[('v02   /   2D и три объёмных варианта в технической позе',
    [p.crop((180,0,720,900)) for p in [tile]+trio('side')])],360,600,['v02']+labels).save(out/'reference.png')
rows = []
for size in [64,128,256]:
    cells = []
    for pic in trio('front'):
        cell = Image.new('RGB',(300,300),bg)
        w = round(size*1.9/1.76)
        cell.paste(pic.resize((w,w),Image.Resampling.LANCZOS),((300-w)//2,285-(w+size)//2))
        cells.append(cell)
    rows.append((f'≈ {size} px   /   просмотр 1:1',cells))
sheet('Масштаб',rows,300,300).save(out/'scale.png')
turn = [sheet('Оборот 360°',[(f'{i*10:03}°',[body(p) for p in trio('spin%02d'%i)])],344,400) for i in range(36)]
turn[0].save(out/'turn.gif',save_all=True,append_images=turn[1:],loop=0,duration=110,disposal=2)
with Image.open(out/'turn.gif') as gif:
    assert gif.n_frames == 36
    for i in range(36):
        gif.seek(i)
        gif.load()
        assert gif.info['duration']==110
    for col in range(3):
        assert len({digest(root/'frames'/('%sspin%02d.png'%('ABC'[col],i))) for i in range(36)})==36

checks = dict(pillow=__version__,python=sys.version,gif_frames=36)
imports = json.loads((root/'manifests/import.json').read_text())
for k in 'ABC':
    path = Path('builds')/k/'character.glb'
    manifest = Path('manifests')/(k+'.json')
    assert digest(root/manifest)==digest(root/'repeat'/manifest)
    buf = (root/path).read_bytes()
    doc = json.loads(buf[20:20+struct.unpack_from('<I',buf,12)[0]])
    assert len(doc['materials'])==4 and len(doc['images'])==1
    assert len(doc['skins'][0]['joints'])==53
    assert digest(root/path)==digest(root/'godot'/(k+'.glb'))
    meshes = json.loads((root/manifest).read_text())['meshes']
    assert all(imports[k][name][1]==m['triangles'] for name,m in meshes.items())
    checks[k] = dict(bytes=len(buf),sha256=digest(root/path),manifest_equal=True,
                     glb_equal=digest(root/path)==digest(root/'repeat'/path),
                     polygons=sum(m['polygons'] for m in meshes.values()),
                     triangles=sum(m['triangles'] for m in meshes.values()))
checks['sources'] = {p.name:digest(p) for p in (root/'sources').iterdir()}
(root/'manifests/checks.json').write_text(json.dumps(checks,indent=2))
print(checks)
