"""Hand review plates and complete motion sequences from Godot frames."""
import json,sys,subprocess
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageChops
r,ff=map(Path,sys.argv[1:])
out=r/'review'
old=r.parent.parent/'MPFB-004/v3'
reg=json.loads((r/'registry.json').read_text())['clips']
def label(im,x,y,s,size=20):
    ImageDraw.Draw(im).text((x,y),s,font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',size),fill='white')
def load(tag):
    root=old if tag.startswith('old/') else r
    return Image.open(root/'frames'/(tag.removeprefix('old/')+'.png')).convert('RGB')
def row(title,tags,cols=3,width=384):
    im=Image.new('RGB',(cols*width,44+(width+40)*((len(tags)+cols-1)//cols)),'#182539')
    label(im,12,5,title,23)
    for i,(tag,s) in enumerate(tags):
        x,y=i%cols*width,44+i//cols*(width+40)
        im.paste(load(tag).resize((width,width),Image.Resampling.LANCZOS),(x,y))
        label(im,x+8,y+width+4,s,17)
    return im
poses=dict(relaxed='Расслабленная',fist='Кулак',power_grip='Силовой хват',precision_grip='Точный хват',open_palm='Открытая ладонь',spherical_grip='Округлый предмет')
props=dict(thin='Ø 28 мм',thick='Ø 46 мм',box='Брусок',orb='Шар Ø 64 мм')
row('01   /   Профиль B · правая кисть', [('demo_'+k+'0near',s) for k,s in poses.items()],3,450).save(out/'01_hand_poses.png')
row('02   /   Смена предметов · правая и левая кисти', [('demo_'+k+'0'+side,s) for side in ['near','left'] for k,s in props.items()],4,370).save(out/'02_grip.png')
row('03   /   Верхний ряд — до · нижний — после',[(prefix+key,s) for prefix in ['old/',''] for key,s in [('Cfitted_idle_0front','C · покой'),('Bfitted_run_2front','B · бег'),('Btunic_pickup_16side','B · подол, кадр 16'),('Bskirt_pickup_24side','B · подол, кадр 24')]],4,384).save(out/'03_collisions.png')
im=row('04   /   Исходные контрольные позы · верхний ряд B · нижний C',[(p+'fitted_'+k,k) for p in 'BC' for k in ['raise120','armsR12','cross08','swing03']],4,350)
diag=json.loads((r.parent/'shoulder.json').read_text())
plate=Image.new('RGB',(im.width,im.height+116),'#182539')
plate.paste(im)
label(plate,12,im.height,'C · максимум растяжения ребра · отдельная проба перераспределения поворота ключицы с сохранением направления руки')
for i,k in enumerate(['raise120','armsR12','cross08','swing03']):
    case=diag['C'+k]
    label(plate,12+i*350,im.height+44,'×%.2f → ×%.2f'%(case['original']['max'],case['counter']['max']),24)
plate.save(out/'04_shoulders.png')
row('05   /   Слева направо — A, B, C',[(p+'fitted_'+k+'front',p+' · '+k) for k in ['walk_6','down_12','pickup_16','bar_12'] for p in 'ABC'],3,350).save(out/'05_profiles.png')
im=Image.new('RGB',(1160,550),'#182539')
label(im,10,5,'15   /   Godot Compatibility · 45°/35° · смотреть при 100%')
for i,c in enumerate(['fitted','tunic','skirt','cloak']):
    pic=load('B'+c+'_walk_12')
    pic=pic.crop(ImageChops.difference(pic,Image.new('RGB',pic.size,pic.getpixel((0,0)))).getbbox())
    for y,h in [(40,64),(116,128),(256,256)]:
        tile=pic.resize((round(pic.width*h/pic.height),h),Image.Resampling.LANCZOS)
        im.paste(tile,(135+i*275-tile.width//2,y))
        label(im,4,y,str(h),16)
    label(im,70+i*275,515,['Жилет','Туника','Юбка','Плащ'][i])
im.save(out/'15_godot.png')
report={}
def seq(name):
    return reg[name]['keys'][:-1]
def video(name,title,keys,mode='body'):
    path=out/(name+'.mp4')
    args=[str(ff),'-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1280x404','-r','24','-i','-','-c:v','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(path)]
    proc=subprocess.Popen(args,stdin=subprocess.PIPE)
    for key in keys:
        if mode=='body':
            tags=[(p+'fitted_'+key+'front',p+' · спереди') for p in 'ABC']+[(key+'near','B · правая кисть')]
        else:
            tags=[('B'+c+'_'+key+'side',s) for c,s in zip(['loose','tunic','skirt','cloak'],['Повязка','Туника','Юбка','Плащ'])]
        proc.stdin.write(row(title+'   /   '+key,tags,4,320).tobytes())
    proc.stdin.close()
    assert proc.wait()==0
    decoded=subprocess.check_output([str(ff),'-v','error','-xerror','-i',str(path),'-f','framemd5','-'])
    rows=[s for s in decoded.splitlines() if not s.startswith(b'#')]
    assert len(rows)==len(keys) and len({s.split(b',')[-1] for s in rows})>5
    report[name]=dict(frames=len(keys),seconds=len(keys)/24,order=keys)
for name,k,title,n in [('06_idle','idle','Стойка',2),('07_walk','walk','Ходьба',5),('08_run','run','Бег',6),
                        ('09_crouch','down','Приседание и подъём',2),('10_pickup','pickup','Подбор и возврат',2),
                        ('11_hand','use','Действие правой рукой',3)]:
    video(name,title,(seq(k) if k!='down' else seq(k)+seq('crouch')+seq('up'))*n)
video('12_grip','Одна и две руки',seq('use')*2+seq('bar')*3)
video('13_layers','Проверка одежды',seq('walk')*2+seq('run')*3+seq('down')+seq('up')+seq('pickup'),'layers')
keys=[]
for a,b in [('idle','walk'),('walk','run'),('run','walk'),('walk','idle')]:
    keys+=seq(a)[:-8]+seq(a+'To'+b)
video('14_transition','Смена темпа',keys+seq('idle')[:24],'layers')
(r/'videos.json').write_text(json.dumps(report,indent=2))
