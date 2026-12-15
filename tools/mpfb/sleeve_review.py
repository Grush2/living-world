"""Create review sheets and independently decode the MP4s using local PyAV."""
from pathlib import Path
import sys,json,hashlib
import av
from PIL import Image,ImageDraw,ImageFont
root=Path(sys.argv[1])
out=root/'review'
out.mkdir(exist_ok=True)
old=root.parent/'MPFB-002.4/repeat/builds/fit04'
base=root/'verify/builds/extended04'
def pic(path,box=None):
    im=Image.open(path).convert('RGBA')
    if box:
        im=im.crop(box)
    canvas=Image.new('RGB',im.size,'#dce3ed')
    canvas.paste(im,mask=im.getchannel('A'))
    return canvas
def plate(name,title,items,cols,w,h):
    canvas=Image.new('RGB',(cols*w+20,80+((len(items)+cols-1)//cols)*(h+44)),'#182633')
    draw=ImageDraw.Draw(canvas)
    font=lambda n:ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',n)
    draw.text((16,12),title,font=font(26),fill='white')
    for i,(label,im) in enumerate(items):
        x,y=10+w*(i%cols),65+(h+44)*(i//cols)
        scale=min((w-6)/im.width,h/im.height)
        im=im.resize((round(im.width*scale),round(im.height*scale)),Image.Resampling.LANCZOS)
        canvas.paste(im,(x+(w-im.width)//2,y+(h-im.height)//2))
        draw.text((x+w//2,y+h+16),label,anchor='mm',font=font(17),fill='white')
    canvas.save(out/(name+'.png'))
plate('sleeves','04    /    Вытягивание руки и приседание · A, B, C сверху вниз',
      [(p+' · '+label,pic(folder/p/(name+'detail0.png'),box))
       for p in 'ABC' for name,box in [('reach5',(460,300,700,540)),('rise06',(110,310,350,550))]
       for folder,label in [(old,'до'),(base,'после')]],4,320,320)
plate('angles','04    /    Профиль B · вытягивание руки и приседание',
      [(name+' · '+str(angle)+'°',pic(base/'B'/(name+'detail'+str(angle)+'.png'),(0,200,800,640)))
       for name in ['reach5','rise06'] for angle in [0,90,180,270]],4,420,235)
plate('holdout','Новые движения    /    A, B, C сверху вниз',
      [(p+' · '+name,pic(base/p/(name+'08detail0.png'),(0,140,800,670))) for p in 'ABC'
       for name in ['cross','carry','side','swing']],4,370,254)
plate('godot_views','Godot    /    04 · A, B, C сверху вниз',
      [(p+' · '+name,pic(root/'verify/godot-extended'/('motion_'+p+'04_'+name+'.png'),(30,80,610,580))) for p in 'ABC'
       for name in ['reach5','rise06','cross08','side08']],4,320,285)
walk=[pic(base/'B'/('animwalk%02d.png'%i)) for i in range(16)]
plate('walk','Ходьба    /    Все 16 фаз цикла · B',[(str(i+1),im) for i,im in enumerate(walk)],4,240,300)
checks={}
def video(name,frames,cycles):
    path=out/(name+'.mp4')
    with av.open(str(path),'w') as stream:
        channel=stream.add_stream('libx264',rate=8)
        channel.width,channel.height=frames[0].size
        channel.pix_fmt='yuv420p'
        channel.options={'crf':'15'}
        for image in frames*cycles:
            for packet in channel.encode(av.VideoFrame.from_image(image)):
                stream.mux(packet)
        for packet in channel.encode():
            stream.mux(packet)
    with av.open(str(path)) as stream:
        decoded=[hashlib.sha256(f.to_image().tobytes()).hexdigest() for f in stream.decode(video=0)]
    unique=len({im.tobytes() for im in frames})
    assert unique>1 and len(decoded)==len(frames)*cycles and len(set(decoded))>1
    checks[name]=dict(decoded=len(decoded),distinct_source=unique,seconds=len(decoded)/8)
video('walk',walk,4)
def seq(key,ids):
    return [pic(base/'B'/('video'+key+str(i)+'.png')) for i in ids]
video('armholes',seq('reach',[1,2,3,4,5,4,3,2])+seq('rise',['%02d'%i for i in range(1,13)])+
      seq('cross',['%02d'%i for i in [1,2,3,4,5,6,7,8,7,6,5,4,3,2]])+
      seq('swing',['%02d'%i for i in range(12)]),2)
for label,key,box,title in [('sleeve','reach5',(460,300,700,540),'Край рукава'),('armpit','rise06',(110,310,350,550),'Подмышка')]:
    plate(label+'_before_after',title+'   /   04 · A, B, C',[(p+' · '+version,pic(folder/p/(key+'detail0.png'),box))
          for folder,version in [(old,'до'),(base,'после')] for p in 'ABC'],3,360,360)
plate('profiles','04    /    A, B и C',[(p+' · '+key,pic(base/p/(key+'.png'))) for key in ['reference','rise06'] for p in 'ABC'],3,350,450)
plate('regression','01   /   B · прежние позы',[(key+' · '+label,pic(folder/'B'/(key+'.png')))
    for key in ('lift5','diagonal5','rise06') for label,folder in [('до',old.parent/'fit01'),('после',base.parent/'extended01')]], 2,350,400)
plate('cause','04   /   Разная привязка руки и ткани · B',[(label,pic(folder/'B'/(key+'detail0.png'),box))
    for key,box,labels in [('reach5',(465,300,715,550),('Край · плечо от 75%','Край следует руке')),
                          ('rise06',(100,310,350,560),('Кожа выступает через ткань','Пройма после коррекции'))]
    for folder,label in zip([old,base],labels)],2,385,335)
plate('godot','B · 04   /   Blender и Godot',[(label+' · '+key,im) for key in ('reach5','rise06','squat_twist08')
    for label,im in [('Blender',pic(base/'B'/(key+'detail0.png'),(0,200,800,600))),
                     ('Godot',pic(root/'verify/godot-extended'/('motion_B04_'+key+'.png'),(0,130,640,450)))]],2,510,260)
canvas=Image.new('RGB',(1600,1440),'#dce3ed')
draw=ImageDraw.Draw(canvas)
font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',22)
for j,(view,title) in enumerate([('front','Спереди'),('side','Сбоку'),('diagonal','45°'),('iso','45° · наклон 35°')]):
    y=360*j
    draw.text((12,y+5),title+'    /    B · слева в каждой паре до, справа после',fill='#182633',font=font)
    x=0
    for h in (64,128,256):
        for key in ('reach5','rise06'):
            images=[Image.open(root/'scale'/(v+key+view+'.png')).convert('RGBA') for v in ['before','after']]
            boxes=[im.getchannel('A').getbbox() for im in images]
            rect=tuple(func(a,b) for a,b,func in zip(*boxes,[min,min,max,max]))
            w=round(h*(rect[2]-rect[0])/(rect[3]-rect[1]))
            draw.text((x+10,y+38),str(h)+' px',fill='#314259',font=font)
            for im in images:
                tile=im.crop(rect).resize((w,h),Image.Resampling.LANCZOS)
                canvas.paste(tile,(x+10,y+335-h),tile)
                x+=w+20
            x+=10
    assert x<=canvas.width
canvas.save(out/'scale.png')
motions=seq('swing',['%02d'%i for i in range(12)])+seq('squat_twist',['%02d'%i for i in range(16)])
plate('motions','Контроль   /   махи и приседание с поворотом плеч',[(str(i+1),im) for i,im in enumerate(motions)],7,215,215)
for name,images in [('walk',walk),('motions',motions)]:
    frames=[im.quantize(256) for im in images]
    path=out/(name+'.gif')
    frames[0].save(path,save_all=True,append_images=frames[1:],duration=120,loop=0,disposal=2,optimize=False)
    with Image.open(path) as decoded:
        assert decoded.n_frames==len(frames)
        for i,expected in enumerate(frames):
            decoded.seek(i)
            assert decoded.info['duration']==120
            assert decoded.convert('RGB').tobytes()==expected.convert('RGB').tobytes()
        checks[name+'.gif']=dict(frames=decoded.n_frames,seconds=decoded.n_frames*.12)
video('motions',motions,2)
print(checks)
(out/'video.json').write_text(json.dumps(checks))
