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
    draw.text((24,16),'LIVING WORLD     /     ART-PIPE-002.3      •      '+num,fill='#78dace',font=font(17,True))
    draw.text((24,41),title,fill='white',font=font(30,True))
    for k,(label,src) in enumerate(items):
        x,y=16+w*(k%cols),92+(k//cols)*(h+54)
        draw.rounded_rectangle((x+5,y,x+w-5,y+h),10,fill='#dce3ed')
        pic=read(src) if isinstance(src,str) else src
        pic.thumbnail((w-10,h),Image.Resampling.LANCZOS)
        img.paste(pic,(x+(w-pic.width)//2,y+(h-pic.height)//2),pic)
        draw.text((x+w//2,y+h+20),label,anchor='mm',font=font(18),fill='white')
    img.save(out/(num+'.png'))
modes=[('before','До'),('after','После')]
plate('01','Подъём руки  /  угол плеча от вертикали',[(f'{s}   ·   {d}°','B/'+mode+str(d)) for mode,s in modes for d in (30,60,90,120)],4,340,434)
plate('02','Плечо и локоть  /  120°',[(f'{s}   ·   {angle}°','B/'+mode+part+str(angle)) for part in ('body','cloth') for mode,s in modes for angle in (0,70,165)],3,364,354)
plate('03','Шаг и приседание  /  одинаковые углы',[(s+'  ·  '+title,'B/'+mode+p) for p,title in [('stride','Шаг'),('squat','Приседание')] for mode,s in modes],2,480,555)
for number,folder,suit in [('04','final','01'),('05','second','04')]:
    base=root/'builds'/folder
    plate(number,'Костюм '+suit+'  /  единая карта весов для A, B и C',[(i+'  ·  '+label,i+'/'+pose) for pose,label in [('raised','120°'),('walk','Шаг')] for i in 'ABC'],3,400,490)
plate('06','Godot 4.7.2   /   оба комплекта',[(n+'  ·  '+label,Image.open(root/'godot'/(id+'_'+key+'.png')).convert('RGBA')) for id,n in [('B','01'),('B04','04')] for key,label in [('60','60°'),('120','120°'),('stride','Шаг'),('squat','Приседание')]],4,336,404)
base=root/'builds/final'
seq=[]
for i in range(25):
    frame=read('B/motion%02d'%i)
    bg=Image.new('RGB',frame.size,'#dce3ed')
    bg.paste(frame,mask=frame.getchannel('A'))
    seq.append(bg.resize((405,540),Image.Resampling.LANCZOS))
seq[0].save(out/'arm.gif',save_all=True,append_images=seq[1:]+seq[-2:0:-1],loop=0,duration=65,disposal=2)
