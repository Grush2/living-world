"""Contact sheets and H.264 playback of actual Godot captures."""
import json,sys,subprocess
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
r,ff=map(Path,sys.argv[1:])
out=r/'review'
reg=json.loads((r/'registry.json').read_text())['clips']
def label(im,x,y,s,size=21):
    ImageDraw.Draw(im).text((x,y),s,font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',size),fill='white')
def load(tag):
    return Image.open(r/'frames'/(tag+'.png')).convert('RGB')
def row(title,tags,cols=3,width=384):
    im=Image.new('RGB',(cols*width,44+(width+40)*((len(tags)+cols-1)//cols)),'#182539')
    label(im,12,5,title,24)
    for i,(tag,s) in enumerate(tags):
        x,y=i%cols*width,44+i//cols*(width+40)
        im.paste(load(tag).resize((width,width),Image.Resampling.LANCZOS),(x,y))
        label(im,x+8,y+width+4,s)
    return im

contract=json.loads((r/'contract.json').read_text())
im=Image.new('RGB',(1400,920),'#182539')
label(im,16,10,'01   /   53 кости · исходная поза · спереди и сбоку · оранжевый — центры хвата',26)
draw=ImageDraw.Draw(im)
for axis,x in [(0,410),(1,1080)]:
    def project(p):
        return x+430*p[axis],855-430*p[2]
    for n,b in contract['bones'].items():
        m=b['rest']
        a=project([v[3] for v in m])
        draw.line([a,project(b['end'])],'#76d7f0',4)
        draw.ellipse([a[0]-3,a[1]-3,a[0]+3,a[1]+3],fill='white')
        if n.startswith('hand_'):
            g=contract['grips'][n[-1]]
            u,v=project([sum(m[i][j]*g[j][3] for j in range(4)) for i in range(3)])
            draw.ellipse((u-8,v-8,u+8,v+8),fill='orange')
            label(im,u-36,v+15,n)
im.save(out/'01_rig.png')
row('02   /   Общая библиотека · вид 45°/35°',[(p+'fitted_'+k,p+' · '+s) for k,s in [('idle_0','покой'),('run_8','бег'),('pickup_24','подбор')] for p in 'ABC']).save(out/'02_profiles.png')
row('03   /   Плечи, локти и подмышки · сохранённые диагностические позы',[(p+'fitted_'+k,p+' · '+k) for p in 'ABC' for k in ['raise120','armsR12','swing03','swing09','cross08']],5,320).save(out/'03_joints.png')
row('04   /   Godot · 45°/35° · нижний ряд — приседание', [('B'+c+'_'+k,s) for k in ['walk_12','crouch_0'] for c,s in zip(['loose','fitted','tunic','skirt','cloak'],['Повязка','Жилет','Туника','Юбка','Плащ'])],5,320).save(out/'04_godot.png')
im=Image.new('RGB',(1160,450),'#182539')
label(im,10,5,'05   /   Высота силуэта · диагональная камера · смотреть при 100%')
for i,c in enumerate(['fitted','tunic','skirt','cloak']):
    pic=load('B'+c+'_idle_0')
    from PIL import ImageChops
    pic=pic.crop(ImageChops.difference(pic,Image.new('RGB',pic.size,pic.getpixel((0,0)))).getbbox())
    for y,h in [(40,64),(116,128),(256,256)]:
        tile=pic.resize((round(pic.width*h/pic.height),h),Image.Resampling.LANCZOS)
        if y+h>im.height:
            tmp=Image.new('RGB',(1160,550),'#182539')
            tmp.paste(im)
            im=tmp
        im.paste(tile,(135+i*275-tile.width//2,y))
        label(im,4,y,str(h),16)
    label(im,70+i*275,515,['Жилет','Туника','Юбка','Плащ'][i])
im.save(out/'05_scale.png')
row('06   /   Приседание и подбор · спорные места, профиль C',[(p+'fitted_'+k,p+' · '+k) for p in 'ABC' for k in ['down_18front','pickup_24front','rise06']],3,380).save(out/'06_folds.png')
row('16   /   Смена объекта на одной кисти · кадры 15 и 16', [('swap'+s+str(i),label_side+' · '+str(i)) for s,label_side in [('r','Правая'),('l','Левая')] for i in [15,16]],2,480).save(out/'16_swap.png')
report={}
def seq(name):
    return reg[name]['keys'][:-1]
def video(name,title,keys,mode='body'):
    path=out/(name+'.mp4')
    args=[str(ff),'-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1280x404','-r','24','-i','-','-c:v','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(path)]
    proc=subprocess.Popen(args,stdin=subprocess.PIPE)
    for key in keys:
        if mode=='body':
            tags=[(p+'fitted_'+key+'front',p+' · спереди') for p in 'ABC']+[('Bfitted_'+key+'side','B · второй ракурс')]
        elif mode=='layers':
            tags=[('B'+c+'_'+key+'side',s) for c,s in zip(['loose','tunic','skirt','cloak'],['Повязка','Туника','Юбка','Плащ'])]
        else:
            tags=[('B'+c+'_'+key+'side',s) for c,s in zip(['fitted','tunic','skirt','cloak'],['Жилет','Туника','Юбка','Плащ'])]
        proc.stdin.write(row(title+'   /   '+key,tags,4,320).tobytes())
    proc.stdin.close()
    assert proc.wait()==0
    decoded=subprocess.check_output([str(ff),'-v','error','-xerror','-i',str(path),'-f','framemd5','-'])
    rows=[s for s in decoded.splitlines() if not s.startswith(b'#')]
    assert len(rows)==len(keys) and len({s.split(b',')[-1] for s in rows})>5
    report[name]=dict(frames=len(keys),seconds=len(keys)/24,order=keys)
for name,k,title,n in [('07_idle','idle','Стойка',2),('08_walk','walk','Ходьба',5),('09_run','run','Бег',6),
                        ('10_crouch','down','Приседание и подъём',2),('11_pickup','pickup','Подбор',2),
                        ('12_hand','use','Действие правой рукой',3),('13_grip','bar','Правая ведёт · левая следует',4)]:
    video(name,title,(seq(k) if k!='down' else seq(k)+seq('crouch')+seq('up'))*n)
video('14_layers','Проверка одежды',seq('walk')*2+seq('run')*3+seq('down')+seq('up')+seq('pickup'),'layers')
video('15_transition','Переход ходьба → бег',(seq('walk')+seq('walk')[:-8]+seq('walkTorun')+seq('run')*3),'transition')
(out.parent/'videos.json').write_text(json.dumps(report,indent=2))
