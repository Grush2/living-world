"""Compact review set. Use existing Pillow environment."""
import sys
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont

root=Path(sys.argv[1])
dest=root/'review'
dest.mkdir(exist_ok=True)
def pic(name,s='01',p='B',run='fit',box=None):
    base=root/('candidate' if run=='check' else 'repeat')
    im=Image.open(base/'builds'/(run+s)/p/(name+'.png')).convert('RGBA')
    return im.crop(box) if box else im
def font(size):
    return ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',size)
def plate(name,title,items,cols,w,h):
    canvas=Image.new('RGB',(cols*w+20,80+((len(items)+cols-1)//cols)*(h+44)),'#182633')
    draw=ImageDraw.Draw(canvas)
    draw.text((16,12),title,font=font(28),fill='white')
    for i,(label,im) in enumerate(items):
        x,y=10+w*(i%cols),65+(h+44)*(i//cols)
        draw.rectangle((x+3,y,x+w-3,y+h),fill='#dce3ed')
        scale=min((w-6)/im.width,h/im.height)
        im=im.resize((round(im.width*scale),round(im.height*scale)),Image.Resampling.LANCZOS)
        canvas.paste(im,(x+(w-im.width)//2,y+(h-im.height)//2),im)
        draw.text((x+w//2,y+h+16),label,anchor='mm',font=font(17),fill='white')
    canvas.save(dest/(name+'.png'))

for label,title,names in [
    ('upper','Верх тела  /  B · веса после первого прохода',['reach5','back5','flex5','combo5','lift5','turn5']),
    ('lower','Ноги и корпус  /  B · последние три кадра из контроля',['lean5','knee_up5','balance5','diagonal5','walk04','rise06'])]:
    plate(label,title,[(n,pic(n,'04' if i%2 else '01')) for i,n in enumerate(names)],3,360,440)
plate('profiles','A, B, C  /  сверху 01, снизу 04 · диагональное движение',
      [(p+' · '+s,pic('diagonal5',s,p)) for s in ['01','04'] for p in 'ABC'],3,370,480)
plate('sleeve','04 · B  /  рукав при вытягивании руки и приседании',
      [(title,pic(n+'detail0','04','B',run,(490,315,680,530)))
       for n in ('reach5','rise06') for run,title in [('test','002.3'),('fit','1 · веса'),('check','2 · посадка')]],3,345,380)
plate('contacts','Ворот, манжета и подмышка  /  первый проход',
      [(p+' · '+label,pic(n,s,p,box=box)) for p in 'ABC' for label,n,s,box in [
       ('01 ворот','referencedetail0','01',(300,250,500,450)),
       ('01 кисть','referencedetail0','01',(620,520,800,720)),
       ('04 ворот','referencedetail0','04',(300,250,500,450)),
       ('04 рукав','reach5detail0','04',(480,310,680,510)),
       ('04 подмышка','rise06detail0','04',(145,330,345,530))]],5,260,260)
plate('godot','Blender и Godot  /  B · нейтраль и контроль',
      [(s+' · '+n+' · '+engine,im) for s,id in [('01','B'),('04','B04')] for n in ['reference','rise06']
       for engine,im in [('Blender',pic(n,s)),('Godot',Image.open(root/'repeat/godot-fit'/('motion_'+id+'_'+n+'.png')).convert('RGBA'))]],4,330,425)
for name,keys in [('walk',['walk%02d'%i for i in range(16)]),('lift',['lift%d'%i for i in [1,2,3,4,5,4,3,2]])]:
    frames=[]
    for key in keys:
        im=Image.new('RGB',(840,570),'#dce3ed')
        for i,s in enumerate(['01','04']):
            src=pic('anim'+key,s).resize((420,570))
            im.paste(src,(420*i,0),src)
        frames.append(im)
    frames[0].save(dest/(name+'.gif'),save_all=True,append_images=frames[1:],duration=115 if name=='walk' else 180,loop=0)
