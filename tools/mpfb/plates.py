"""Lay out diagnostic plates from Blender and Godot renders. Run from repository root."""
import sys,json
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
root=Path(sys.argv[1])
base=root/'builds/final'
out=root/'plates'
out.mkdir(exist_ok=True)
def font(size,bold=False):
    return ImageFont.truetype('C:/Windows/Fonts/segoeui'+('b' if bold else '')+'.ttf',size)
def read(name):
    return Image.open(base/(name+'.png')).convert('RGBA')
def plate(num,title,items,cols,w,h):
    img=Image.new('RGB',(cols*w+32,108+((len(items)+cols-1)//cols)*(h+54)),'#182633')
    draw=ImageDraw.Draw(img)
    draw.text((24,16),'LIVING WORLD     /     ART-PIPE-002.2      •      '+num,fill='#78dace',font=font(17,True))
    draw.text((24,41),title,fill='white',font=font(30,True))
    for k,(label,src) in enumerate(items):
        x,y=16+w*(k%cols),92+(k//cols)*(h+54)
        draw.rounded_rectangle((x+5,y,x+w-5,y+h),10,fill='#dce3ed')
        pic=read(src) if isinstance(src,str) else src
        pic.thumbnail((w-10,h),Image.Resampling.LANCZOS)
        img.paste(pic,(x+(w-pic.width)//2,y+(h-pic.height)//2),pic)
        draw.text((x+w//2,y+h+20),label,anchor='mm',font=font(18),fill='white')
    img.save(out/(num+'.png'))
plate('01','Профиль B   /   нейтральная поза',list(zip(['Спереди','45°','Профиль','Сзади'],['B/front','B/angle','B/side','B/back'])),4,373,546)
plate('02','Один костюм   /   три телосложения',[(s+'  ·  '+label,s+'/'+view) for view in ['front','profile'] for s,label in zip('ABC',['худощавый','спортивный','мускулистый'])],3,340,492)
plate('03','Проверка деформаций   /   B',list(zip(['Исходная поза','Локти','Колено','Подъём руки','Поворот головы','Наклон','Широкий шаг','Приседание'],['B/'+k for k in json.loads((base/'B/poses.json').read_text())])),4,365,442)
wire=read('B/front')
sk=wire.copy()
dw=ImageDraw.Draw(wire)
for a,b in json.loads((base/'B/wire.json').read_text()):
    dw.line([tuple(a),tuple(b)],fill='#243847')
ds=ImageDraw.Draw(sk)
for key,(_,a,b) in json.loads((base/'B/metrics.json').read_text())['bones'].items():
    x,y=240+360*a[0],684-360*a[2]
    ds.line((x,y,240+360*b[0],684-360*b[2]),fill='#ffcd51',width=3)
    ds.ellipse((x-3,y-3,x+3,y+3),fill='#162937',outline='#fff2ae')
plate('04','Сетка и скелет   /   костюм остаётся тем же',[('Рёбра передней части, Y < 0',wire),('53 кости',sk),('Базовая сетка','B/front'),('Прокси male1591','B/proxy')],4,365,530)
plate('05','Детали   /   технические материалы',[('Лицо','B/face'),('Правая кисть','B/hand_r'),('Левая кисть','B/hand_l')],3,480,470)
ref=Image.open('assets/characters/human_male_base_v02/master.png').convert('RGBA')
def fit(pic,h):
    pic=pic.crop(pic.getchannel('A').point(lambda x:255 if x>=32 else 0).getbbox())
    return pic.resize((round(pic.width*h/pic.height),h),Image.Resampling.LANCZOS)
plate('06','Эталон и профиль B   /   читаемость силуэта',[('Эталон v02',fit(ref,530)),('B  ·  профиль',fit(read('B/profile'),530))]+[(str(k)+' px',fit(read('B/front'),k)) for k in (256,128,64)],5,254,552)
plate('07','Крепление к кистям   /   проверка в Godot',[('Blender','B/items')]+[(s,Image.open(root/'godot'/(k+'.png')).convert('RGBA')) for s,k in [('Godot  ·  исходная поза','stand'),('Godot  ·  сгибание рук','flex')]],3,474,582)

